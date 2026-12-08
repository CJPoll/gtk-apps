# frozen_string_literal: true

require 'test_helper'
require 'support/fake_wpa_supplicant'

# Integration tests for the request/reply client, driven against a scripted
# UNIX datagram server rather than the live daemon.
class NetworkWpaControlTest < Minitest::Test
  def setup
    @fake = FakeWpaSupplicant.new.start
  end

  def teardown
    @control&.close
    @fake.stop
  end

  def control(**options)
    @control = Network::WpaControl.new(interface: @fake.interface,
                                       socket_dir: @fake.socket_dir, **options)
  end

  def test_request_returns_the_reply_verbatim
    @fake.on('SCAN_RESULTS', "bssid / frequency\naa:bb\t2412\t-40\t[ESS]\tHalda\n")

    assert_equal "bssid / frequency\naa:bb\t2412\t-40\t[ESS]\tHalda\n", control.scan_results
  end

  def test_reply_is_not_parsed_or_stripped
    @fake.on('ADD_NETWORK', "3\n")

    assert_equal "3\n", control.add_network
  end

  def test_ping_round_trips
    assert_equal "PONG\n", control.ping
  end

  def test_convenience_methods_send_the_documented_commands
    client = control
    %i[status signal_poll scan scan_results list_networks add_network save_config
       disconnect reconnect].each { |command| client.public_send(command) }

    assert_equal %w[STATUS SIGNAL_POLL SCAN SCAN_RESULTS LIST_NETWORKS ADD_NETWORK
                    SAVE_CONFIG DISCONNECT RECONNECT], @fake.commands
  end

  def test_network_commands_carry_their_id
    client = control
    client.select_network(2)
    client.enable_network(2)
    client.remove_network(2)
    client.get_network(2, 'priority')

    assert_equal ['SELECT_NETWORK 2', 'ENABLE_NETWORK 2', 'REMOVE_NETWORK 2',
                  'GET_NETWORK 2 priority'], @fake.commands
  end

  def test_set_network_leaves_bare_values_unquoted
    control.set_network(0, 'key_mgmt', 'NONE')

    assert_equal ['SET_NETWORK 0 key_mgmt NONE'], @fake.commands
  end

  def test_set_network_quotes_string_values
    control.set_network(0, 'ssid', 'Halda 5G')

    assert_equal ['SET_NETWORK 0 ssid "Halda 5G"'], @fake.commands
  end

  # The daemon reads a quoted value literally up to the last quote, so
  # escaping would store a different key than the one the user typed.
  def test_set_network_sends_quotes_and_backslashes_literally
    control.set_network(0, 'psk', 'a"b\\c')

    assert_equal ['SET_NETWORK 0 psk "a"b\\c"'], @fake.commands
  end

  def test_set_network_quotes_every_free_text_variable
    client = control
    client.set_network(0, 'identity', 'user')
    client.set_network(0, 'password', 'pw')
    client.set_network(0, 'phase2', 'auth=MSCHAPV2')

    assert_equal ['SET_NETWORK 0 identity "user"', 'SET_NETWORK 0 password "pw"',
                  'SET_NETWORK 0 phase2 "auth=MSCHAPV2"'], @fake.commands
  end

  def test_set_network_leaves_keyword_variables_bare
    client = control
    client.set_network(0, 'key_mgmt', 'WPA-EAP')
    client.set_network(0, 'eap', 'PEAP')
    client.set_network(0, 'priority', 3)

    assert_equal ['SET_NETWORK 0 key_mgmt WPA-EAP', 'SET_NETWORK 0 eap PEAP',
                  'SET_NETWORK 0 priority 3'], @fake.commands
  end

  def test_set_network_quoting_can_be_forced_for_unknown_variables
    client = control
    client.set_network(0, 'bgscan', 'simple:30:-70:3600', quote: true)
    client.set_network(0, 'ssid', 'literal', quote: false)

    assert_equal ['SET_NETWORK 0 bgscan "simple:30:-70:3600"',
                  'SET_NETWORK 0 ssid literal'], @fake.commands
  end

  def test_set_network_rejects_values_that_would_break_command_framing
    client = control
    error = assert_raises(ArgumentError) { client.set_network(0, 'psk', "secret\nDISCONNECT") }

    refute_includes error.message, 'secret', 'credentials must never reach an error message'
    assert_empty @fake.commands
  end

  def test_request_times_out_when_the_daemon_stays_silent
    @fake.silence('SCAN')
    client = control(timeout: 0.2)

    assert_raises(Network::WpaControl::TimeoutError) { client.scan }
  end

  def test_a_reply_arriving_after_its_timeout_is_discarded
    @fake.silence('SCAN')
    client = control(timeout: 0.2)
    assert_raises(Network::WpaControl::TimeoutError) { client.scan }

    # A UNIX datagram send lands in the peer's receive queue before it
    # returns, so once the server thread has seen SCAN the late reply is
    # unambiguously pending on the client socket.
    @fake.wait_for_command('SCAN')
    @fake.send_to_last_client("OK\n")

    assert_equal "PONG\n", client.ping
  end

  def test_missing_interface_socket_raises_unavailable
    assert_raises(Network::WpaControl::UnavailableError) do
      Network::WpaControl.new(interface: 'no-such-iface', socket_dir: @fake.socket_dir)
    end
  end

  def test_interfaces_lists_only_sockets_in_the_directory
    File.write(File.join(@fake.socket_dir, 'notes.txt'), 'not a socket')

    assert_equal [@fake.interface], Network::WpaControl.interfaces(socket_dir: @fake.socket_dir)
  end

  def test_interfaces_is_empty_when_the_directory_is_absent
    assert_empty Network::WpaControl.interfaces(socket_dir: '/nonexistent/wpa_supplicant')
  end

  def test_each_instance_binds_its_own_client_path
    first = control
    second = Network::WpaControl.new(interface: @fake.interface, socket_dir: @fake.socket_dir)

    refute_equal first.client_path, second.client_path
    assert_equal "PONG\n", first.ping
    assert_equal "PONG\n", second.ping
  ensure
    second&.close
  end

  def test_close_unlinks_the_client_path_and_is_idempotent
    client = control
    path = client.client_path
    assert_path_exists path

    client.close
    client.close

    refute File.exist?(path), 'client socket path should be unlinked on close'
  end

  def test_open_closes_the_client_after_the_block
    closed_path = Network::WpaControl.open(interface: @fake.interface,
                                           socket_dir: @fake.socket_dir) do |client|
      assert_equal "PONG\n", client.ping
      client.client_path
    end

    refute File.exist?(closed_path)
  end
end
