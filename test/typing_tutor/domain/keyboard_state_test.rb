# frozen_string_literal: true

require 'test_helper'

class TypingTutorKeyboardStateTest < Minitest::Test
  def setup
    @state = TypingTutor::Domain::KeyboardState.new
  end

  def test_first_press_is_new_and_lit
    assert_equal :new, @state.press(38, ['left', 1, 0])
    assert_equal [['left', 1, 0]], @state.pressed_positions
  end

  def test_second_press_without_release_is_a_repeat
    @state.press(38, ['left', 1, 0])

    assert_equal :repeat, @state.press(38, ['left', 1, 0])
    assert_equal [['left', 1, 0]], @state.pressed_positions
  end

  def test_release_removes_the_key
    @state.press(38, ['left', 1, 0])
    @state.release(38)

    assert_empty @state.pressed_positions
    assert_equal :new, @state.press(38, ['left', 1, 0])
  end

  def test_releasing_an_unknown_key_is_harmless
    @state.press(38, ['left', 1, 0])
    @state.release(99)

    assert_equal [['left', 1, 0]], @state.pressed_positions
  end

  def test_several_keys_held_at_once
    @state.press(38, ['left', 1, 0])
    @state.press(44, ['right', 1, 1])

    assert_equal [['left', 1, 0], ['right', 1, 1]], @state.pressed_positions
  end

  def test_clear_empties_on_focus_loss
    @state.press(38, ['left', 1, 0])
    @state.press(44, ['right', 1, 1])
    @state.clear

    assert_empty @state.pressed_positions
  end

  def test_a_key_with_no_position_is_tracked_for_repeat_but_not_lit
    assert_equal :new, @state.press(65, nil)
    assert_equal :repeat, @state.press(65, nil)
    assert_empty @state.pressed_positions
  end
end
