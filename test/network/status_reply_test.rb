# frozen_string_literal: true

require 'test_helper'

# STATUS and SIGNAL_POLL both answer in key=value lines. STATUS keys are
# lowercase and SIGNAL_POLL keys uppercase, so the parser downcases both into
# one symbol-keyed vocabulary the manager can merge.
class StatusReplyTest < Minitest::Test
  STATUS = <<~REPLY
    bssid=88:da:36:71:ee:de
    freq=5745
    ssid=KGB Surveillance Van
    id=5
    mode=station
    pairwise_cipher=CCMP
    key_mgmt=WPA2-PSK
    wpa_state=COMPLETED
    ip_address=10.0.0.128
    address=28:0c:50:6a:86:82
  REPLY

  SIGNAL_POLL = <<~REPLY
    RSSI=-64
    LINKSPEED=648
    NOISE=9999
    FREQUENCY=5745
    WIDTH=80 MHz
    AVG_RSSI=-66
    AVG_BEACON_RSSI=-66
  REPLY

  def parse(text)
    Network::StatusReply.parse(text)
  end

  def test_status_keys_become_symbols
    assert_equal 'COMPLETED', parse(STATUS)[:wpa_state]
    assert_equal '88:da:36:71:ee:de', parse(STATUS)[:bssid]
  end

  def test_signal_poll_keys_are_downcased
    assert_equal(-64, parse(SIGNAL_POLL)[:rssi])
    assert_equal 5745, parse(SIGNAL_POLL)[:frequency]
  end

  def test_frequency_is_an_integer
    assert_equal 5745, parse(STATUS)[:freq]
  end

  def test_network_id_is_an_integer
    assert_equal 5, parse(STATUS)[:id]
  end

  def test_negative_signal_values_are_integers
    assert_equal(-66, parse(SIGNAL_POLL)[:avg_rssi])
    assert_equal(-66, parse(SIGNAL_POLL)[:avg_beacon_rssi])
  end

  def test_link_speed_and_noise_are_integers
    assert_equal 648, parse(SIGNAL_POLL)[:linkspeed]
    assert_equal 9999, parse(SIGNAL_POLL)[:noise]
  end

  def test_values_with_units_stay_strings
    assert_equal '80 MHz', parse(SIGNAL_POLL)[:width]
  end

  def test_textual_values_stay_strings
    assert_equal 'WPA2-PSK', parse(STATUS)[:key_mgmt]
    assert_equal 'station', parse(STATUS)[:mode]
  end

  def test_ip_address_stays_a_string
    assert_equal '10.0.0.128', parse(STATUS)[:ip_address]
  end

  def test_ssid_keeps_its_spaces
    assert_equal 'KGB Surveillance Van', parse(STATUS)[:ssid]
  end

  def test_escaped_ssid_bytes_are_decoded
    assert_equal 'café', parse('ssid=caf\\xc3\\xa9')[:ssid]
  end

  def test_only_the_first_equals_sign_splits_the_line
    assert_equal 'a=b=c', parse('id_str=a=b=c')[:id_str]
  end

  def test_empty_values_are_kept_as_empty_strings
    assert_equal '', parse('id_str=')[:id_str]
  end

  def test_lines_without_an_equals_sign_are_skipped
    assert_equal({ wpa_state: 'SCANNING' }, parse("garbage\nwpa_state=SCANNING\n"))
  end

  def test_blank_lines_are_ignored
    assert_equal({ wpa_state: 'SCANNING' }, parse("\nwpa_state=SCANNING\n\n"))
  end

  def test_fail_reply_is_empty
    assert_empty parse("FAIL\n")
  end

  def test_empty_reply_is_empty
    assert_empty parse('')
  end

  def test_nil_reply_is_empty
    assert_empty parse(nil)
  end
end
