# frozen_string_literal: true

module Airlock
  class Window < Gtk::Window
    include GtkKit::Timers

    DEFAULT_WIDTH = 520
    DEFAULT_HEIGHT = 640

    # Scan results go stale as the user (or the laptop) moves. wpa_supplicant
    # keeps the last table until the next sweep, so a periodic scan is the
    # only thing that refreshes it.
    SCAN_INTERVAL_SECONDS = 30

    def initialize(application:)
      super()
      set_application(application)
      set_title('Airlock')
      set_default_size(DEFAULT_WIDTH, DEFAULT_HEIGHT)

      @known_networks = []
      @prompted = nil
      @wifi = build_wifi_manager

      setup_ui
      signal_connect('destroy') { @wifi&.close }
      start_wifi
    end

    private

    # The framework layer builds the managers and nothing else; a nil manager
    # is a machine with no wireless interface, which the panel says outright
    # rather than failing later on every button.
    def build_wifi_manager
      interface = Managers::WifiManager.available_interfaces.first
      return nil unless interface

      Managers::WifiManager.new(interface: interface)
    end

    def setup_ui
      root = Gtk::Box.new(:vertical, 12)
      root.add_css_class('airlock-root')

      @banner = UI::ErrorBanner.new
      root.append(@banner)
      root.append(@wifi ? build_wifi_panel : missing_interface_notice)

      set_child(root)
    end

    def build_wifi_panel
      @wifi_panel = UI::WifiPanel.new(
        on_refresh: method(:request_scan),
        on_connect: method(:connect_to),
        on_move: method(:move_known),
        on_forget: method(:forget)
      )
    end

    def missing_interface_notice
      label = Gtk::Label.new('No wifi interface')
      label.vexpand = true
      label.add_css_class('list-placeholder')
      label
    end

    # --- wiring ---------------------------------------------------------

    # The manager publishes; the window renders. Nothing here reaches back
    # into the manager from a callback except to ask for the state that the
    # event just invalidated.
    def start_wifi
      return unless @wifi

      @wifi.on_state_change { |status| handle_state_change(status) }
      @wifi.on_scan_results { |access_points| @wifi_panel.render_access_points(access_points) }
      @wifi.on_auth_failure { |ssid| handle_auth_failure(ssid) }
      @wifi.on_error { |message| @banner.report(message) }
      @wifi.start

      @wifi_panel.render_status(@wifi.status)
      # The daemon's last scan table fills the list at once; the fresh sweep
      # replaces it when its results event arrives.
      @wifi.refresh_scan_results
      refresh_known_networks
      request_scan
      every_seconds(SCAN_INTERVAL_SECONDS) { request_scan }
    end

    def handle_state_change(status)
      @wifi_panel.render_status(status)
      return unless status&.connected?

      # An association that succeeded ends whatever prompt led to it, and may
      # have added a network to the saved list.
      @prompted = nil
      refresh_known_networks
    end

    def handle_auth_failure(ssid)
      attempt = @prompted
      @prompted = nil
      name = ssid || attempt&.ssid || 'the network'
      @banner.report("#{name} rejected those credentials")
      refresh_known_networks

      return unless attempt && (ssid.nil? || ssid == attempt.ssid)

      prompt_for_credentials(attempt, error: "#{name} rejected those credentials. Try again.")
    end

    # --- actions --------------------------------------------------------

    def request_scan
      @wifi_panel.scanning = @wifi.scan
    end

    # A network wpa_supplicant already has is joined by id — its credentials
    # are already stored, and re-adding it would duplicate the entry.
    def connect_to(access_point)
      @banner.clear
      known = @known_networks.find { |network| network.ssid == access_point.ssid }
      return @wifi.connect_known(known.id) if known

      if Network::Security.requires_credentials?(access_point.security)
        prompt_for_credentials(access_point)
      else
        @wifi.connect_open(access_point.ssid)
      end
    end

    def prompt_for_credentials(access_point, error: nil)
      dialog = UI::ConnectDialog.new(parent: self, ssid: access_point.ssid,
                                     security: access_point.security, error: error)
      dialog.ask do |credentials|
        next unless credentials

        @prompted = access_point
        submit(access_point, credentials)
      end
    end

    def submit(access_point, credentials)
      if access_point.security == :eap
        @wifi.connect_eap(access_point.ssid, identity: credentials[:identity],
                                             password: credentials[:password])
      else
        @wifi.connect_psk(access_point.ssid, credentials[:passphrase])
      end
    end

    def move_known(id, direction)
      ids = @known_networks.map(&:id)
      reordered = Domain::KnownOrder.move(ids, id, direction)
      return if reordered == ids

      refresh_known_networks(@wifi.reorder(reordered))
    end

    def forget(id)
      refresh_known_networks(@wifi.forget(id))
    end

    # The manager answers commands with the resulting list, so the window
    # re-renders from the daemon's state rather than its own bookkeeping.
    def refresh_known_networks(networks = nil)
      @known_networks = networks || @wifi.known_networks
      @wifi_panel.render_known_networks(@known_networks)
    end
  end
end
