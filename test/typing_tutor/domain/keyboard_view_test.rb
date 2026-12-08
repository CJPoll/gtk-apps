# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorKeyboardViewTest < Minitest::Test
  include TypingTutorFixtures

  KeyboardView = TypingTutor::Domain::KeyboardView

  def cap(view, half, row, col)
    view.fetch(half).flatten.find { |c| c.row == row && c.column == col }
  end

  def cap_for(view, letter)
    view.values.flatten.find { |c| c.letter == letter }
  end

  def bottom_index_lesson
    TypingTutor::Domain::Lesson.from_h(
      lesson_hash('id' => '03-bottom-index', 'unlocks' => %w[h d], 'available' => HOME + %w[h d],
                  'focus' => { 'keys' => %w[h d], 'fingers' => %w[left-index right-index] })
    )
  end

  def test_caps_in_display_order
    view = KeyboardView.build(layout: layout, lesson: nil, pressed: [])

    assert_equal %w[left right], view.keys
    left = view['left']
    assert_equal [2, 1, 0], left.map { |row| row.first.row }
    assert_equal [0, 1, 2, 3, 4], left.first.map(&:column)
    assert_equal ['x', nil, nil, 'j', nil], left[0].map(&:letter)
    assert_equal %w[o a e i u], left[1].map(&:letter)
    assert_equal %w[q d c p l], view['right'][2].map(&:letter)
  end

  def test_spare_caps_are_flagged
    view = KeyboardView.build(layout: layout, lesson: nil, pressed: [])

    spare = cap(view, 'left', 2, 1)
    assert spare.spare
    assert_nil spare.letter
    refute cap(view, 'left', 2, 0).spare
  end

  def test_pressed_positions_are_lit
    view = KeyboardView.build(layout: layout, lesson: nil, pressed: [['left', 1, 0]])

    assert cap(view, 'left', 1, 0).pressed
    assert_equal 1, view.values.flatten.count(&:pressed)
  end

  def test_locked_and_focus_letters_follow_the_lesson
    view = KeyboardView.build(layout: layout, lesson: bottom_index_lesson, pressed: [])

    assert cap_for(view, 'j').locked
    assert cap_for(view, 'h').focus
    refute cap_for(view, 'h').locked
    o = cap_for(view, 'o')
    refute o.locked
    refute o.focus
  end

  def test_no_lesson_locks_nothing
    view = KeyboardView.build(layout: layout, lesson: nil, pressed: [])

    assert(view.values.flatten.none? { |c| c.locked || c.focus })
  end
end
