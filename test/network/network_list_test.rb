# frozen_string_literal: true

require 'test_helper'

# LIST_NETWORKS output → KnownNetwork structs. Priority is deliberately not
# in this listing; the manager enriches each entry with GET_NETWORK.
class NetworkListTest < Minitest::Test
  HEADER = 'network id / ssid / bssid / flags'

  LIVE = <<~NETWORKS
    #{HEADER}
    0\tHalda\tany\t
    1\tStartup BLDG1\tany\t
    5\tKGB Surveillance Van\tany\t[CURRENT]
  NETWORKS

  def parse(text = LIVE)
    Network::NetworkList.parse(text)
  end

  def find(ssid, text = LIVE)
    parse(text).find { |known| known.ssid == ssid }
  end

  def test_header_line_is_not_a_network
    assert_equal 3, parse.length
    refute_includes parse.map(&:ssid), 'ssid'
  end

  def test_columns_map_onto_the_struct
    known = find('KGB Surveillance Van')

    assert_equal 5, known.id
    assert_equal 'KGB Surveillance Van', known.ssid
  end

  def test_ids_are_integers
    assert_kind_of Integer, find('Halda').id
  end

  def test_flags_are_split_into_bare_markers
    assert_equal %w[CURRENT], find('KGB Surveillance Van').flags
    assert_predicate find('KGB Surveillance Van'), :current?
  end

  def test_absent_flags_are_an_empty_list
    assert_empty find('Halda').flags
    refute_predicate find('Halda'), :current?
  end

  def test_multiple_flags_are_all_captured
    text = "#{HEADER}\n2\tGuest\tany\t[CURRENT][DISABLED]\n"
    known = find('Guest', text)

    assert_equal %w[CURRENT DISABLED], known.flags
    assert_predicate known, :disabled?
  end

  def test_temp_disabled_is_recognized
    text = "#{HEADER}\n2\tGuest\tany\t[TEMP-DISABLED]\n"

    assert_predicate find('Guest', text), :temp_disabled?
  end

  def test_priority_is_left_for_the_manager_to_enrich
    assert_nil find('Halda').priority
  end

  def test_ssids_keep_their_spaces
    assert_equal 'Startup BLDG1', find('Startup BLDG1').ssid
  end

  def test_escaped_ssid_bytes_are_decoded
    text = "#{HEADER}\n0\tcaf\\xc3\\xa9\tany\t\n"

    assert_equal 'café', parse(text).first.ssid
  end

  def test_listing_order_is_preserved
    assert_equal [0, 1, 5], parse.map(&:id)
  end

  def test_rows_without_a_numeric_id_are_skipped
    text = "#{HEADER}\nnope\tGuest\tany\t\n"

    assert_empty parse(text)
  end

  def test_short_rows_are_skipped_not_raised
    text = "#{HEADER}\n0\tGuest\n"

    assert_empty parse(text)
  end

  def test_blank_lines_are_ignored
    text = "#{HEADER}\n\n0\tGuest\tany\t\n\n"

    assert_equal %w[Guest], parse(text).map(&:ssid)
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
