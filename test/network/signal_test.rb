# frozen_string_literal: true

require 'test_helper'

# dBm → percent → quality bucket → icon.
class SignalTest < Minitest::Test
  def test_floor_dbm_is_zero_percent
    assert_equal 0, Network::Signal.percent(-90)
  end

  def test_ceiling_dbm_is_full_percent
    assert_equal 100, Network::Signal.percent(-30)
  end

  def test_midpoint_dbm_is_half_percent
    assert_equal 50, Network::Signal.percent(-60)
  end

  def test_percent_is_rounded_to_an_integer
    assert_equal 42, Network::Signal.percent(-65)
  end

  def test_below_floor_clamps_to_zero
    assert_equal 0, Network::Signal.percent(-120)
  end

  def test_above_ceiling_clamps_to_full
    assert_equal 100, Network::Signal.percent(-5)
  end

  def test_missing_dbm_has_no_percent
    assert_nil Network::Signal.percent(nil)
  end

  def test_quality_buckets_cover_the_whole_range
    assert_equal :excellent, Network::Signal.quality(100)
    assert_equal :excellent, Network::Signal.quality(75)
    assert_equal :good, Network::Signal.quality(74)
    assert_equal :good, Network::Signal.quality(50)
    assert_equal :fair, Network::Signal.quality(49)
    assert_equal :fair, Network::Signal.quality(25)
    assert_equal :weak, Network::Signal.quality(24)
    assert_equal :weak, Network::Signal.quality(1)
    assert_equal :none, Network::Signal.quality(0)
  end

  def test_missing_percent_has_no_quality
    assert_equal :none, Network::Signal.quality(nil)
  end

  def test_each_bucket_has_its_own_icon
    icons = %i[excellent good fair weak none].map { |bucket| Network::Signal.icon(bucket) }

    assert_equal icons.uniq, icons
    assert(icons.none? { |icon| icon.nil? || icon.empty? })
  end

  def test_unknown_bucket_falls_back_to_the_no_signal_icon
    assert_equal Network::Signal.icon(:none), Network::Signal.icon(:bogus)
  end
end
