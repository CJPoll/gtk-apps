# frozen_string_literal: true

module TypingTutor
  module Domain
    # A split keyboard layout: two 3x5 halves, one letter (or a spare) per key,
    # a finger per column. Built from the plain hash a layout YAML file loads
    # into; pure, so the generator, the validator and the keyboard view all
    # share one reading of the file.
    class Layout
      Key = Struct.new(:letter, :half, :row, :column, :finger, :stretch, keyword_init: true) do
        def hand = half
        def finger_name = "#{half}-#{finger}"
      end

      class Invalid < StandardError; end

      HALVES = %w[left right].freeze
      FINGERS = %w[pinky ring middle index].freeze
      # Row numbers follow the keyboard: 0 bottom, 1 home, 2 top.
      ROWS = { 'bottom' => 0, 'home' => 1, 'top' => 2 }.freeze
      COLUMNS = 5
      ALPHABET = ('a'..'z').to_a.freeze
      SCHEMA_VERSION = 1

      attr_reader :id, :name, :keys

      def self.build(hash)
        errors = errors(hash)
        raise Invalid, "invalid layout: #{errors.join('; ')}" unless errors.empty?

        new(hash)
      end

      # Every problem with the hash, so a hand-edited layout reports all of
      # them at once rather than one per run.
      def self.errors(hash)
        return ['layout must be a mapping'] unless hash.is_a?(Hash)

        errors = []
        errors << "schema_version must be #{SCHEMA_VERSION}" unless hash['schema_version'] == SCHEMA_VERSION
        errors << 'id must be a non-empty string' unless present_string?(hash['id'])
        errors << 'name must be a non-empty string' unless present_string?(hash['name'])
        halves = hash['halves']
        unless halves.is_a?(Hash) && halves.keys.sort == HALVES
          return errors << 'halves must have exactly the keys left and right'
        end

        HALVES.each { |half| errors.concat(half_errors(half, halves[half])) }
        errors.concat(letter_errors(halves)) if errors.empty?
        errors
      end

      def self.half_errors(half, spec)
        return ["halves.#{half} must be a mapping"] unless spec.is_a?(Hash)

        errors = []
        fingers = spec['fingers']
        unless fingers.is_a?(Array) && fingers.size == COLUMNS && fingers.all? { |f| FINGERS.include?(f) }
          errors << "halves.#{half}.fingers must list #{COLUMNS} of #{FINGERS.join('|')}"
        end
        stretch = spec.fetch('stretch_columns', [])
        unless stretch.is_a?(Array) && stretch.all? { |c| c.is_a?(Integer) && c.between?(0, COLUMNS - 1) }
          errors << "halves.#{half}.stretch_columns must be column numbers 0-#{COLUMNS - 1}"
        end
        rows = spec['rows']
        unless rows.is_a?(Hash) && rows.keys.sort == ROWS.keys.sort
          return errors << "halves.#{half}.rows must have exactly the keys #{ROWS.keys.join(', ')}"
        end

        rows.each do |row, cells|
          unless cells.is_a?(Array) && cells.size == COLUMNS
            errors << "halves.#{half}.rows.#{row} must have #{COLUMNS} entries"
            next
          end
          cells.each_with_index do |cell, col|
            next if cell.nil? || ALPHABET.include?(cell)

            errors << "halves.#{half}.rows.#{row}[#{col}] #{cell.inspect} must be one lower-case letter or ~ (spare)"
          end
        end
        errors
      end

      def self.letter_errors(halves)
        letters = halves.values.flat_map { |spec| spec['rows'].values.flatten.compact }
        errors = letters.tally.select { |_, n| n > 1 }.keys.map { |l| "letter #{l} appears more than once" }
        missing = ALPHABET - letters
        errors << "letters missing from the layout: #{missing.join(' ')}" unless missing.empty?
        errors
      end

      def self.present_string?(value) = value.is_a?(String) && !value.strip.empty?

      private_class_method :half_errors, :letter_errors, :present_string?

      def initialize(hash)
        @id = hash['id']
        @name = hash['name']
        @keys = HALVES.flat_map { |half| build_keys(half, hash['halves'][half]) }.freeze
        @by_letter = @keys.select(&:letter).to_h { |k| [k.letter, k] }.freeze
        @by_position = @keys.to_h { |k| [[k.half, k.row, k.column], k] }.freeze
      end

      def letters = @by_letter.keys

      def key_for(letter) = @by_letter[letter]

      # The key at a physical position, spare or not; nil off the grid.
      def key_at(half, row, column) = @by_position[[half, row, column]]

      def finger_for(letter) = key_for(letter)&.finger_name

      # Letters on the keys matching every given criterion (nil = any).
      # rows: row names; fingers: finger names (pinky..index); halves: left/right;
      # stretch: true (stretch columns only) / false (exclude them).
      def letters_where(rows: nil, fingers: nil, halves: nil, stretch: nil)
        @keys.select do |key|
          key.letter &&
            (rows.nil? || rows.map { |r| ROWS.fetch(r) }.include?(key.row)) &&
            (fingers.nil? || fingers.include?(key.finger)) &&
            (halves.nil? || halves.include?(key.half)) &&
            (stretch.nil? || key.stretch == stretch)
        end.map(&:letter)
      end

      private

      def build_keys(half, spec)
        stretch_columns = spec.fetch('stretch_columns', [])
        spec['rows'].flat_map do |row_name, cells|
          cells.each_with_index.map do |letter, column|
            Key.new(letter: letter, half: half, row: ROWS.fetch(row_name), column: column,
                    finger: spec['fingers'][column], stretch: stretch_columns.include?(column))
          end
        end
      end
    end
  end
end
