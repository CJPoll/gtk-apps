# frozen_string_literal: true

require 'test_helper'
require 'support/fake_wpa_supplicant'
require 'glib2'

# One integration test for the half the unit tests deliberately skip: that
# #start really does put the event socket on the GLib main loop and that a
# pushed event line comes back out as published scan results.
#
# Everything here is real except the daemon — real sockets, real ATTACH, real
# main loop. The loop ends the moment the callback fires; the timeout is a
# deadline that fails the test, not a wait for a guessed duration.
class AirlockWifiManagerEventLoopTest < Minitest::Test
  RESULTS = <<~RESULTS
    bssid / frequency / signal level / flags / ssid
    88:da:36:71:ee:de\t5745\t-52\t[WPA2-PSK-CCMP][ESS]\tHalda
  RESULTS

  NETWORKS = <<~NETWORKS
    network id / ssid / bssid / flags
    0\tHalda\tany\t[CURRENT]
  NETWORKS

  DEADLINE_MS = 2_000

  def setup
    @fake = FakeWpaSupplicant.new.start
    @fake.on('SCAN_RESULTS', RESULTS).on('LIST_NETWORKS', NETWORKS)
    @manager = Airlock::Managers::WifiManager.new(
      interface: @fake.interface,
      control: Network::WpaControl.new(interface: @fake.interface,
                                       socket_dir: @fake.socket_dir),
      events: Network::WpaEvents.new(interface: @fake.interface,
                                     socket_dir: @fake.socket_dir)
    )
  end

  def teardown
    @manager.close
    @fake.stop
  end

  def test_a_pushed_event_reaches_the_manager_through_the_main_loop
    published = nil
    main_loop = GLib::MainLoop.new
    @manager.on_scan_results do |access_points|
      published = access_points
      main_loop.quit
    end
    @manager.start

    @fake.push_event('<3>CTRL-EVENT-SCAN-RESULTS ')

    refute run_until_quit(main_loop), 'the event never reached the manager'
    assert_equal ['Halda'], published&.map(&:ssid)
  end

  private

  # Runs the loop until something quits it; answers true if the deadline had
  # to do it.
  def run_until_quit(main_loop)
    expired = false
    deadline = GLib::Timeout.add(DEADLINE_MS) do
      expired = true
      main_loop.quit
      false
    end

    main_loop.run
    GLib::Source.remove(deadline) unless expired
    expired
  end
end
