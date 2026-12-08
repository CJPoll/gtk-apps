# frozen_string_literal: true

require 'test_helper'

# The shared structs and the presentation-free helpers they expose.
class AccessPointTest < Minitest::Test
  def access_point(**overrides)
    Network::AccessPoint.new(
      **{ bssid: 'aa:bb:cc:dd:ee:ff', ssid: 'homenet', frequency_mhz: 5180,
          signal_dbm: -45, flags: '[WPA2-PSK-CCMP][ESS]', security: :psk,
          known: false }.merge(overrides)
    )
  end

  def test_signal_strength_is_derived_from_dbm
    assert_equal 75, access_point(signal_dbm: -45).percent
    assert_equal :excellent, access_point(signal_dbm: -45).quality
    assert_equal Network::Signal.icon(:excellent), access_point(signal_dbm: -45).icon
  end

  def test_band_is_derived_from_frequency
    assert_equal '5 GHz', access_point.band
  end

  def test_known_flag_is_predicable
    refute_predicate access_point, :known?
    assert_predicate access_point(known: true), :known?
  end

  def test_credential_requirement_follows_security
    assert_predicate access_point(security: :psk), :requires_credentials?
    refute_predicate access_point(security: :open), :requires_credentials?
  end
end

class KnownNetworkTest < Minitest::Test
  def known_network(flags)
    Network::KnownNetwork.new(id: 3, ssid: 'homenet', flags: flags, priority: 2)
  end

  def test_current_network_is_predicable
    assert_predicate known_network(['CURRENT']), :current?
    refute_predicate known_network([]), :current?
  end

  def test_disabled_network_is_predicable
    assert_predicate known_network(['DISABLED']), :disabled?
    refute_predicate known_network([]), :disabled?
  end

  def test_temp_disabled_is_distinct_from_disabled
    temp = known_network(['TEMP-DISABLED'])

    assert_predicate temp, :temp_disabled?
    refute_predicate temp, :disabled?
  end
end

class WifiStatusTest < Minitest::Test
  def status(**overrides)
    Network::WifiStatus.new(
      **{ wpa_state: 'COMPLETED', ssid: 'homenet', bssid: 'aa:bb:cc:dd:ee:ff',
          freq_mhz: 2412, key_mgmt: 'WPA2-PSK', signal_dbm: -60 }.merge(overrides)
    )
  end

  def test_completed_state_is_connected
    assert_predicate status, :connected?
  end

  def test_other_states_are_not_connected
    refute_predicate status(wpa_state: 'SCANNING'), :connected?
    refute_predicate status(wpa_state: 'DISCONNECTED'), :connected?
  end

  def test_signal_and_band_are_derived
    assert_equal 50, status.percent
    assert_equal :good, status.quality
    assert_equal '2.4 GHz', status.band
  end

  def test_status_without_a_signal_reading_reports_no_percent
    assert_nil status(signal_dbm: nil).percent
    assert_equal :none, status(signal_dbm: nil).quality
  end
end

class EventTest < Minitest::Test
  def test_payload_defaults_to_empty
    assert_empty Network::Event.new(type: :scan_results).payload
  end

  def test_payload_is_readable
    event = Network::Event.new(type: :auth_failure, payload: { ssid: 'homenet', id: 1 })

    assert_equal 'homenet', event.payload[:ssid]
  end
end
