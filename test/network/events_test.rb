# frozen_string_literal: true

require 'test_helper'

# Unsolicited control-socket lines → typed events. Only the events airlock
# acts on get a type of their own; everything else stays :unknown with its
# line intact so it can be logged without being interpreted.
class EventsTest < Minitest::Test
  def parse(line)
    Network::Events.parse(line)
  end

  def test_scan_results_event
    event = parse('<3>CTRL-EVENT-SCAN-RESULTS ')

    assert_equal :scan_results, event.type
    assert_empty event.payload.reject { |key, _| key == :raw }
  end

  def test_connected_event_carries_the_bssid
    event = parse('<3>CTRL-EVENT-CONNECTED - Connection to 88:da:36:71:ee:de completed [id=5 id_str=]')

    assert_equal :connected, event.type
    assert_equal '88:da:36:71:ee:de', event.payload[:bssid]
  end

  def test_connected_event_carries_the_network_id
    event = parse('<3>CTRL-EVENT-CONNECTED - Connection to 88:da:36:71:ee:de completed [id=5 id_str=]')

    assert_equal 5, event.payload[:id]
  end

  def test_disconnected_event_carries_bssid_and_reason
    event = parse('<3>CTRL-EVENT-DISCONNECTED bssid=88:da:36:71:ee:de reason=3 locally_generated=1')

    assert_equal :disconnected, event.type
    assert_equal '88:da:36:71:ee:de', event.payload[:bssid]
    assert_equal 3, event.payload[:reason]
    assert_equal 1, event.payload[:locally_generated]
  end

  def test_wrong_key_temp_disable_is_an_auth_failure
    event = parse(
      '<3>CTRL-EVENT-SSID-TEMP-DISABLED id=1 ssid="Halda" auth_failures=1 duration=10 reason=WRONG_KEY'
    )

    assert_equal :auth_failure, event.type
    assert_equal 1, event.payload[:id]
    assert_equal 'Halda', event.payload[:ssid]
    assert_equal 'WRONG_KEY', event.payload[:reason]
  end

  def test_auth_failure_ssid_may_contain_spaces
    event = parse(
      '<3>CTRL-EVENT-SSID-TEMP-DISABLED id=5 ssid="KGB Surveillance Van" auth_failures=2 duration=20 reason=WRONG_KEY'
    )

    assert_equal 'KGB Surveillance Van', event.payload[:ssid]
  end

  def test_auth_failure_ssid_may_contain_an_escaped_quote
    event = parse(
      '<3>CTRL-EVENT-SSID-TEMP-DISABLED id=5 ssid="say \\"hi\\"" auth_failures=2 duration=20 reason=WRONG_KEY'
    )

    assert_equal 'say "hi"', event.payload[:ssid]
    assert_equal :auth_failure, event.type
  end

  def test_auth_failure_ssid_bytes_are_decoded
    event = parse('<3>CTRL-EVENT-SSID-TEMP-DISABLED id=0 ssid="caf\\xc3\\xa9" reason=WRONG_KEY')

    assert_equal 'café', event.payload[:ssid]
  end

  def test_temp_disable_for_another_reason_is_not_an_auth_failure
    line = '<3>CTRL-EVENT-SSID-TEMP-DISABLED id=1 ssid="Halda" auth_failures=1 duration=10 reason=CONN_FAILED'
    event = parse(line)

    assert_equal :unknown, event.type
    assert_equal line, event.payload[:raw]
  end

  def test_unknown_events_keep_their_line
    line = '<3>CTRL-EVENT-BSS-ADDED 34 00:11:22:33:44:55'
    event = parse(line)

    assert_equal :unknown, event.type
    assert_equal line, event.payload[:raw]
  end

  def test_priority_prefix_is_optional
    assert_equal :scan_results, parse('CTRL-EVENT-SCAN-RESULTS').type
  end

  def test_multi_digit_priority_prefix_is_stripped
    assert_equal :scan_results, parse('<11>CTRL-EVENT-SCAN-RESULTS').type
  end

  def test_interface_prefixed_lines_are_understood
    # wpa_supplicant prefixes global-socket events with the interface name.
    assert_equal :scan_results, parse('<3>IFNAME=wlo1 CTRL-EVENT-SCAN-RESULTS').type
  end

  def test_trailing_whitespace_does_not_defeat_matching
    assert_equal :connected, parse("<3>CTRL-EVENT-CONNECTED - Connection to 88:da:36:71:ee:de completed\n").type
  end

  def test_every_event_keeps_its_line
    line = '<3>CTRL-EVENT-SCAN-RESULTS'

    assert_equal line, parse(line).payload[:raw]
  end

  def test_blank_lines_produce_no_event
    assert_nil parse('')
    assert_nil parse("\n")
  end

  def test_nil_produces_no_event
    assert_nil parse(nil)
  end
end
