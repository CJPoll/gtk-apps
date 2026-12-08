# frozen_string_literal: true

module TypingTutor
  module Domain
    # What each key cap of the matrix shows. Returns
    # { 'left' => rows, 'right' => rows }, rows in display order (top, home,
    # bottom), five caps each, column 0 first.
    #   spare    no letter on this key
    #   pressed  held down right now
    #   locked   a letter the lesson has not unlocked yet
    #   focus    a letter new in this lesson (outlined)
    module KeyboardView
      KeyCap = Struct.new(:letter, :half, :row, :column, :spare, :pressed, :locked, :focus, keyword_init: true)

      DISPLAY_ROWS = [2, 1, 0].freeze

      module_function

      def build(layout:, lesson:, pressed:)
        lit = pressed.to_h { |pos| [pos, true] }
        available = lesson&.available
        focus = lesson ? lesson.focus_keys : []
        Layout::HALVES.to_h do |half|
          rows = DISPLAY_ROWS.map do |row|
            (0...Layout::COLUMNS).map do |col|
              letter = layout.key_at(half, row, col)&.letter
              KeyCap.new(letter: letter, half: half, row: row, column: col, spare: letter.nil?,
                         pressed: lit.key?([half, row, col]),
                         locked: !letter.nil? && !available.nil? && !available.include?(letter),
                         focus: !letter.nil? && focus.include?(letter))
            end
          end
          [half, rows]
        end
      end
    end
  end
end
