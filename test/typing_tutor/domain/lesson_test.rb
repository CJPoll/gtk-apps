# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorLessonTest < Minitest::Test
  include TypingTutorFixtures

  def test_from_h_builds_lesson_and_exercises_with_defaults
    hash = lesson_hash('exercises' => [{ 'kind' => 'word', 'items' => %w[sit tin] }])

    lesson = TypingTutor::Domain::Lesson.from_h(hash)

    assert_equal 0.92, lesson.min_accuracy
    assert_equal 10.0, lesson.min_wpm
    assert_equal [2, 1], [lesson.exercises.first.sample, lesson.exercises.first.repeat]
  end

  def test_passed_by_needs_both_thresholds_inclusive
    lesson = TypingTutor::Domain::Lesson.from_h(lesson_hash)

    assert lesson.passed_by?(accuracy: 0.92, wpm: 10)
    refute lesson.passed_by?(accuracy: 0.91, wpm: 50)
    refute lesson.passed_by?(accuracy: 1.0, wpm: 9.9)
  end
end
