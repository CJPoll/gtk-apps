# frozen_string_literal: true

require 'test_helper'

# Scan-result flag strings classified into the security kinds airlock knows
# how to connect to.
class SecurityTest < Minitest::Test
  def classify(flags)
    Network::Security.classify(flags)
  end

  def test_wpa2_psk_is_psk
    assert_equal :psk, classify('[WPA2-PSK-CCMP][ESS]')
  end

  def test_mixed_wpa1_wpa2_psk_is_psk
    assert_equal :psk, classify('[WPA-PSK-TKIP][WPA2-PSK-CCMP+TKIP][ESS]')
  end

  def test_psk_sae_transition_mode_is_psk
    # WPA3 transition APs advertise both; the PSK path is the one we support.
    assert_equal :psk, classify('[WPA2-PSK+SAE-CCMP][ESS]')
  end

  def test_sae_only_is_psk
    # SAE is still passphrase-based, so the UI prompts the same way.
    assert_equal :psk, classify('[RSN-SAE-CCMP][ESS]')
  end

  def test_wpa2_eap_is_eap
    assert_equal :eap, classify('[WPA2-EAP-CCMP][ESS]')
  end

  def test_eap_wins_over_psk_when_both_are_advertised
    assert_equal :eap, classify('[WPA2-PSK-CCMP][WPA2-EAP-CCMP][ESS]')
  end

  def test_owe_is_owe
    assert_equal :owe, classify('[RSN-OWE-CCMP][ESS]')
  end

  def test_ess_only_is_open
    assert_equal :open, classify('[ESS]')
  end

  def test_wps_without_encryption_is_open
    assert_equal :open, classify('[WPS][ESS]')
  end

  def test_empty_flags_are_open
    assert_equal :open, classify('')
  end

  def test_nil_flags_are_open
    assert_equal :open, classify(nil)
  end

  def test_trailing_markers_do_not_change_classification
    assert_equal :psk, classify('[WPA2-PSK-CCMP][ESS][P2P][WPS]')
  end

  def test_open_and_owe_need_no_credentials
    # OWE encrypts opportunistically; the user still supplies nothing.
    refute Network::Security.requires_credentials?(:open)
    refute Network::Security.requires_credentials?(:owe)
  end

  def test_psk_and_eap_need_credentials
    assert Network::Security.requires_credentials?(:psk)
    assert Network::Security.requires_credentials?(:eap)
  end

  def test_labels_name_the_credential_kind
    assert_equal 'WPA', Network::Security.label(:psk)
    assert_equal '802.1X', Network::Security.label(:eap)
    assert_equal 'Open', Network::Security.label(:open)
    assert_equal 'OWE', Network::Security.label(:owe)
  end

  def test_an_unclassified_security_has_no_label
    # The badge is simply omitted rather than reading "unknown".
    assert_nil Network::Security.label(:wep)
    assert_nil Network::Security.label(nil)
  end
end
