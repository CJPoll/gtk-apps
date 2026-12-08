# frozen_string_literal: true

require 'test_helper'
require 'support/fake_wpa_control'

# The wifi orchestration layer, driven against faked adapters. No sockets, no
# GLib main loop, no sleeps: events are delivered by pushing raw lines onto
# the fake event adapter and calling #pump, which is exactly what the GLib
# watch does in the running app.
class AirlockWifiManagerTest < Minitest::Test
  SCAN_RESULTS = <<~RESULTS
    bssid / frequency / signal level / flags / ssid
    88:da:36:71:ee:de\t5745\t-52\t[WPA2-PSK-CCMP][ESS]\tHalda
    aa:bb:cc:dd:ee:ff\t2412\t-71\t[ESS]\tCafe Wifi
  RESULTS

  NETWORKS = <<~NETWORKS
    network id / ssid / bssid / flags
    0\tHalda\tany\t[CURRENT]
    1\tCafe Wifi\tany\t[DISABLED]
    2\tOld Office\tany\t[TEMP-DISABLED]
  NETWORKS

  # What LIST_NETWORKS reports after SELECT_NETWORK 1 completes: the chosen
  # network is current and every other enabled one was disabled by the select.
  AFTER_SELECT = <<~NETWORKS
    network id / ssid / bssid / flags
    0\tHalda\tany\t[DISABLED]
    1\tCafe Wifi\tany\t[CURRENT]
    2\tOld Office\tany\t[TEMP-DISABLED]
  NETWORKS

  STATUS = <<~STATUS
    bssid=88:da:36:71:ee:de
    freq=5745
    ssid=Halda
    id=0
    mode=station
    wpa_state=COMPLETED
    key_mgmt=WPA2-PSK+FT/PSK
  STATUS

  SIGNAL_POLL = <<~SIGNAL
    RSSI=-52
    LINKSPEED=780
    NOISE=-92
    FREQUENCY=5745
  SIGNAL

  SCAN_RESULTS_EVENT = '<3>CTRL-EVENT-SCAN-RESULTS '
  CONNECTED_EVENT = '<3>CTRL-EVENT-CONNECTED - Connection to 88:da:36:71:ee:de ' \
                    'completed [id=%<id>d id_str=]'
  DISCONNECTED_EVENT = '<3>CTRL-EVENT-DISCONNECTED bssid=88:da:36:71:ee:de reason=3'
  WRONG_KEY_EVENT = '<3>CTRL-EVENT-SSID-TEMP-DISABLED id=%<id>d ssid="%<ssid>s" ' \
                    'auth_failures=1 duration=10 reason=WRONG_KEY'

  def manager(replies = {})
    @control = FakeWpaControl.new({ list_networks: NETWORKS, scan_results: SCAN_RESULTS,
                                    status: STATUS, signal_poll: SIGNAL_POLL }.merge(replies))
    @events = FakeWpaEvents.new
    @manager = Airlock::Managers::WifiManager.new(interface: 'wlo1', control: @control,
                                                  events: @events)
  end

  def pump(*lines)
    @events.push(*lines)
    @manager.pump
  end

  def connected(id: 0)
    format(CONNECTED_EVENT, id: id)
  end

  def wrong_key(id:, ssid: 'Cafe Wifi')
    format(WRONG_KEY_EVENT, id: id, ssid: ssid)
  end

  # --- scanning -----------------------------------------------------------

  def test_scan_asks_the_daemon_to_scan
    wifi = manager

    assert wifi.scan
    assert_equal [[:scan]], @control.calls
  end

  def test_scan_reports_a_busy_daemon_without_raising
    wifi = manager(scan: "FAIL-BUSY\n")

    refute wifi.scan
    refute_predicate wifi, :scanning?
  end

  def test_scanning_stays_true_until_results_arrive
    wifi = manager
    wifi.scan

    assert_predicate wifi, :scanning?
    pump(SCAN_RESULTS_EVENT)
    refute_predicate wifi, :scanning?
  end

  def test_scan_results_event_publishes_access_points
    wifi = manager
    published = nil
    wifi.on_scan_results { |points| published = points }

    pump(SCAN_RESULTS_EVENT)

    assert_equal ['Halda', 'Cafe Wifi'], published.map(&:ssid)
    assert_equal :psk, published.first.security
  end

  def test_scan_results_are_marked_known_from_the_configured_networks
    wifi = manager
    published = nil
    wifi.on_scan_results { |points| published = points }

    pump(SCAN_RESULTS_EVENT)

    assert(published.all?(&:known?))
  end

  def test_unknown_events_publish_nothing
    wifi = manager
    published = false
    wifi.on_scan_results { published = true }

    pump('<3>CTRL-EVENT-BSS-ADDED 4 88:da:36:71:ee:de')

    refute published
    assert_empty @control.calls
  end

  # --- connecting to a known network --------------------------------------

  def test_connect_known_selects_the_network
    wifi = manager
    wifi.connect_known(1)

    assert_equal [[:list_networks], [:select_network, 1]], @control.calls
  end

  def test_connecting_to_a_known_network_never_saves_the_config
    wifi = manager(list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_known(1)
    pump(connected(id: 1))

    refute_includes @control.commands, :save_config
  end

  # SELECT_NETWORK disables every other network, which would kill auto-join
  # for good if it were left that way.
  def test_a_completed_selection_re_enables_the_other_networks
    wifi = manager(list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_known(1)
    pump(connected(id: 1))

    assert_equal [[:enable_network, 0]], @control.calls_of(:enable_network)
  end

  def test_re_enabling_leaves_temporarily_disabled_networks_alone
    wifi = manager(list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_known(1)
    pump(connected(id: 1))

    refute @control.called?(:enable_network, 2)
  end

  # Network 1 is disabled in NETWORKS: the user did that, so it stays off.
  def test_re_enabling_leaves_networks_the_user_disabled_alone
    after = "network id / ssid / bssid / flags\n0\tHalda\tany\t[DISABLED]\n" \
            "1\tCafe Wifi\tany\t[DISABLED]\n2\tOld Office\tany\t[CURRENT]\n"
    wifi = manager(list_networks: [NETWORKS, after])
    wifi.connect_known(2)
    pump(connected(id: 2))

    assert @control.called?(:enable_network, 0)
    refute @control.called?(:enable_network, 1)
  end

  def test_a_wrong_key_re_enables_the_networks_the_select_disabled
    wifi = manager(list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_known(1)
    pump(wrong_key(id: 1, ssid: 'Cafe Wifi'))

    assert @control.called?(:enable_network, 0)
  end

  # --- connecting to a new network ----------------------------------------

  # ENABLE_NETWORK alone does not move an existing association, so the new
  # network must also be selected or nothing happens while connected.
  def test_a_new_network_is_selected_not_only_enabled
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'hunter2')

    assert_operator @control.commands.index(:select_network), :>, @control.commands.index(:enable_network)
    assert @control.called?(:select_network, 7)
  end

  # wpa_supplicant's default key_mgmt omits SAE, so WPA3-only networks need it
  # stated.
  def test_a_psk_network_allows_sae_key_management
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'hunter2')

    assert @control.called?(:set_network, 7, 'key_mgmt', 'WPA-PSK SAE')
  end

  # The select disabled the other networks; SAVE_CONFIG must not persist that.
  def test_a_new_network_re_enables_others_before_saving
    wifi = manager(add_network: "7\n", list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    pump(connected(id: 7))

    commands = @control.commands
    assert_operator @control.calls.index([:enable_network, 0]), :<, commands.index(:save_config)
  end

  # A failed ATTACH after the control socket opened must not leak that socket.
  def test_a_failed_event_attach_closes_the_already_open_control_socket
    control = FakeWpaControl.new
    assert_raises(Network::WpaSocket::Error) do
      Airlock::Managers::WifiManager.new(interface: 'airlock-test-nonexistent0', control: control)
    end

    assert_predicate control, :closed?
  end

  def test_connect_psk_configures_and_enables_a_new_network
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'hunter2')

    assert_equal [[:list_networks],
                  [:add_network],
                  [:set_network, 7, 'ssid', 'Cafe Wifi'],
                  [:set_network, 7, 'key_mgmt', 'WPA-PSK SAE'],
                  [:set_network, 7, 'psk', 'hunter2'],
                  [:enable_network, 7],
                  [:select_network, 7]], @control.calls
  end

  def test_connect_open_sets_no_credentials
    wifi = manager(add_network: "7\n")
    wifi.connect_open('Cafe Wifi')

    assert_equal [[:list_networks],
                  [:add_network],
                  [:set_network, 7, 'ssid', 'Cafe Wifi'],
                  [:set_network, 7, 'key_mgmt', 'NONE'],
                  [:enable_network, 7],
                  [:select_network, 7]], @control.calls
  end

  def test_connect_eap_configures_peap_mschapv2
    wifi = manager(add_network: "7\n")
    wifi.connect_eap('Startup BLDG1', identity: 'cjpoll', password: 'hunter2')

    assert_equal [[:list_networks],
                  [:add_network],
                  [:set_network, 7, 'ssid', 'Startup BLDG1'],
                  [:set_network, 7, 'key_mgmt', 'WPA-EAP'],
                  [:set_network, 7, 'eap', 'PEAP'],
                  [:set_network, 7, 'identity', 'cjpoll'],
                  [:set_network, 7, 'password', 'hunter2'],
                  [:set_network, 7, 'phase2', 'auth=MSCHAPV2'],
                  [:enable_network, 7],
                  [:select_network, 7]], @control.calls
  end

  # The whole point of deferring SAVE_CONFIG: only credentials that worked
  # reach wpa_supplicant.conf.
  def test_a_new_network_is_saved_once_it_associates
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    pump(connected(id: 7))

    assert_includes @control.commands, :save_config
  end

  def test_a_new_network_is_not_saved_before_it_associates
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'hunter2')

    refute_includes @control.commands, :save_config
  end

  # A background roam back to the home network must not be mistaken for the
  # pending connection completing.
  def test_a_connection_to_another_network_does_not_save_the_pending_one
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    pump(connected(id: 0))

    refute_includes @control.commands, :save_config
  end

  def test_a_failed_add_network_reports_an_error
    wifi = manager(add_network: "FAIL\n")
    message = nil
    wifi.on_error { |text| message = text }

    assert_nil wifi.connect_psk('Cafe Wifi', 'hunter2')
    assert_includes message, 'Cafe Wifi'
  end

  def test_a_half_configured_network_is_removed_again
    wifi = manager(add_network: "7\n", set_network: ["OK\n", "FAIL\n"])
    wifi.on_error { |_text| nil }

    wifi.connect_psk('Cafe Wifi', 'hunter2')

    assert @control.called?(:remove_network, 7)
    refute_includes @control.commands, :enable_network
  end

  def test_an_unsendable_credential_is_an_error_not_a_crash
    wifi = manager(add_network: "7\n",
                   set_network: ArgumentError.new('newlines are unsendable'))
    message = nil
    wifi.on_error { |text| message = text }

    wifi.connect_psk('Cafe Wifi', "hunter2\nDISCONNECT")

    assert_includes message, 'Cafe Wifi'
    refute_includes message, 'hunter2'
  end

  # --- opening ---------------------------------------------------------

  def test_open_reports_an_unreachable_socket_instead_of_raising
    opened = Airlock::Managers::WifiManager.open(interfaces: ['airlock-test-nonexistent0'])

    assert_nil opened.manager
    assert_match(/wifi unavailable/, opened.error)
    assert_match(/wheel/, opened.error)
  end

  def test_open_with_no_wireless_interface_is_not_an_error
    opened = Airlock::Managers::WifiManager.open(interfaces: [])

    assert_nil opened.manager
    assert_nil opened.error
  end

  # Selecting the network already associated yields no CONNECTED event, so
  # the attempt would stay open and auto-join stay off.
  def test_selecting_the_current_network_is_a_no_op
    wifi = manager
    wifi.connect_known(0)

    refute @control.called?(:select_network, 0)
  end

  # Quitting mid-attempt must not leave the daemon with other networks
  # disabled or an unsaved entry in it.
  def test_close_undoes_an_attempt_in_flight
    wifi = manager(add_network: "7\n", list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    wifi.close

    assert @control.called?(:remove_network, 7)
    assert @control.called?(:enable_network, 0)
  end

  # --- attempts that never resolve -----------------------------------------

  # An AP out of range or an EAP rejection sends neither CONNECTED nor a
  # wrong-key event, so the next action has to undo the stale attempt.
  def test_a_stale_new_network_is_removed_before_the_next_attempt
    wifi = manager(add_network: ["7\n", "8\n"], list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    wifi.connect_psk('Other', 'hunter3')

    assert @control.called?(:remove_network, 7)
    assert @control.called?(:enable_network, 0)
  end

  def test_a_stale_attempt_does_not_make_the_next_one_think_networks_were_user_disabled
    wifi = manager(add_network: ["7\n", "8\n"],
                   list_networks: [NETWORKS, AFTER_SELECT, NETWORKS, AFTER_SELECT])
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    wifi.connect_psk('Other', 'hunter3')
    pump(connected(id: 8))

    assert_operator @control.calls_of(:enable_network).count([:enable_network, 0]), :>=, 2
  end

  def test_forgetting_a_network_undoes_a_stale_attempt_before_saving
    wifi = manager(add_network: "7\n", list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    wifi.forget(2)

    commands = @control.commands
    assert_operator commands.rindex(:enable_network), :<, commands.rindex(:save_config)
    assert @control.called?(:remove_network, 7)
  end

  def test_reordering_undoes_a_stale_attempt_before_saving
    wifi = manager(add_network: "7\n", list_networks: [NETWORKS, AFTER_SELECT])
    wifi.connect_psk('Cafe Wifi', 'hunter2')
    wifi.reorder([0, 1, 2])

    assert @control.called?(:remove_network, 7)
    assert_operator @control.commands.rindex(:enable_network), :<, @control.commands.rindex(:save_config)
  end

  # --- wrong password -----------------------------------------------------

  def test_a_wrong_key_removes_the_network_it_just_added
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'wrong')
    pump(wrong_key(id: 7))

    assert @control.called?(:remove_network, 7)
    refute_includes @control.commands, :save_config
  end

  def test_a_wrong_key_reports_the_network_that_failed
    wifi = manager(add_network: "7\n")
    failed = nil
    wifi.on_auth_failure { |ssid| failed = ssid }

    wifi.connect_psk('Cafe Wifi', 'wrong')
    pump(wrong_key(id: 7))

    assert_equal 'Cafe Wifi', failed
  end

  # The saved network is the user's; a changed password is not grounds for
  # deleting it behind their back.
  def test_a_wrong_key_on_a_known_network_keeps_the_network
    wifi = manager
    failed = nil
    wifi.on_auth_failure { |ssid| failed = ssid }

    wifi.connect_known(1)
    pump(wrong_key(id: 1))

    refute_includes @control.commands, :remove_network
    assert_equal 'Cafe Wifi', failed
  end

  def test_a_wrong_key_for_someone_elses_network_removes_nothing
    wifi = manager(add_network: "7\n")
    failed = nil
    wifi.on_auth_failure { |ssid| failed = ssid }

    wifi.connect_psk('Cafe Wifi', 'hunter2')
    pump(wrong_key(id: 3, ssid: 'Old Office'))

    refute @control.called?(:remove_network, 7)
    assert_equal 'Old Office', failed
  end

  def test_a_removed_pending_network_is_not_saved_by_a_later_connection
    wifi = manager(add_network: "7\n")
    wifi.connect_psk('Cafe Wifi', 'wrong')
    pump(wrong_key(id: 7))
    pump(connected(id: 0))

    refute_includes @control.commands, :save_config
  end

  # --- known networks -----------------------------------------------------

  def test_known_networks_are_enriched_with_their_priority
    wifi = manager([:get_network, 0, 'priority'] => "3\n",
                   [:get_network, 1, 'priority'] => "5\n",
                   [:get_network, 2, 'priority'] => "1\n")

    assert_equal [5, 3, 1], wifi.known_networks.map(&:priority)
    assert_equal ['Cafe Wifi', 'Halda', 'Old Office'], wifi.known_networks.map(&:ssid)
  end

  def test_an_unset_priority_reads_as_zero
    wifi = manager(get_network: "FAIL\n")

    assert_equal [0, 0, 0], wifi.known_networks.map(&:priority)
  end

  # wpa_supplicant breaks priority ties by network id, so the UI must too.
  def test_equal_priorities_are_ordered_by_network_id
    wifi = manager(get_network: "2\n")

    assert_equal [0, 1, 2], wifi.known_networks.map(&:id)
  end

  def test_known_networks_carry_their_listed_state
    wifi = manager

    assert_predicate wifi.known_networks.find { |known| known.id.zero? }, :current?
    assert_predicate wifi.known_networks.find { |known| known.id == 2 }, :temp_disabled?
  end

  # --- forgetting and reordering ------------------------------------------

  def test_forget_removes_the_network_and_persists
    wifi = manager
    wifi.forget(1)

    assert_equal [[:remove_network, 1], [:save_config]], @control.calls.first(2)
  end

  def test_forget_answers_with_the_remaining_networks
    remaining = <<~NETWORKS
      network id / ssid / bssid / flags
      0\tHalda\tany\t[CURRENT]
    NETWORKS
    wifi = manager(list_networks: [NETWORKS, remaining])
    wifi.known_networks

    assert_equal ['Halda'], wifi.forget(1).map(&:ssid)
  end

  # Priorities are arbitrary ints with no defined tiebreak, so every move
  # renumbers all of them rather than swapping two values.
  def test_reorder_reassigns_every_priority_descending
    wifi = manager
    wifi.reorder([2, 0, 1])

    assert_equal [[:set_network, 2, 'priority', 3],
                  [:set_network, 0, 'priority', 2],
                  [:set_network, 1, 'priority', 1]], @control.calls_of(:set_network)
  end

  def test_reorder_persists_once_after_every_priority_is_set
    wifi = manager
    wifi.reorder([2, 0, 1])
    commands = @control.commands

    assert_equal 1, commands.count(:save_config)
    assert_operator commands.index(:save_config), :>, commands.rindex(:set_network)
  end

  def test_reorder_answers_with_the_new_order
    wifi = manager([:get_network, 2, 'priority'] => "3\n",
                   [:get_network, 0, 'priority'] => "2\n",
                   [:get_network, 1, 'priority'] => "1\n")

    assert_equal [2, 0, 1], wifi.reorder([2, 0, 1]).map(&:id)
  end

  # --- status -------------------------------------------------------------

  def test_status_merges_the_association_with_the_signal_poll
    wifi = manager
    status = wifi.status

    assert_equal 'COMPLETED', status.wpa_state
    assert_equal 'Halda', status.ssid
    assert_equal '88:da:36:71:ee:de', status.bssid
    assert_equal 5745, status.freq_mhz
    assert_equal(-52, status.signal_dbm)
    assert_predicate status, :connected?
  end

  def test_status_survives_a_signal_poll_that_fails_while_disconnected
    wifi = manager(status: "wpa_state=DISCONNECTED\n", signal_poll: "FAIL\n")
    status = wifi.status

    assert_nil status.signal_dbm
    refute_predicate status, :connected?
  end

  def test_a_connection_event_publishes_the_new_state
    wifi = manager
    published = nil
    wifi.on_state_change { |status| published = status }

    pump(connected(id: 0))

    assert_equal 'Halda', published.ssid
  end

  def test_a_disconnection_publishes_the_new_state
    wifi = manager(status: "wpa_state=SCANNING\n", signal_poll: "FAIL\n")
    published = nil
    wifi.on_state_change { |status| published = status }

    pump(DISCONNECTED_EVENT)

    assert_equal 'SCANNING', published.wpa_state
  end

  # --- error handling -----------------------------------------------------

  def test_an_unreachable_socket_is_reported_not_raised
    wifi = manager(scan: Network::WpaControl::UnavailableError.new('no such socket'))
    message = nil
    wifi.on_error { |text| message = text }

    refute wifi.scan
    assert_includes message, 'no such socket'
  end

  def test_a_failing_listing_answers_with_no_networks
    wifi = manager(list_networks: Network::WpaControl::TimeoutError.new('timed out'))
    wifi.on_error { |_text| nil }

    assert_empty wifi.known_networks
  end

  # An exception escaping a callback would unwind out of the GLib main loop
  # and take the process with it.
  def test_a_failing_callback_does_not_escape_the_event_pump
    wifi = manager
    wifi.on_scan_results { raise 'boom' }

    _out, err = capture_io { pump(SCAN_RESULTS_EVENT) }

    assert_includes err, 'boom'
  end

  # --- passthroughs and lifecycle -----------------------------------------

  def test_disconnect_and_reconnect_reach_the_daemon
    wifi = manager
    wifi.disconnect
    wifi.reconnect

    assert_equal %i[disconnect reconnect], @control.commands
  end

  def test_close_shuts_both_sockets_down
    wifi = manager
    wifi.close

    assert_predicate @control, :closed?
    assert_predicate @events, :closed?
  end

  def test_pump_consumes_every_queued_line
    wifi = manager
    published = 0
    wifi.on_scan_results { published += 1 }

    pump(SCAN_RESULTS_EVENT, SCAN_RESULTS_EVENT)
    wifi.pump

    assert_equal 2, published
  end
  # --- interface discovery ---------------------------------------------

  def test_available_interfaces_are_wifi_links_that_have_a_control_socket
    sockets = Class.new { def self.interfaces = %w[p2p-dev-wlo1 wlo1] }
    links = Class.new do
      def self.all
        [Network::Link.new(name: 'wlo1', kind: :wifi),
         Network::Link.new(name: 'enp5s0', kind: :ethernet)]
      end
    end

    assert_equal %w[wlo1],
                 Airlock::Managers::WifiManager.available_interfaces(control: sockets, links: links)
  end

  def test_a_control_socket_with_no_wifi_link_is_not_offered
    # wpa_supplicant also exposes p2p-dev-* sockets; they are not interfaces
    # anything can be connected on.
    sockets = Class.new { def self.interfaces = %w[p2p-dev-wlo1] }
    links = Class.new { def self.all = [Network::Link.new(name: 'wlo1', kind: :wifi)] }

    assert_empty Airlock::Managers::WifiManager.available_interfaces(control: sockets, links: links)
  end
end
