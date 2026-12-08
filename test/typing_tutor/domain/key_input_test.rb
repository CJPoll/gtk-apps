# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorKeyInputTest < Minitest::Test
  include TypingTutorFixtures

  KeyEvent = TypingTutor::Domain::KeyEvent
  KeyInput = TypingTutor::Domain::KeyInput

  def event(keycode: nil, char: nil, special: nil, ctrl: false, alt: false)
    KeyEvent.new(keycode: keycode, char: char, special: special, ctrl: ctrl, alt: alt)
  end

  def translate(evt, mode: :physical)
    KeyInput.translate(evt, mode: mode, layout: layout, keymap: keymap)
  end

  def test_physical_keycode_maps_to_the_layouts_letter
    action = translate(event(keycode: 38))

    assert_equal [:type, 'o', ['left', 1, 0]], [action.kind, action.char, action.position]
  end

  def test_physical_ignores_the_os_letter
    assert_equal 'o', translate(event(keycode: 38, char: 'a')).char
  end

  def test_physical_spare_key_types_nothing_so_it_is_a_wrong_key
    action = translate(event(keycode: 25))

    assert_equal [:type, nil, ['left', 2, 1]], [action.kind, action.char, action.position]
  end

  def test_physical_key_off_the_grid_is_ignored
    assert_equal :ignore, translate(event(keycode: 67)).kind
  end

  def test_space_comes_from_the_keyval_in_both_modes
    %i[physical keysym].each do |mode|
      action = translate(event(keycode: 65, special: :space), mode: mode)

      assert_equal [:type, ' ', nil], [action.kind, action.char, action.position]
    end
  end

  def test_escape_aborts_and_return_confirms
    assert_equal :abort, translate(event(keycode: 9, special: :escape)).kind
    assert_equal :confirm, translate(event(keycode: 36, special: :return)).kind
  end

  def test_ctrl_or_alt_is_ignored
    assert_equal :ignore, translate(event(keycode: 38, ctrl: true)).kind
    assert_equal :ignore, translate(event(keycode: 38, alt: true)).kind
  end

  def test_keysym_mode_looks_the_letter_up_in_the_layout
    action = translate(event(keycode: 28, char: 't'), mode: :keysym)

    assert_equal [:type, 't', ['right', 1, 1]], [action.kind, action.char, action.position]
  end

  def test_keysym_mode_ignores_non_letters
    assert_equal :ignore, translate(event(keycode: 10, char: '1'), mode: :keysym).kind
    assert_equal :ignore, translate(event(keycode: 22), mode: :keysym).kind
  end
end
