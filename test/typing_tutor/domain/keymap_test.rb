# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorKeymapTest < Minitest::Test
  include TypingTutorFixtures

  Keymap = TypingTutor::Domain::Keymap

  def with_cell(half, row, col, value)
    hash = Marshal.load(Marshal.dump(keymap_hash))
    hash['halves'][half][row][col] = value
    hash
  end

  def test_maps_a_keycode_to_its_grid_position
    assert_equal ['left', 1, 0], keymap.position_for(38)
  end

  def test_right_half_top_row
    assert_equal ['right', 2, 4], keymap.position_for(33)
  end

  def test_unknown_keycode_has_no_position
    assert_nil keymap.position_for(9)
  end

  def test_a_spare_cell_has_no_keycode
    map = Keymap.build(with_cell('left', 'top', 0, nil))

    assert_nil map.position_for(24)
    assert_equal ['left', 2, 1], map.position_for(25)
  end

  def test_a_keycode_used_twice_is_an_error
    errors = Keymap.errors(with_cell('right', 'home', 0, 38))

    assert_includes errors, 'keycode 38 appears more than once'
  end

  def test_wrong_shape_is_reported
    hash = with_cell('left', 'top', 0, nil)
    hash['halves']['left']['top'] = [24, 25, 26, 27]
    assert_includes Keymap.errors(hash), 'halves.left.top must have 5 entries'

    hash = keymap_hash
    hash['halves'].delete('right')
    assert_includes Keymap.errors(hash), 'halves must have exactly the keys left and right'
  end

  def test_non_integer_or_out_of_range_keycodes
    errors = Keymap.errors(with_cell('left', 'top', 0, 'a')) + Keymap.errors(with_cell('left', 'top', 1, 300))

    assert_includes errors, 'halves.left.top[0] "a" must be a keycode 9-255 or ~'
    assert_includes errors, 'halves.left.top[1] 300 must be a keycode 9-255 or ~'
  end

  def test_build_raises_listing_every_error
    hash = with_cell('left', 'top', 0, 'a').merge('id' => '')

    error = assert_raises(Keymap::Invalid) { Keymap.build(hash) }
    assert_match(/id must be a non-empty string/, error.message)
    assert_match(/must be a keycode 9-255 or ~/, error.message)
  end
end
