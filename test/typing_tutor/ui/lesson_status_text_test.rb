# frozen_string_literal: true

require 'test_helper'

# Pure text: no GTK, no display.
class TypingTutorLessonStatusTextTest < Minitest::Test
  Status = TypingTutor::Domain::Progress::LessonStatus
  Text = TypingTutor::UI::LessonStatusText

  def status(state, runs: 0, wpm: nil, acc: nil)
    Status.new(id: 'x', order: 1, title: 'X', state: state, runs: runs, best_wpm: wpm, best_accuracy: acc)
  end

  def test_untaken_says_not_yet_taken
    assert_equal '· not yet taken', Text.render(status(:untaken))
  end

  def test_passed_has_a_check_mark_and_the_best_scores
    assert_equal '✓ passed · best 32 wpm · 97% · 2 runs', Text.render(status(:passed, runs: 2, wpm: 32.1, acc: 0.97))
  end

  def test_attempted_is_worded_apart_from_passed
    assert_equal '○ attempted · best 10 wpm · 90% · 1 run', Text.render(status(:attempted, runs: 1, wpm: 10.0, acc: 0.9))
  end

  def test_each_state_has_a_distinct_label
    assert_equal 3, TypingTutor::UI::LessonStatusText::LABELS.values.uniq.size
  end
end
