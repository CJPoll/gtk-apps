# frozen_string_literal: true

module TypingTutor
  module Domain
    # Turns a KeyEvent into what the session should do. Two modes:
    #   :physical  the key's hardware position (via the keymap) picks the
    #              layout's letter; the OS letter is ignored.
    #   :keysym    the OS letter is trusted and looked up in the layout.
    # Space is a thumb key off the grid, so it comes from the keyval in both.
    module KeyInput
      Action = Struct.new(:kind, :char, :position, keyword_init: true)

      IGNORE = Action.new(kind: :ignore).freeze
      LETTER = /\A[a-z]\z/

      module_function

      def translate(event, mode:, layout:, keymap:)
        return IGNORE if event.ctrl || event.alt

        case event.special
        when :escape then return Action.new(kind: :abort)
        when :return then return Action.new(kind: :confirm)
        when :space then return Action.new(kind: :type, char: ' ')
        end

        mode == :keysym ? by_letter(event, layout) : by_position(event, layout, keymap)
      end

      def by_position(event, layout, keymap)
        position = keymap.position_for(event.keycode)
        return IGNORE unless position

        key = layout.key_at(*position)
        Action.new(kind: :type, char: key&.letter, position: position)
      end

      def by_letter(event, layout)
        return IGNORE unless event.char.is_a?(String) && event.char.match?(LETTER)

        key = layout.key_for(event.char)
        Action.new(kind: :type, char: event.char, position: key && [key.half, key.row, key.column])
      end

      private_class_method :by_position, :by_letter
    end
  end
end
