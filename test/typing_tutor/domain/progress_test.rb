# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorProgressTest < Minitest::Test
  include TypingTutorFixtures

  Progress = TypingTutor::Domain::Progress
  Result = TypingTutor::Domain::Scoring::Result
  LAYOUT = '02-alternation'

  def lessons
    %w[01-home-row 02-home-row-rolls 03-bottom-index].each_with_index.map do |id, i|
      TypingTutor::Domain::Lesson.from_h(lesson_hash('id' => id, 'order' => i + 1, 'title' => "Lesson #{i + 1}"))
    end
  end

  def result(wpm: 20.0, accuracy: 0.99, passed: true)
    Result.new(wpm: wpm, accuracy: accuracy, errors: 0, most_missed: [], passed: passed)
  end

  def states(progress, layout_id = LAYOUT) = progress.statuses(layout_id, lessons).map(&:state)

  def test_fresh_progress_has_every_lesson_untaken
    assert_equal %i[untaken untaken untaken], states(Progress.empty)
  end

  def test_passing_marks_only_that_lesson_and_gates_nothing
    progress = Progress.empty.record(LAYOUT, '03-bottom-index', result)

    assert_equal %i[untaken untaken passed], states(progress)
  end

  def test_a_failed_run_is_attempted_not_passed
    progress = Progress.empty.record(LAYOUT, '01-home-row', result(passed: false))

    assert_equal %i[attempted untaken untaken], states(progress)
    assert_equal 1, progress.statuses(LAYOUT, lessons).first.runs
  end

  def test_a_later_pass_replaces_attempted
    progress = Progress.empty.record(LAYOUT, '01-home-row', result(passed: false))
                       .record(LAYOUT, '01-home-row', result)

    assert_equal %i[passed untaken untaken], states(progress)
  end

  def test_best_scores_are_kept_separately
    progress = Progress.empty
                       .record(LAYOUT, '01-home-row', result(wpm: 20.0, accuracy: 0.99))
                       .record(LAYOUT, '01-home-row', result(wpm: 25.0, accuracy: 0.95))

    status = progress.statuses(LAYOUT, lessons).first
    assert_in_delta 25.0, status.best_wpm
    assert_in_delta 0.99, status.best_accuracy
    assert_equal 2, status.runs
  end

  def test_passed_is_never_unset
    progress = Progress.empty.record(LAYOUT, '01-home-row', result)
                       .record(LAYOUT, '01-home-row', result(passed: false))

    assert_equal :passed, states(progress).first
  end

  def test_records_are_per_layout
    progress = Progress.empty.record(LAYOUT, '01-home-row', result)

    assert_equal %i[untaken untaken untaken], states(progress, '01-balanced')
  end

  def test_unknown_lesson_ids_are_kept_but_ignored
    hash = { 'schema_version' => 1, 'layouts' => { LAYOUT => { 'lessons' => {
      '01-old-slug' => { 'passed' => true, 'runs' => 3, 'best_wpm' => 30.0, 'best_accuracy' => 1.0 }
    } } } }

    progress = Progress.from_h(hash)

    assert_equal %i[untaken untaken untaken], states(progress)
    assert_equal hash, progress.to_h
  end

  def test_round_trip
    progress = Progress.empty.record(LAYOUT, '01-home-row', result)

    assert_equal progress.to_h, Progress.from_h(progress.to_h).to_h
  end

  def test_wrong_schema_version_is_invalid
    assert_raises(Progress::Invalid) { Progress.from_h({ 'schema_version' => 9, 'layouts' => {} }) }
    assert_raises(Progress::Invalid) { Progress.from_h([]) }
  end

  def test_record_does_not_change_the_original
    empty = Progress.empty
    empty.record(LAYOUT, '01-home-row', result)

    assert_equal %i[untaken untaken untaken], states(empty)
  end
end
