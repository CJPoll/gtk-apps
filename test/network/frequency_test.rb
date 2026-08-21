# frozen_string_literal: true

require 'test_helper'

# Channel frequency → the band label shown next to an SSID.
class FrequencyTest < Minitest::Test
  def test_two_point_four_gigahertz_channels
    assert_equal '2.4 GHz', Network::Frequency.band(2412)
    assert_equal '2.4 GHz', Network::Frequency.band(2484)
  end

  def test_five_gigahertz_channels
    assert_equal '5 GHz', Network::Frequency.band(5180)
    assert_equal '5 GHz', Network::Frequency.band(5825)
  end

  def test_six_gigahertz_channels
    assert_equal '6 GHz', Network::Frequency.band(5955)
    assert_equal '6 GHz', Network::Frequency.band(7115)
  end

  def test_frequency_outside_the_known_bands_is_reported_numerically
    assert_equal '900.0 GHz', Network::Frequency.band(900_000)
  end

  def test_missing_frequency_has_no_band
    assert_nil Network::Frequency.band(nil)
    assert_nil Network::Frequency.band(0)
  end
end
