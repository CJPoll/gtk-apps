# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorLayoutTest < Minitest::Test
  Layout = TypingTutor::Domain::Layout
  include TypingTutorFixtures

  def test_builds_keys_with_row_column_finger_and_stretch
    key = layout.key_for('u')

    assert_equal ['left', 1, 4, 'index', true], [key.half, key.row, key.column, key.finger, key.stretch]
    assert_equal 'right-pinky', layout.finger_for('r')
  end

  def test_rows_are_numbered_bottom_zero_home_one_top_two
    assert_equal 0, layout.key_for('g').row
    assert_equal 1, layout.key_for('o').row
    assert_equal 2, layout.key_for('x').row
  end

  def test_spare_keys_exist_at_their_position_with_no_letter
    spare = layout.key_at('left', 2, 1)

    assert_nil spare.letter
    assert_equal 30, layout.keys.size
    assert_equal 26, layout.letters.size
  end

  def test_letters_where_selects_by_row_finger_and_stretch
    assert_equal %w[o a e i u v t s n r], layout.letters_where(rows: ['home'])
    assert_equal %w[h d], layout.letters_where(rows: ['bottom'], fingers: ['index'], stretch: false)
    assert_equal %w[u z v q], layout.letters_where(stretch: true)
  end

  def test_valid_layout_has_no_errors
    assert_empty Layout.errors(layout_hash)
  end

  def test_rejects_a_duplicated_letter_and_reports_the_missing_one
    hash = layout_hash
    hash['halves']['left']['rows']['top'][0] = 'o'

    errors = Layout.errors(hash)

    assert_includes errors, 'letter o appears more than once'
    assert_includes errors, 'letters missing from the layout: x'
  end

  def test_rejects_a_row_of_the_wrong_width
    hash = layout_hash
    hash['halves']['right']['rows']['home'] = %w[v t s n]

    assert_includes Layout.errors(hash), 'halves.right.rows.home must have 5 entries'
  end

  def test_rejects_an_unknown_finger_and_a_non_letter_cell
    hash = layout_hash
    hash['halves']['left']['fingers'][0] = 'thumb'
    hash['halves']['left']['rows']['top'][1] = ';'

    errors = Layout.errors(hash)

    assert(errors.any? { |e| e.start_with?('halves.left.fingers') })
    assert(errors.any? { |e| e.include?('halves.left.rows.top[1] ";"') })
  end

  def test_rejects_missing_halves_and_wrong_schema_version
    errors = Layout.errors(layout_hash.merge('schema_version' => 2, 'halves' => { 'left' => {} }))

    assert_includes errors, 'schema_version must be 1'
    assert_includes errors, 'halves must have exactly the keys left and right'
  end

  def test_build_raises_with_every_error
    hash = layout_hash.merge('id' => '')

    error = assert_raises(Layout::Invalid) { Layout.build(hash) }
    assert_match(/id must be a non-empty string/, error.message)
  end
end
