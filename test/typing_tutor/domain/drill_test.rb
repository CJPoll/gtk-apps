# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorDrillTest < Minitest::Test
  include TypingTutorFixtures

  Drill = TypingTutor::Domain::Drill

  def lesson(exercises)
    TypingTutor::Domain::Lesson.from_h(lesson_hash('exercises' => exercises))
  end

  def test_samples_per_exercise_and_repeats_in_place
    run = Drill.build(lesson([{ 'kind' => 'combo', 'items' => %w[sit tin ant one], 'sample' => 2, 'repeat' => 2 }]),
                      rng: Random.new(1))

    assert_equal 4, run.size
    assert_equal run[0], run[1]
    assert_equal run[2], run[3]
    refute_equal run[0], run[2]
    assert(run.all? { |item| %w[sit tin ant one].include?(item) })
  end

  def test_exercises_stay_in_lesson_order
    run = Drill.build(lesson([{ 'kind' => 'combo', 'items' => %w[sit tin], 'sample' => 2 },
                              { 'kind' => 'word', 'items' => %w[on in], 'sample' => 2 }]),
                      rng: Random.new(1))

    assert_equal %w[sit tin], run.first(2).sort
    assert_equal %w[in on], run.last(2).sort
  end

  def test_same_seed_gives_the_same_run
    les = lesson([{ 'kind' => 'combo', 'items' => %w[sit tin ant one ear], 'sample' => 3 }])

    assert_equal Drill.build(les, rng: Random.new(7)), Drill.build(les, rng: Random.new(7))
  end

  def test_sample_equal_to_item_count_uses_every_item_once
    run = Drill.build(lesson([{ 'kind' => 'combo', 'items' => %w[sit tin ant one], 'sample' => 4 }]),
                      rng: Random.new(3))

    assert_equal %w[ant one sit tin], run.sort
  end
end
