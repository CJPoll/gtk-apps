# frozen_string_literal: true

require 'test_helper'

# SCAN_RESULTS output → AccessPoint structs. The fixture is a capture from
# this machine's supplicant, extended with the awkward cases real airwaves
# produce: hidden SSIDs, duplicate SSIDs across bands, escaped bytes.
class ScanResultsTest < Minitest::Test
  HEADER = "bssid / frequency / signal level / flags / ssid"

  LIVE = <<~RESULTS
    #{HEADER}
    88:da:36:71:ee:de\t5745\t-66\t[WPA2-PSK+SAE-CCMP][SAE-H2E][ESS]\tKGB Surveillance Van
    06:da:36:71:ee:df\t5975\t-78\t[WPA2-SAE-CCMP][SAE-H2E][ESS]\tGoat
    06:da:36:71:ee:d0\t5975\t-77\t[WPA2-SAE-CCMP][SAE-H2E][ESS]\t
  RESULTS

  def parse(text = LIVE, **options)
    Network::ScanResults.parse(text, **options)
  end

  def find(ssid, text = LIVE, **options)
    parse(text, **options).find { |access_point| access_point.ssid == ssid }
  end

  def test_header_line_is_not_a_result
    refute_includes parse.map(&:ssid), 'ssid'
    assert_equal 2, parse.length
  end

  def test_columns_map_onto_the_struct
    access_point = find('KGB Surveillance Van')

    assert_equal '88:da:36:71:ee:de', access_point.bssid
    assert_equal 5745, access_point.frequency_mhz
    assert_equal(-66, access_point.signal_dbm)
    assert_equal '[WPA2-PSK+SAE-CCMP][SAE-H2E][ESS]', access_point.flags
  end

  def test_frequency_and_signal_are_integers
    access_point = find('KGB Surveillance Van')

    assert_kind_of Integer, access_point.frequency_mhz
    assert_kind_of Integer, access_point.signal_dbm
  end

  def test_security_is_classified_from_the_flags
    assert_equal :psk, find('KGB Surveillance Van').security
    assert_equal :psk, find('Goat').security
  end

  def test_open_networks_classify_as_open
    text = "#{HEADER}\naa:bb:cc:dd:ee:ff\t2412\t-50\t[ESS]\tFreeWifi\n"

    assert_equal :open, find('FreeWifi', text).security
  end

  def test_hidden_networks_are_dropped
    # The third live row has an empty SSID column: a beacon that hides it.
    assert_equal 2, parse.length
    refute_includes parse.map(&:ssid), ''
  end

  def test_nul_filled_hidden_networks_are_dropped
    # Cloaked beacons often broadcast an SSID of NUL bytes, which wpa_supplicant
    # prints as \\x00 escapes. A NUL cannot be shown (GTK labels raise on it),
    # so such a row is a hidden network, not a name.
    text = <<~RESULTS
      #{HEADER}
      88:da:36:71:ee:de\t5745\t-66\t[WPA2-PSK-CCMP][ESS]\t\\x00\\x00\\x00
      06:da:36:71:ee:df\t5975\t-78\t[WPA2-PSK-CCMP][ESS]\tGoat
    RESULTS

    assert_equal ['Goat'], parse(text).map(&:ssid)
  end

  def test_duplicate_ssids_collapse_to_the_strongest_signal
    text = <<~RESULTS
      #{HEADER}
      aa:bb:cc:dd:ee:01\t2412\t-70\t[WPA2-PSK-CCMP][ESS]\tHalda
      aa:bb:cc:dd:ee:02\t5180\t-45\t[WPA2-PSK-CCMP][ESS]\tHalda
      aa:bb:cc:dd:ee:03\t5745\t-60\t[WPA2-PSK-CCMP][ESS]\tHalda
    RESULTS

    results = parse(text)

    assert_equal 1, results.length
    assert_equal(-45, results.first.signal_dbm)
    assert_equal 'aa:bb:cc:dd:ee:02', results.first.bssid
  end

  def test_results_are_sorted_strongest_first
    text = <<~RESULTS
      #{HEADER}
      aa:bb:cc:dd:ee:01\t2412\t-70\t[WPA2-PSK-CCMP][ESS]\tWeak
      aa:bb:cc:dd:ee:02\t5180\t-45\t[WPA2-PSK-CCMP][ESS]\tStrong
      aa:bb:cc:dd:ee:03\t5745\t-60\t[WPA2-PSK-CCMP][ESS]\tMiddle
    RESULTS

    assert_equal %w[Strong Middle Weak], parse(text).map(&:ssid)
  end

  def test_known_ssids_are_marked
    results = parse(known_ssids: ['KGB Surveillance Van'])

    assert_predicate find('KGB Surveillance Van', LIVE, known_ssids: ['KGB Surveillance Van']), :known?
    refute_predicate results.find { |access_point| access_point.ssid == 'Goat' }, :known?
  end

  def test_ssids_are_unknown_by_default
    refute_predicate find('KGB Surveillance Van'), :known?
  end

  def test_known_matching_is_exact_not_substring
    refute_predicate find('Goat', LIVE, known_ssids: ['Goats']), :known?
  end

  def test_known_ssids_accept_any_enumerable
    marked = find('Goat', LIVE, known_ssids: Set['Goat'])

    assert_predicate marked, :known?
  end

  def test_ssids_keep_their_spaces
    assert_equal 'KGB Surveillance Van', find('KGB Surveillance Van').ssid
  end

  def test_escaped_ssid_bytes_are_decoded
    text = "#{HEADER}\naa:bb:cc:dd:ee:ff\t2412\t-50\t[ESS]\tcaf\\xc3\\xa9\n"

    assert_equal 'café', parse(text).first.ssid
  end

  def test_short_rows_are_skipped_not_raised
    text = "#{HEADER}\naa:bb:cc:dd:ee:ff\t2412\t-50\n"

    assert_empty parse(text)
  end

  def test_rows_with_unparsable_numbers_are_skipped
    text = "#{HEADER}\naa:bb:cc:dd:ee:ff\tnope\t-50\t[ESS]\tBad\n"

    assert_empty parse(text)
  end

  def test_blank_lines_are_ignored
    text = "#{HEADER}\n\naa:bb:cc:dd:ee:ff\t2412\t-50\t[ESS]\tFine\n\n"

    assert_equal %w[Fine], parse(text).map(&:ssid)
  end

  def test_header_only_output_is_empty
    assert_empty parse("#{HEADER}\n")
  end

  def test_fail_reply_is_empty
    assert_empty parse("FAIL\n")
  end

  def test_empty_output_is_empty
    assert_empty parse('')
  end

  def test_nil_output_is_empty
    assert_empty parse(nil)
  end
end
