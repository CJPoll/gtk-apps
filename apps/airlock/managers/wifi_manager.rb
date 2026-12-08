# frozen_string_literal: true

module Airlock
  module Managers
    # Everything airlock does to wifi, coordinated between the two
    # wpa_supplicant adapters and the Network domain.
    #
    # It is event-driven by design: a SCAN returns immediately and the
    # results arrive later as a pushed CTRL-EVENT line, so nothing here ever
    # sleeps or polls. `#start` puts the event socket on the GLib main loop;
    # `#pump` is the body of that watch and is what tests call directly.
    #
    # Everything the daemon can refuse is reported through `on_error` rather
    # than raised: a manager method is called from a button handler, and an
    # exception there unwinds out of the main loop and kills the app.
    class WifiManager
      include Callbacks

      # The daemon answered, and the answer was no.
      class Failure < StandardError; end

      # The connection attempt whose outcome the next CONNECTED or
      # SSID-TEMP-DISABLED event decides. :new networks were added by us and
      # are persisted (or deleted) once that outcome is known; :select
      # networks were already the user's and are only re-enabled around.
      # `held_off` is the ids the user had disabled before SELECT_NETWORK ran,
      # which restoring auto-join must not turn back on.
      Pending = Struct.new(:id, :ssid, :kind, :held_off, keyword_init: true)

      OK = 'OK'
      NETWORK_ID = /\A\d+\z/.freeze
      PRIORITY = 'priority'

      # PEAP with MSCHAPv2 — the only enterprise flavour airlock configures.
      EAP_VARIABLES = [%w[key_mgmt WPA-EAP], %w[eap PEAP]].freeze
      PHASE2 = 'auth=MSCHAPV2'

      class << self
        # Wifi interfaces airlock can drive: a live control socket AND a real
        # wireless link behind it. wpa_supplicant also exposes p2p-dev-*
        # sockets, which sort before the interface's own and cannot carry a
        # connection. The window asks the manager rather than the adapters, so
        # the framework layer keeps its hands off side effects.
        def available_interfaces(control: Network::WpaControl, links: Network::Links)
          wifi = links.all.select(&:wifi?).map(&:name)
          control.interfaces.select { |name| wifi.include?(name) }
        end
      end

      # What opening the first wifi interface produced: a manager, or the
      # reason there is none (`error` is nil when the machine simply has no
      # wireless interface).
      Opened = Struct.new(:manager, :error, keyword_init: true)

      attr_reader :interface

      class << self
        # Builds the manager for the first usable interface. A socket that is
        # there but unreachable (the user lacks the ctrl_interface group, or
        # the daemon hangs) raises from the constructor; that becomes a
        # message for the window to show, never an exception out of
        # `activate`.
        def open(interfaces: available_interfaces)
          interface = interfaces.first
          return Opened.new unless interface

          Opened.new(manager: new(interface: interface))
        rescue Network::WpaSocket::Error, Network::WpaControl::Error, Network::WpaEvents::Error,
               SystemCallError => e
          Opened.new(error: "wifi unavailable: #{e.message}. Is your user in the wpa_supplicant " \
                            'ctrl_interface group (wheel)? See the README.')
        end
      end

      def initialize(interface:, control: nil, events: nil)
        @interface = interface
        @control = control || Network::WpaControl.new(interface: interface)
        @events = events || open_events(interface)
        @scanning = false
        @pending = nil
      end

      # Fires with a Network::WifiStatus whenever the association changes.
      def on_state_change(&block)
        register(:state_change, block)
      end

      # Fires with an Array of Network::AccessPoint, strongest first.
      def on_scan_results(&block)
        register(:scan_results, block)
      end

      # Fires with the SSID whose passphrase the AP rejected.
      def on_auth_failure(&block)
        register(:auth_failure, block)
      end

      # Fires with a human-readable message for anything the daemon refused.
      def on_error(&block)
        register(:error, block)
      end

      # --- event loop -----------------------------------------------------

      # Puts the event socket on the GLib main loop. The channel is only a
      # readiness signal — the bytes are read through the adapter — so it is
      # held in an ivar purely to keep it from being collected under the
      # watch.
      def start
        return self if @watch

        @channel = GLib::IOChannel.new(events.io.fileno)
        @watch = @channel.add_watch(GLib::IOCondition::IN) do
          guard('reading events') { pump }
          true
        end
        self
      end

      def stop
        GLib::Source.remove(@watch) if @watch
        @watch = nil
        @channel = nil
        self
      end

      # Handles every event line queued so far. The event stream is chatty —
      # one scan produces dozens of BSS-ADDED lines — so unrecognized events
      # cost nothing but a parse.
      def pump
        events.drain { |line| dispatch(Network::Events.parse(line)) }
        self
      end

      # --- queries --------------------------------------------------------

      # STATUS merged with SIGNAL_POLL: the association plus its RSSI. nil if
      # the daemon could not be reached.
      def status
        guard('reading status') do
          association = Network::StatusReply.parse(control.status)
          signal = Network::StatusReply.parse(control.signal_poll)

          Network::WifiStatus.new(
            wpa_state: association[:wpa_state],
            ssid: association[:ssid],
            bssid: association[:bssid],
            freq_mhz: association[:freq] || signal[:frequency],
            key_mgmt: association[:key_mgmt],
            signal_dbm: signal[:rssi]
          )
        end
      end

      # Configured networks in auto-join order: highest priority first, ties
      # broken by network id the way wpa_supplicant breaks them.
      def known_networks
        guard('listing known networks') do
          networks = Network::NetworkList.parse(control.list_networks)
          networks.each { |network| network.priority = priority_of(network.id) }
          networks.sort_by { |network| [-network.priority, network.id] }
        end || []
      end

      def scanning?
        @scanning
      end

      # --- commands -------------------------------------------------------

      # Asks for a scan; false means the daemon is busy with one already.
      # Results arrive later through on_scan_results.
      def scan
        @scanning = false
        guard('scanning') { @scanning = ok?(control.scan) }
        @scanning
      end

      # Publishes the current scan table without asking for a fresh sweep —
      # how a just-opened window fills its list immediately.
      def refresh_scan_results
        @scanning = false
        access_points = guard('reading scan results') do
          known = Network::NetworkList.parse(control.list_networks)
          Network::ScanResults.parse(control.scan_results, known_ssids: known.map(&:ssid))
        end
        return [] unless access_points

        notify(:scan_results, access_points)
        access_points
      end

      # SELECT_NETWORK disables every other network for the duration; they
      # are re-enabled once the connection completes.
      def connect_known(id)
        guard("connecting to network #{id}") do
          abandon_pending
          networks = Network::NetworkList.parse(control.list_networks)
          # Already the association: wpa_supplicant answers a select of it with
          # no CONNECTED event, which would leave the attempt open for good.
          next id if networks.any? { |network| network.id == id && network.current? }

          held_off = networks.select(&:disabled?).map(&:id)
          ok!(control.select_network(id), 'select network')
          @pending = Pending.new(id: id, ssid: nil, kind: :select, held_off: held_off)
          id
        end
      end

      def connect_open(ssid)
        configure_and_connect(ssid, [%w[key_mgmt NONE]])
      end

      # `key_mgmt` is stated because wpa_supplicant's default (WPA-PSK WPA-EAP)
      # leaves out SAE, so a WPA3-only network would never match. Listing both
      # lets the daemon pick whichever the access point offers.
      def connect_psk(ssid, passphrase)
        configure_and_connect(ssid, [['key_mgmt', 'WPA-PSK SAE'], ['psk', passphrase]])
      end

      def connect_eap(ssid, identity:, password:)
        configure_and_connect(ssid, EAP_VARIABLES + [['identity', identity],
                                                     ['password', password],
                                                     ['phase2', PHASE2]])
      end

      # Answers with the networks that remain, so the caller re-renders from
      # the daemon's state rather than its own bookkeeping.
      def forget(id)
        abandon_pending(except: id)
        guard("forgetting network #{id}") do
          ok!(control.remove_network(id), 'remove network')
          ok!(control.save_config, 'save configuration')
        end
        known_networks
      end

      # `ordered_ids` is every known network, most-preferred first. Priorities
      # are arbitrary integers with no defined tiebreak, so the whole list is
      # renumbered densely on every move: swapping two values accumulates
      # duplicates and the order stops meaning anything.
      def reorder(ordered_ids)
        abandon_pending
        guard('reordering networks') do
          ordered_ids.each_with_index do |id, index|
            ok!(control.set_network(id, PRIORITY, ordered_ids.length - index), 'set priority')
          end
          ok!(control.save_config, 'save configuration')
        end
        known_networks
      end

      def disconnect
        guard('disconnecting') { ok?(control.disconnect) } || false
      end

      def reconnect
        guard('reconnecting') { ok?(control.reconnect) } || false
      end

      def close
        # An attempt still in flight would leave the other networks disabled
        # in the running daemon (and an unsaved entry in it) after we exit.
        abandon_pending
        stop
        quietly { events.close }
        quietly { control.close }
        self
      end

      private

      attr_reader :control, :events

      # The control socket is already open; a failed ATTACH must not leak it.
      def open_events(interface)
        Network::WpaEvents.new(interface: interface)
      rescue StandardError
        quietly { @control.close }
        raise
      end

      # --- event routing --------------------------------------------------

      def dispatch(event)
        case event&.type
        when :scan_results then refresh_scan_results
        when :connected then handle_connected(event)
        when :disconnected then notify_state_change
        when :auth_failure then handle_auth_failure(event)
        end
      end

      def handle_connected(event)
        pending = claim(event.payload[:id])

        if pending
          guard('finishing the connection') do
            # Re-enable first: SAVE_CONFIG persists enable state, and the
            # select that started this attempt disabled the other networks.
            restore_auto_join(pending)
            ok!(control.save_config, 'save configuration') if pending.kind == :new
          end
        end

        notify_state_change
      end

      def handle_auth_failure(event)
        pending = claim(event.payload[:id])

        if pending&.kind == :new
          # Only the entry we just built gets deleted. A saved network whose
          # password changed is the user's to fix, not ours to discard.
          guard('removing the rejected network') { control.remove_network(pending.id) }
        end
        guard('restoring auto-join') { restore_auto_join(pending) } if pending

        notify(:auth_failure, event.payload[:ssid] || pending&.ssid)
      end

      # Takes ownership of the pending attempt if this event belongs to it.
      # An event without an id is assumed to be ours: only one attempt is ever
      # in flight, and refusing it would leave working credentials unsaved.
      def claim(id)
        pending = @pending
        return unless pending
        return unless id.nil? || id == pending.id

        @pending = nil
        pending
      end

      # Undoes SELECT_NETWORK's side effect. Temporarily disabled networks are
      # left alone — that flag is the daemon's own auth-failure back-off, and
      # re-enabling them would restart the retry storm.
      # An attempt that ended without CONNECTED or a wrong-key event (an AP
      # out of range, CONN_FAILED, a rejected EAP login) never clears itself.
      # Before anything else touches the daemon, or saves its config, the
      # attempt is undone: its unsaved :new entry is removed and the networks
      # its SELECT_NETWORK disabled are re-enabled. `except` is a network the
      # caller is about to remove itself.
      def abandon_pending(except: nil)
        pending = @pending
        return unless pending

        @pending = nil
        quietly { control.remove_network(pending.id) } if pending.kind == :new && pending.id != except
        quietly { restore_auto_join(pending) }
      end

      # Networks the user had disabled before the select stay disabled.
      def restore_auto_join(pending)
        Network::NetworkList.parse(control.list_networks).each do |network|
          next if network.current? || network.temp_disabled?
          next if pending.held_off.to_a.include?(network.id)

          control.enable_network(network.id)
        end
      end

      def notify_state_change
        current = status
        notify(:state_change, current) if current
      end

      # --- connecting -----------------------------------------------------

      def configure_and_connect(ssid, variables)
        guard("connecting to #{ssid}") do
          abandon_pending
          held_off = disabled_ids
          id = add_network
          build(id, [['ssid', ssid], *variables])
          @pending = Pending.new(id: id, ssid: ssid, kind: :new, held_off: held_off)
          id
        end
      end

      # A half-configured network would sit in the daemon forever, so any
      # failure between ADD_NETWORK and ENABLE_NETWORK takes it back out.
      def build(id, variables)
        variables.each do |variable, value|
          ok!(control.set_network(id, variable, value), "set #{variable}")
        end
        ok!(control.enable_network(id), 'enable network')
        # ENABLE_NETWORK alone leaves an existing association in place, so a
        # new network would never be tried while connected elsewhere.
        ok!(control.select_network(id), 'select network')
      rescue StandardError
        quietly { control.remove_network(id) }
        raise
      end

      def disabled_ids
        Network::NetworkList.parse(control.list_networks).select(&:disabled?).map(&:id)
      end

      def add_network
        reply = control.add_network.to_s.strip
        raise Failure, 'wpa_supplicant refused to add a network' unless reply.match?(NETWORK_ID)

        Integer(reply, 10)
      end

      # --- plumbing -------------------------------------------------------

      # Priority is absent from LIST_NETWORKS and unset on networks the user
      # added by hand, where GET_NETWORK answers FAIL. Both mean zero.
      def priority_of(id)
        Integer(control.get_network(id, PRIORITY).to_s.strip, 10)
      rescue ArgumentError, TypeError
        0
      end

      def ok?(reply)
        reply.to_s.strip == OK
      end

      def ok!(reply, action)
        return true if ok?(reply)

        raise Failure, "wpa_supplicant rejected #{action}"
      end

      # The one place daemon trouble becomes a message instead of an
      # exception. ArgumentError belongs here because the adapter raises it
      # for a value it cannot frame — a password with a newline in it.
      def guard(action)
        yield
      rescue Network::WpaControl::Error, Failure, ArgumentError,
             SystemCallError, IOError => e
        notify(:error, "#{action} failed: #{e.message}")
        nil
      end

      # Cleanup that must not mask the failure it is cleaning up after.
      def quietly
        yield
      rescue StandardError
        nil
      end
    end
  end
end
