# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorLessonGeneratorTest < Minitest::Test
  G = TypingTutor::Domain::LessonGenerator
  include TypingTutorFixtures

  HOME_SPEC = {
    'slug' => 'home-row', 'title' => 'Home row (%{new_keys})', 'goal' => 'Fingers: %{fingers}',
    'unlock' => { 'rows' => ['home'] }, 'pass' => { 'min_accuracy' => 0.9, 'min_wpm' => 10 },
    'exercises' => [{ 'kind' => 'combo', 'source' => 'three', 'min_items' => 1 },
                    { 'kind' => 'word', 'source' => 'words', 'min_items' => 1 }]
  }.freeze

  def plan(*specs) = { 'schema_version' => 1, 'lessons' => specs }

  def spec(overrides = {}) = Marshal.load(Marshal.dump(HOME_SPEC)).merge(overrides)

  def generate(*specs, corpus: self.corpus) = G.generate(layout: layout, corpus: corpus, plan: plan(*specs))

  def items_of(lesson) = lesson['exercises'].flat_map { |e| e['items'] }

  def test_first_lesson_unlocks_the_home_row_and_uses_only_home_keys
    lesson = generate(spec).lessons.first

    assert_equal HOME, lesson['unlocks']
    assert_equal HOME, lesson['available']
    assert_equal %w[ate ent ers ion sta tio], lesson['exercises'][0]['items'].sort
    assert_equal %w[art in is it not on to], lesson['exercises'][1]['items'].sort
    assert(items_of(lesson).all? { |i| i.chars.all? { |c| HOME.include?(c) } })
  end

  def test_title_and_goal_placeholders_and_finger_order
    lesson = generate(spec).lessons.first

    assert_equal 'Home row (o a e i u v t s n r)', lesson['title']
    assert_equal 'Fingers: left-pinky, left-ring, left-middle, left-index, right-index, right-middle, right-ring, right-pinky',
                 lesson['goal']
  end

  def test_a_later_unlock_adds_only_new_keys_and_every_item_uses_one
    bottom = spec('slug' => 'bottom-index', 'unlock' => { 'rows' => ['bottom'], 'fingers' => ['index'], 'stretch' => false })

    lessons = generate(spec, bottom).lessons

    assert_equal %w[h d], lessons[1]['unlocks']
    assert_equal HOME + %w[h d], lessons[1]['available']
    assert_equal %w[the], lessons[1]['exercises'][0]['items']
    assert_equal %w[the and], lessons[1]['exercises'][1]['items']
    assert(items_of(lessons[1]).all? { |i| i.match?(/[hd]/) })
  end

  def test_no_item_ever_uses_a_key_not_yet_unlocked
    later = spec('slug' => 'review', 'exercises' => [{ 'kind' => 'word', 'source' => 'words', 'min_items' => 1 }])
    later.delete('unlock')

    lessons = generate(spec, later).lessons

    lessons.each do |lesson|
      items_of(lesson).each { |item| assert_empty item.chars - lesson['available'], "#{lesson['id']} #{item}" }
    end
  end

  def test_a_lesson_without_unlock_draws_from_all_available_keys
    review = spec('slug' => 'review', 'exercises' => [{ 'kind' => 'combo', 'source' => 'four', 'min_items' => 1 }])
    review.delete('unlock')

    lesson = generate(spec, review).lessons[1]

    assert_empty lesson['unlocks']
    assert_equal({ 'keys' => [], 'fingers' => [] }, lesson['focus'])
    assert_equal %w[tion atio ions ents inte nter], lesson['exercises'][0]['items']
  end

  def test_a_lesson_whose_unlock_adds_nothing_is_skipped_and_reported
    again = spec('slug' => 'home-again')

    result = generate(spec, again)

    assert_equal 1, result.lessons.size
    assert(result.report.any? { |l| l.start_with?('skipped home-again') })
  end

  def test_a_thin_pool_raises_naming_the_lesson_and_exercise
    thin = spec('exercises' => [{ 'kind' => 'combo', 'title' => 'Quads', 'source' => 'four', 'min_items' => 50 }])

    error = assert_raises(G::Error) { generate(thin) }
    assert_match(/01-home-row exercises\[0\] \(Quads\): only 6 items/, error.message)
  end

  def test_take_caps_items_and_sample_never_exceeds_items
    capped = spec('exercises' => [{ 'kind' => 'combo', 'source' => 'four', 'take' => 3, 'sample' => 10, 'min_items' => 1,
                                    'filter' => { 'require_new' => false } }])

    ex = generate(capped).lessons.first['exercises'].first

    assert_equal %w[tion atio ions], ex['items']
    assert_equal 3, ex['sample']
    assert_equal 1, ex['repeat']
  end

  def test_rank_band_and_length_filters
    band = spec('exercises' => [{ 'kind' => 'word', 'source' => 'words', 'min_items' => 1,
                                  'filter' => { 'require_new' => false, 'rank_from' => 3, 'rank_to' => 7, 'min_length' => 2, 'max_length' => 2 } }])

    assert_equal %w[in is on it], generate(band).lessons.first['exercises'].first['items']
  end

  def test_alternating_and_same_hand_filters
    alt = spec('exercises' => [{ 'kind' => 'combo', 'source' => 'two', 'min_items' => 1, 'filter' => { 'alternating' => true, 'require_new' => false } }])
    one = spec('exercises' => [{ 'kind' => 'combo', 'source' => 'three', 'min_items' => 1, 'filter' => { 'same_hand' => true } },
                               { 'kind' => 'combo', 'source' => 'two', 'min_items' => 1, 'filter' => { 'same_hand' => true } }])
    tables = { 'two' => [%w[in 9], %w[st 8], %w[at 7]], 'three' => [%w[ion 9], %w[sts 8], %w[tnt 7]],
               'four' => [%w[tion 9]] }
    c = corpus(tables: tables)

    assert_equal %w[in at], generate(alt, corpus: c).lessons.first['exercises'].first['items']
    assert_equal [%w[sts tnt], %w[st]], generate(one, corpus: c).lessons.first['exercises'].map { |e| e['items'] }
  end

  def test_mixed_sources_interleave
    mixed = spec('exercises' => [{ 'kind' => 'mixed', 'sources' => %w[four words], 'take' => 2, 'min_items' => 1,
                                  'filter' => { 'require_new' => false } }])

    assert_equal %w[tion to atio in], generate(mixed).lessons.first['exercises'].first['items']
  end

  def test_items_rotate_across_new_keys_so_a_rare_one_is_not_crowded_out
    top = spec('slug' => 'top-index', 'unlock' => { 'rows' => ['top'], 'fingers' => ['index'], 'stretch' => false },
               'exercises' => [{ 'kind' => 'word', 'source' => 'words', 'take' => 4, 'min_items' => 1 }])
    words = %w[me man time more name main many just jan tin sit]

    items = generate(spec, top, corpus: corpus(words: words)).lessons[1]['exercises'].first['items']

    assert_equal %w[just me jan man], items
  end

  def test_literal_items_are_checked_against_unlocked_keys
    ok = spec('exercises' => [{ 'kind' => 'word', 'items' => %w[sit tin], 'min_items' => 1 }])
    bad = spec('exercises' => [{ 'kind' => 'word', 'items' => %w[sit zap], 'min_items' => 1 }])

    assert_equal %w[sit tin], generate(ok).lessons.first['exercises'].first['items']
    error = assert_raises(G::Error) { generate(bad) }
    assert_match(/literal items use keys not yet unlocked: zap/, error.message)
  end

  # --- contains_top: words built on the most common combos -----------------

  ALL_ROWS = { 'rows' => %w[home bottom top] }.freeze

  def combo_words_corpus
    corpus(words: %w[the nation ions into station mention ration enter atom intent events],
           tables: { 'two' => [%w[in 9]], 'three' => [%w[ion 9]],
                     'four' => [%w[ions 5], %w[tion 9], %w[atio 8], %w[ents 6]] })
  end

  def contains_top_lesson(top:, take:)
    everything = spec('slug' => 'all-keys', 'unlock' => ALL_ROWS)
    words = spec('slug' => 'combo-words', 'exercises' => [
                   { 'kind' => 'word', 'source' => 'words', 'take' => take, 'min_items' => take,
                     'filter' => { 'contains_top' => { 'source' => 'four', 'top' => top } } }
                 ])
    words.delete('unlock')
    generate(everything, words, corpus: combo_words_corpus).lessons.last
  end

  def test_contains_top_takes_the_first_words_holding_a_top_combo_in_frequency_order
    lesson = contains_top_lesson(top: 2, take: 3)

    # Top 2 four-letter combos by count: tion (9), atio (8). "ions" (5) and
    # "ents" (6) are not in the top 2, so the word "ions" is out.
    assert_equal %w[nation station mention], lesson['exercises'][0]['items']
  end

  def test_contains_top_matches_a_combo_at_any_position_and_gives_exactly_take_items
    lesson = contains_top_lesson(top: 3, take: 5)

    # Top 3: tion, atio, ents. "events" ends in ents; "intent" holds none
    # ("tent" is not "ents"); "ions" is rank 4, so it is out.
    assert_equal %w[nation station mention ration events], lesson['exercises'][0]['items']
  end

  def test_contains_top_with_too_few_matching_words_is_an_error_not_a_short_lesson
    error = assert_raises(G::Error) { contains_top_lesson(top: 2, take: 6) }

    assert_match(/only 4 items/, error.message)
  end

  def test_contains_top_shape_errors
    bad = spec('exercises' => [{ 'kind' => 'word', 'source' => 'words',
                                 'filter' => { 'contains_top' => { 'source' => 'words', 'top' => 0, 'tops' => 1 } } }])

    error = assert_raises(G::Error) { generate(bad) }

    assert_match(/contains_top: unknown key "tops"/, error.message)
    assert_match(/contains_top.source must be one of two\|three\|four/, error.message)
    assert_match(/contains_top.top must be a positive integer/, error.message)
  end

  def test_plan_typos_are_errors_not_silently_ignored
    typo = spec('exercises' => [{ 'kind' => 'word', 'source' => 'words', 'filter' => { 'rank_too' => 5 } }])

    error = assert_raises(G::Error) { generate(typo) }
    assert_match(/unknown key "rank_too"/, error.message)
  end

  def test_plan_shape_errors
    error = assert_raises(G::Error) do
      generate(spec('slug' => 'Bad Slug', 'exercises' => [{ 'kind' => 'word', 'source' => 'five', 'items' => ['a'] }]))
    end

    assert_match(/slug must be lower-case words/, error.message)
    assert_match(/needs exactly one of source, sources, items/, error.message)
    assert_match(/unknown source "five"/, error.message)
  end

  def test_output_is_deterministic_and_validates
    first = generate(spec)
    second = generate(spec)

    assert_equal first.lessons, second.lessons
    assert_empty TypingTutor::Domain::LessonValidator.series_errors(first.lessons, layout: layout)
  end
end
