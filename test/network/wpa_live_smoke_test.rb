# frozen_string_literal: true

require 'test_helper'

# One read-only smoke test against the live wpa_supplicant, proving the socket
# discovery and framing this machine actually uses. Skipped wherever the
# daemon is absent or its socket is not group-writable for this user.
#
# PING is the only command here: it mutates nothing.
class NetworkWpaLiveSmokeTest < Minitest::Test
  SOCKET_DIR = Network::WpaControl::DEFAULT_SOCKET_DIR

  def test_ping_reaches_the_running_daemon
    interface = live_interface
    skip "no writable wpa_supplicant control socket in #{SOCKET_DIR}" unless interface

    Network::WpaControl.open(interface: interface, socket_dir: SOCKET_DIR) do |control|
      assert_equal 'PONG', control.ping.strip
    end
  end

  private

  def live_interface
    Network::WpaControl.interfaces(socket_dir: SOCKET_DIR).find do |name|
      File.writable?(File.join(SOCKET_DIR, name))
    end
  end
end
