# frozen_string_literal: true

require 'test_helper'

# Pure keysym mapping: no GTK, no display.
class TypingTutorZoomShortcutsTest < Minitest::Test
  Z = TypingTutor::UI::ZoomShortcuts
  EQUAL = 0x3d
  PLUS = 0x2b
  MINUS = 0x2d
  ZERO = 0x30
  KP_ADD = 0xffab
  KP_SUBTRACT = 0xffad

  def act(keyval, ctrl: true, alt: false) = Z.action(keyval, ctrl: ctrl, alt: alt)

  def test_ctrl_equal_plus_and_keypad_plus_zoom_in
    [EQUAL, PLUS, KP_ADD].each { |k| assert_equal :zoom_in, act(k) }
  end

  def test_ctrl_minus_and_keypad_minus_zoom_out
    [MINUS, KP_SUBTRACT].each { |k| assert_equal :zoom_out, act(k) }
  end

  def test_ctrl_zero_resets
    assert_equal :zoom_reset, act(ZERO)
  end

  def test_without_ctrl_nothing_is_a_shortcut
    [EQUAL, MINUS, ZERO].each { |k| assert_nil act(k, ctrl: false) }
  end

  def test_with_alt_nothing_is_a_shortcut
    [EQUAL, MINUS, ZERO].each { |k| assert_nil act(k, alt: true) }
  end

  def test_a_letter_with_ctrl_is_not_a_shortcut
    assert_nil act('a'.ord)
  end
end
