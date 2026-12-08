# frozen_string_literal: true

require 'test_helper'

class TypingTutorFontScaleTest < Minitest::Test
  FontScale = TypingTutor::Domain::FontScale

  def test_the_default_is_one_hundred_percent
    assert_equal 100, FontScale.default.percent
  end

  def test_zoom_in_and_out_move_by_one_step
    assert_equal 110, FontScale.default.zoom_in.percent
    assert_equal 90, FontScale.default.zoom_out.percent
  end

  def test_zooming_never_leaves_the_range
    assert_equal FontScale::MAX, FontScale.new(FontScale::MAX).zoom_in.percent
    assert_equal FontScale::MIN, FontScale.new(FontScale::MIN).zoom_out.percent
  end

  def test_the_constructor_clamps
    assert_equal FontScale::MAX, FontScale.new(10_000).percent
    assert_equal FontScale::MIN, FontScale.new(-5).percent
  end

  def test_reset_returns_to_the_default
    assert_equal FontScale.default, FontScale.new(150).reset
  end

  def test_limits_are_reported
    assert_predicate FontScale.new(FontScale::MAX), :at_max?
    assert_predicate FontScale.new(FontScale::MIN), :at_min?
    refute_predicate FontScale.default, :at_max?
    refute_predicate FontScale.default, :at_min?
  end

  def test_px_scales_a_base_size_to_whole_pixels
    assert_equal 14, FontScale.default.px(14)
    assert_equal 31, FontScale.new(110).px(28)
    assert_equal 15, FontScale.new(110).px(14)
  end

  def test_round_trips_through_its_stored_form
    scale = FontScale.new(130)
    assert_equal scale, FontScale.from_h(scale.to_h)
  end

  def test_from_h_rejects_a_wrong_shape
    [nil, {}, { 'schema_version' => 2, 'font_percent' => 100 }, { 'schema_version' => 1, 'font_percent' => '100' },
     { 'schema_version' => 1, 'font_percent' => 1.5 }].each do |bad|
      assert_raises(FontScale::Invalid) { FontScale.from_h(bad) }
    end
  end

  def test_from_h_clamps_an_out_of_range_number
    assert_equal FontScale::MAX, FontScale.from_h('schema_version' => 1, 'font_percent' => 900).percent
  end
end
