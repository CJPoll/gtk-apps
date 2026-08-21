# frozen_string_literal: true

require 'test_helper'

# wpa_supplicant printf-encodes every SSID it prints (scan results, network
# list, event lines), so each one has to be decoded back to the bytes the
# access point actually broadcasts.
class SsidTest < Minitest::Test
  def decode(text)
    Network::Ssid.decode(text)
  end

  def test_plain_ssid_is_unchanged
    assert_equal 'KGB Surveillance Van', decode('KGB Surveillance Van')
  end

  def test_escaped_backslash_becomes_one_backslash
    assert_equal 'us\\them', decode('us\\\\them')
  end

  def test_escaped_quote_becomes_a_quote
    assert_equal 'say "hi"', decode('say \\"hi\\"')
  end

  def test_escaped_tab_becomes_a_tab
    assert_equal "two\tcolumns", decode('two\\tcolumns')
  end

  def test_escaped_newline_and_carriage_return_are_decoded
    assert_equal "a\nb\rc", decode('a\\nb\\rc')
  end

  def test_escaped_escape_character_is_decoded
    assert_equal "esc\e", decode('esc\\e')
  end

  def test_hex_escape_becomes_the_byte_it_names
    assert_equal 'a b', decode('a\\x20b')
  end

  def test_uppercase_hex_escapes_are_accepted
    assert_equal 'a b', decode('a\\x20b')
    assert_equal "\x7f", decode('\\x7F')
  end

  def test_consecutive_hex_escapes_rebuild_multibyte_utf8
    # "café" — the é is printf-encoded as its two UTF-8 bytes.
    decoded = decode('caf\\xc3\\xa9')

    assert_equal 'café', decoded
    assert_equal Encoding::UTF_8, decoded.encoding
  end

  def test_undecodable_bytes_are_scrubbed_rather_than_raising
    decoded = decode('bad\\xff')

    assert_predicate decoded, :valid_encoding?
    assert_includes decoded, 'bad'
  end

  def test_truncated_hex_escape_is_left_alone
    assert_equal '\\x4', decode('\\x4')
  end

  def test_unknown_escape_keeps_its_backslash
    assert_equal '\\q', decode('\\q')
  end

  def test_trailing_backslash_is_left_alone
    assert_equal 'end\\', decode('end\\')
  end

  def test_nil_decodes_to_an_empty_string
    assert_equal '', decode(nil)
  end

  def test_empty_string_decodes_to_an_empty_string
    assert_equal '', decode('')
  end
end
