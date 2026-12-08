# frozen_string_literal: true

module TypingTutor
  module Adapters
    # Reads the corpus files under data/corpus/ and hands their text to
    # Domain::Corpus.parse.
    class CorpusFiles
      TABLES = { 'two' => 'two-char-combos.md', 'three' => 'three-char-combos.md',
                 'four' => 'four-char-combos.md' }.freeze

      def initialize(dir)
        @dir = dir
      end

      def load
        Domain::Corpus.parse(words_text: read('common-words.txt'),
                             tables: TABLES.transform_values { |file| read(file) })
      end

      private

      def read(file)
        File.read(File.join(@dir, file))
      rescue Errno::ENOENT
        raise Domain::Corpus::Invalid, "corpus file missing: #{File.join(@dir, file)}"
      end
    end
  end
end
