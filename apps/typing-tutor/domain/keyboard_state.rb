# frozen_string_literal: true

module TypingTutor
  module Domain
    # Which keys are held right now, by keycode. GTK sends a repeated
    # key-pressed for a held key; press reports it as :repeat so holding a
    # key is one keystroke. A key with no grid position (space) is tracked
    # for repeat but never lit.
    class KeyboardState
      def initialize
        @held = {}
      end

      # :new or :repeat.
      def press(keycode, position)
        return :repeat if @held.key?(keycode)

        @held[keycode] = position
        :new
      end

      def release(keycode)
        @held.delete(keycode)
      end

      def clear
        @held.clear
      end

      def pressed_positions = @held.values.compact
    end
  end
end
