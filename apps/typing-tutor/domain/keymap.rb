# frozen_string_literal: true

module TypingTutor
  module Domain
    # A physical keymap: which hardware keycode sits at each 3x5 grid
    # position. Built from the hash a keymaps/<id>.yaml file loads into.
    # Positions use Layout's numbering: [half, row (0 bottom, 1 home, 2 top),
    # column 0-4], so a position looks a letter up with Layout#key_at.
    class Keymap
      class Invalid < StandardError; end

      SCHEMA_VERSION = 1
      KEYCODES = (9..255)

      attr_reader :id

      def self.build(hash)
        errors = errors(hash)
        raise Invalid, "invalid keymap: #{errors.join('; ')}" unless errors.empty?

        new(hash)
      end

      # Every problem at once, each naming its field.
      def self.errors(hash)
        return ['keymap must be a mapping'] unless hash.is_a?(Hash)

        errors = []
        errors << "schema_version must be #{SCHEMA_VERSION}" unless hash['schema_version'] == SCHEMA_VERSION
        errors << 'id must be a non-empty string' unless hash['id'].is_a?(String) && !hash['id'].strip.empty?
        halves = hash['halves']
        unless halves.is_a?(Hash) && halves.keys.sort == Layout::HALVES
          return errors << 'halves must have exactly the keys left and right'
        end

        Layout::HALVES.each { |half| errors.concat(half_errors(half, halves[half])) }
        if errors.empty?
          codes = halves.values.flat_map { |rows| rows.values.flatten.compact }
          codes.tally.each { |code, n| errors << "keycode #{code} appears more than once" if n > 1 }
        end
        errors
      end

      def self.half_errors(half, rows)
        unless rows.is_a?(Hash) && rows.keys.sort == Layout::ROWS.keys.sort
          return ["halves.#{half} must have exactly the keys #{Layout::ROWS.keys.join(', ')}"]
        end

        rows.flat_map do |row, cells|
          next ["halves.#{half}.#{row} must have #{Layout::COLUMNS} entries"] unless cells.is_a?(Array) && cells.size == Layout::COLUMNS

          cells.each_with_index.filter_map do |cell, col|
            next if cell.nil? || (cell.is_a?(Integer) && KEYCODES.cover?(cell))

            "halves.#{half}.#{row}[#{col}] #{cell.inspect} must be a keycode #{KEYCODES.min}-#{KEYCODES.max} or ~"
          end
        end
      end

      private_class_method :half_errors

      def initialize(hash)
        @id = hash['id']
        @positions = {}
        hash['halves'].each do |half, rows|
          rows.each do |row, cells|
            cells.each_with_index do |code, col|
              @positions[code] = [half, Layout::ROWS.fetch(row), col].freeze if code
            end
          end
        end
        @positions.freeze
      end

      # [half, row, column] for a hardware keycode, or nil off the grid.
      def position_for(keycode) = @positions[keycode]
    end
  end
end
