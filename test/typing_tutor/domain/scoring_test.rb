# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorScoringTest < Minitest::Test
  include TypingTutorFixtures

  Scoring = TypingTutor::Domain::Scoring
  Session = TypingTutor::Domain::Session

  # "sit tin" from 0.0 to 8.4 with one wrong key on the way.
  def finished_session
    s = Session.new(%w[sit tin])
    s.type('s', at: 0.0)
    s.type('x', at: 0.5)
    'it tin'.each_char.with_index { |c, i| s.type(c, at: i == 5 ? 8.4 : 1.0 + i) }
    s
  end

  def lesson(min_accuracy:, min_wpm:)
    TypingTutor::Domain::Lesson.from_h(lesson_hash('pass' => { 'min_accuracy' => min_accuracy, 'min_wpm' => min_wpm }))
  end

  def test_wpm_from_chars_and_seconds
    assert_in_delta 10.0, Scoring.wpm(correct_chars: 50, seconds: 60)
  end

  def test_zero_elapsed_time_is_zero_wpm
    assert_in_delta 0.0, Scoring.wpm(correct_chars: 3, seconds: 0)
  end

  def test_accuracy
    assert_in_delta 0.95, Scoring.accuracy(keystrokes: 20, errors: 1)
  end

  def test_accuracy_before_typing_is_one
    assert_in_delta 1.0, Scoring.accuracy(keystrokes: 0, errors: 0)
  end

  def test_result_for_a_finished_session
    result = Scoring.result(finished_session, lesson(min_accuracy: 0.8, min_wpm: 5))

    assert_in_delta 10.0, result.wpm, 1e-9
    assert_in_delta 7.0 / 8, result.accuracy
    assert_equal 1, result.errors
    assert result.passed
  end

  def test_result_says_passed_using_the_lesson_bar
    result = Scoring.result(finished_session, lesson(min_accuracy: 0.9, min_wpm: 10))

    refute result.passed
  end

  def test_most_missed_is_top_three_ties_broken_by_char
    assert_equal [['i', 2], ['t', 2], ['n', 1]], Scoring.most_missed({ 's' => 1, 't' => 2, 'n' => 1, 'i' => 2 })
  end

  def test_live_stats_mid_run
    s = Session.new(%w[sit tin])
    'sit '.each_char { |c| s.type(c, at: 0.0) }

    live = Scoring.live(s, now: 6.0)

    assert_in_delta 8.0, live.wpm
    assert_equal [4, 7], [live.typed, live.total]
  end

  def test_live_before_the_first_key
    live = Scoring.live(Session.new(%w[sit]), now: 50.0)

    assert_in_delta 0.0, live.wpm
    assert_in_delta 1.0, live.accuracy
  end
end
