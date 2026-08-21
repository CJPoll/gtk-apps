# frozen_string_literal: true

require 'test_helper'
require 'support/fake_wpa_supplicant'

# Integration tests for the ATTACH event listener against a scripted server.
class NetworkWpaEventsTest < Minitest::Test
  SCAN_RESULTS = '<3>CTRL-EVENT-SCAN-RESULTS'
  CONNECTED = '<3>CTRL-EVENT-CONNECTED - Connection to aa:bb:cc:dd:ee:ff completed'

  def setup
    @fake = FakeWpaSupplicant.new.start
  end

  def teardown
    @events&.close
    @fake.stop
  end

  def events
    @events = Network::WpaEvents.new(interface: @fake.interface, socket_dir: @fake.socket_dir)
  end

  def test_attaches_on_open
    listener = events

    assert_predicate listener, :attached?
    assert_equal ['ATTACH'], @fake.commands
  end

  def test_refused_attach_raises_and_releases_the_socket
    @fake.on('ATTACH', "FAIL\n")
    before = client_paths

    error = assert_raises(Network::WpaEvents::AttachError) do
      Network::WpaEvents.new(interface: @fake.interface, socket_dir: @fake.socket_dir)
    end

    assert_match(/FAIL/, error.message)
    assert_equal before, client_paths, 'a refused ATTACH must not leak a bound client socket'
  end

  def test_missing_interface_socket_raises_unavailable
    assert_raises(Network::WpaEvents::UnavailableError) do
      Network::WpaEvents.new(interface: 'no-such-iface', socket_dir: @fake.socket_dir)
    end
  end

  def test_drain_returns_pushed_events_in_order
    listener = events
    @fake.push_event(SCAN_RESULTS)
    @fake.push_event(CONNECTED)

    assert_equal [SCAN_RESULTS, CONNECTED], listener.drain
  end

  def test_drain_yields_each_line_to_a_block
    listener = events
    @fake.push_event(SCAN_RESULTS)
    seen = []

    listener.drain { |line| seen << line }

    assert_equal [SCAN_RESULTS], seen
  end

  def test_drain_is_empty_when_nothing_is_pending
    assert_empty events.drain
  end

  def test_drain_consumes_what_it_returns
    listener = events
    @fake.push_event(SCAN_RESULTS)
    listener.drain

    assert_empty listener.drain
  end

  def test_drain_splits_a_batched_datagram_and_drops_blank_lines
    listener = events
    @fake.push_event("#{SCAN_RESULTS}\n#{CONNECTED}\n")

    assert_equal [SCAN_RESULTS, CONNECTED], listener.drain
  end

  def test_io_becomes_readable_when_an_event_arrives
    listener = events

    assert_nil IO.select([listener.io], nil, nil, 0), 'idle socket must not be readable'
    @fake.push_event(SCAN_RESULTS)

    refute_nil IO.select([listener.io], nil, nil, FakeWpaSupplicant::DEFAULT_TIMEOUT)
  end

  def test_close_detaches_and_unlinks_the_client_path
    listener = events
    path = listener.client_path

    listener.close

    assert @fake.wait_for_command('DETACH')
    refute_predicate listener, :attached?
    refute File.exist?(path), 'client socket path should be unlinked on close'
  end

  def test_close_is_idempotent
    listener = events
    listener.close
    listener.close

    assert_equal %w[ATTACH DETACH], @fake.commands
  end

  private

  def client_paths
    Dir.glob(File.join(ENV['XDG_RUNTIME_DIR'] || Dir.tmpdir, 'airlock-*')).sort
  end
end
