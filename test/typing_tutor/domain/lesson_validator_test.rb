# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorLessonValidatorTest < Minitest::Test
  V = TypingTutor::Domain::LessonValidator
  include TypingTutorFixtures

  def errors_for(overrides) = V.lesson_errors(lesson_hash(overrides), layout: layout)

  def test_a_valid_lesson_has_no_errors
    assert_empty V.lesson_errors(lesson_hash, layout: layout)
  end

  def test_an_item_using_a_locked_key_is_rejected_by_name
    ex = [{ 'kind' => 'word', 'items' => %w[sit zap] }]

    assert_includes errors_for('exercises' => ex), '01-home-row: exercises[0].items[1] "zap" uses locked keys: z p'
  end

  def test_items_must_be_lower_case_letters
    ex = [{ 'kind' => 'word', 'items' => ['Sit', 'it s', 3] }]

    errors = errors_for('exercises' => ex)

    assert_equal 3, errors.count { |e| e.include?('must be lower-case letters only') }
  end

  def test_unknown_kind_empty_items_and_bad_sample_or_repeat
    ex = [{ 'kind' => 'phrase', 'items' => [] },
          { 'kind' => 'word', 'items' => %w[sit], 'sample' => 2, 'repeat' => 0 }]

    errors = errors_for('exercises' => ex)

    assert(errors.any? { |e| e.include?('exercises[0].kind must be one of combo|word|mixed') })
    assert(errors.any? { |e| e.include?('exercises[0].items must be a non-empty list') })
    assert(errors.any? { |e| e.include?('exercises[1].sample must be an integer from 1 to 1') })
    assert(errors.any? { |e| e.include?('exercises[1].repeat must be a positive integer') })
  end

  def test_sample_and_repeat_default_when_absent
    assert_empty errors_for('exercises' => [{ 'kind' => 'word', 'items' => %w[sit]}])
  end

  def test_header_fields
    errors = errors_for('schema_version' => 9, 'id' => 'home', 'order' => 0, 'layout' => '01-balanced', 'goal' => ' ')

    ['schema_version must be 1', 'id must look like NN-slug', 'order must be a positive integer',
     'layout must be "02-alternation"', 'goal must be a non-empty string'].each do |msg|
      assert(errors.any? { |e| e.include?(msg) }, "expected an error containing #{msg.inspect} in #{errors}")
    end
  end

  def test_key_lists_must_be_layout_letters_and_available_must_cover_unlocks
    errors = errors_for('unlocks' => %w[o 1], 'available' => %w[o a])
    assert(errors.any? { |e| e.include?('unlocks must be a list of single letters') })

    errors = errors_for('unlocks' => %w[o z], 'available' => %w[o a])
    assert(errors.any? { |e| e.include?('available must include every unlocked letter (missing z)') })
  end

  def test_focus_keys_must_be_available_and_fingers_named
    errors = errors_for('focus' => { 'keys' => %w[z], 'fingers' => %w[left-thumb] })

    assert(errors.any? { |e| e.include?('focus.keys must be available letters (not available: z)') })
    assert(errors.any? { |e| e.include?('focus.fingers must be a list of') })
  end

  def test_pass_ranges
    errors = errors_for('pass' => { 'min_accuracy' => 1.5, 'min_wpm' => -1 })

    assert(errors.any? { |e| e.include?('pass.min_accuracy must be a number above 0 and at most 1') })
    assert(errors.any? { |e| e.include?('pass.min_wpm must be a number of 0 or more') })
  end

  def series
    second = lesson_hash('id' => '02-bottom-index', 'order' => 2, 'unlocks' => %w[h d],
                         'available' => HOME + %w[h d],
                         'focus' => { 'keys' => %w[h d], 'fingers' => %w[left-index right-index] },
                         'exercises' => [{ 'kind' => 'word', 'items' => %w[the and] }])
    [lesson_hash, second]
  end

  def test_a_valid_series_has_no_errors
    assert_empty V.series_errors(series, layout: layout)
  end

  def test_available_must_be_exactly_the_cumulative_unlocks
    lessons = series
    lessons[1]['available'] = HOME + %w[h d z]
    lessons[1]['unlocks'] = %w[h d]

    errors = V.series_errors(lessons, layout: layout)

    assert(errors.any? { |e| e.start_with?('02-bottom-index: available must be exactly the letters unlocked by lessons 1..2') })
  end

  def test_a_letter_unlocked_twice_is_rejected
    lessons = series
    lessons[1]['unlocks'] = %w[h d o]

    errors = V.series_errors(lessons, layout: layout)

    assert(errors.any? { |e| e.include?('unlocks letters an earlier lesson already unlocked: o') })
  end

  def test_order_gaps_and_duplicate_ids
    lessons = series
    lessons[1]['order'] = 3
    lessons[1]['id'] = '01-home-row'

    errors = V.series_errors(lessons, layout: layout)

    assert_includes errors, '01-home-row: id used by more than one lesson'
    assert(errors.any? { |e| e.include?('lesson order must run 1..2') })
  end

  def test_an_empty_series_is_an_error
    assert_equal ['a lesson series must contain at least one lesson'], V.series_errors([], layout: layout)
  end
end
