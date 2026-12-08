# frozen_string_literal: true

require 'test_helper'
require 'yaml'

# Data check on the committed series: the files the app ships must pass the
# same validator the app loads them with, and Lesson 1 must be what Cody
# asked for. Reads the repo's own data files in setup; the code under test is
# the pure validator.
class TypingTutorCommittedLessonsTest < Minitest::Test
  APP = File.expand_path('../../../apps/typing-tutor', __dir__)

  def setup
    @layout = TypingTutor::Domain::Layout.build(YAML.safe_load_file(File.join(APP, 'layouts', '02-alternation.yaml')))
    @lessons = Dir.glob(File.join(APP, 'lessons', '02-alternation', '*.yaml')).sort.map { |p| YAML.safe_load_file(p) }
  end

  def test_the_series_validates
    assert_empty TypingTutor::Domain::LessonValidator.series_errors(@lessons, layout: @layout)
  end

  def test_the_series_has_15_to_25_lessons_and_teaches_every_letter
    assert_includes 15..25, @lessons.size
    assert_equal @layout.letters.sort, @lessons.last['available'].sort
  end

  def test_lesson_one_is_home_row_three_and_four_letter_combos_plus_home_row_words
    first = @lessons.first
    home = @layout.letters_where(rows: ['home'])
    kinds = first['exercises'].map { |e| [e['kind'], e['items'].map(&:length).uniq.sort] }

    assert_equal home.sort, first['available'].sort
    assert_equal [['combo', [3]], ['combo', [4]]], kinds.first(2)
    assert_equal 'word', kinds.last[0]
    first['exercises'].flat_map { |e| e['items'] }.each { |item| assert_empty item.chars - home, item }
  end

  # Cody: "the top 20 most common words that have a 4-character combination
  # matching the top 10 most common 4-character combinations".
  def test_the_top_combo_words_lesson_follows_the_four_letter_combos_lesson
    ids = @lessons.map { |l| l['id'] }
    combos_at = ids.index { |id| id.end_with?('-top-four-letter-combos') }
    lesson = @lessons[combos_at + 1]

    assert_match(/\A\d\d-words-with-top-four-combos\z/, lesson['id'])
    assert_equal ['word'], lesson['exercises'].map { |e| e['kind'] }
    assert_equal top_combo_words(combos: 10, words: 20), lesson['exercises'][0]['items']
  end

  # Recomputed from the corpus files: the 10 four-letter combos with the
  # highest counts, then the first 20 words (frequency order) holding one.
  def top_combo_words(combos:, words:)
    corpus_dir = File.join(APP, 'data', 'corpus')
    table = File.read(File.join(corpus_dir, 'four-char-combos.md'))
    top = TypingTutor::Domain::Corpus.parse_table(table).first(combos).map(&:text)
    list = TypingTutor::Domain::Corpus.parse_words(File.read(File.join(corpus_dir, 'common-words.txt'))).map(&:text)
    list.select { |w| top.any? { |c| w.include?(c) } }.first(words)
  end

  def test_file_names_match_lesson_ids
    names = Dir.glob(File.join(APP, 'lessons', '02-alternation', '*.yaml')).sort.map { |p| File.basename(p, '.yaml') }

    assert_equal @lessons.map { |l| l['id'] }, names
  end
end
