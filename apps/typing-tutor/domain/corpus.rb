# frozen_string_literal: true

module TypingTutor
  module Domain
    # The frequency data lessons are drawn from: common words by rank, and
    # letter-combination tables by count. Parsing is pure (text in, structs
    # out); reading the files is Adapters::CorpusFiles' job.
    class Corpus
      Entry = Struct.new(:text, :rank, :count, keyword_init: true)

      class Invalid < StandardError; end

      SOURCES = %w[words two three four].freeze
      WORD = /\A[a-z]+\z/
      TABLE_ROW = /\A\|\s*([a-z]+)\s*\|\s*(\d+)\s*\|\s*\z/
      VOWEL = /[aeiouy]/

      # words_text: one word per line, most common first.
      # tables: { 'two' => markdown, 'three' => markdown, 'four' => markdown }.
      def self.parse(words_text:, tables:)
        missing = (SOURCES - ['words']) - tables.keys
        raise Invalid, "combo tables missing: #{missing.join(', ')}" unless missing.empty?

        words = parse_words(words_text)
        raise Invalid, 'word list has no usable words' if words.empty?

        combos = tables.to_h do |name, text|
          entries = parse_table(text)
          raise Invalid, "combo table #{name} has no rows" if entries.empty?

          [name, entries]
        end
        new(words: words, combos: combos)
      end

      # Rank is the 1-based line position in the original list, kept even for
      # words dropped as noise, so a frequency band means the same thing as
      # in the source file. Dropped: non-letters, single letters, and strings
      # with no vowel (abbreviations such as "rss", "tv").
      def self.parse_words(text)
        text.each_line.with_index(1).filter_map do |line, rank|
          word = line.strip.downcase
          next unless word.match?(WORD) && word.length >= 2 && word.match?(VOWEL)

          Entry.new(text: word, rank: rank, count: nil)
        end
      end

      # Rows of a `| combination | count |` table, ranked by count (highest
      # first, table order breaking ties).
      def self.parse_table(text)
        rows = text.each_line.filter_map do |line|
          m = line.strip.match(TABLE_ROW)
          [m[1], m[2].to_i] if m
        end
        rows.each_with_index.sort_by { |(_, count), i| [-count, i] }
            .each_with_index.map { |((combo, count), _), i| Entry.new(text: combo, rank: i + 1, count: count) }
      end

      attr_reader :words

      def initialize(words:, combos:)
        @words = words.freeze
        @combos = combos.freeze
      end

      # Entries of a source, most frequent first.
      def entries(source)
        return @words if source == 'words'

        @combos.fetch(source) { raise ArgumentError, "unknown corpus source #{source.inspect}" }
      end
    end
  end
end
