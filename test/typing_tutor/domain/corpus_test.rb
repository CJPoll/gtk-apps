# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

class TypingTutorCorpusTest < Minitest::Test
  Corpus = TypingTutor::Domain::Corpus
  include TypingTutorFixtures

  def test_words_keep_their_source_rank_and_drop_noise
    words = Corpus.parse_words("the\na\nrss\nOf\nco-op\nart\n")

    assert_equal [['the', 1], ['of', 4], ['art', 6]], words.map { |e| [e.text, e.rank] }
  end

  def test_table_rows_are_ranked_by_count_with_table_order_breaking_ties
    text = table_text([%w[on 5], %w[in 9], %w[at 5]])

    entries = Corpus.parse_table(text)

    assert_equal [['in', 1, 9], ['on', 2, 5], ['at', 3, 5]], entries.map { |e| [e.text, e.rank, e.count] }
  end

  def test_entries_by_source
    c = corpus

    assert_equal 'the', c.entries('words').first.text
    assert_equal 'tion', c.entries('four').first.text
    assert_raises(ArgumentError) { c.entries('five') }
  end

  def test_a_missing_or_empty_table_is_an_error_not_an_empty_source
    assert_raises(Corpus::Invalid) { Corpus.parse(words_text: "the\n", tables: { 'two' => '', 'three' => '' }) }
    error = assert_raises(Corpus::Invalid) do
      Corpus.parse(words_text: "the\n", tables: { 'two' => '', 'three' => '', 'four' => '' })
    end
    assert_match(/combo table two has no rows/, error.message)
  end
end
