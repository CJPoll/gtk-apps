# frozen_string_literal: true

module TypingTutor
  module UI
    # Which key presses are text-size shortcuts. Pure (keysym numbers, no
    # GTK), so it is unit-tested. Ctrl+= and Ctrl++ (and keypad plus) zoom in,
    # Ctrl+- (and keypad minus) zoom out, Ctrl+0 resets. Alt held means it is
    # something else.
    module ZoomShortcuts
      IN = [0x3d, 0x2b, 0xffab].freeze   # equal, plus, KP_Add
      OUT = [0x2d, 0xffad].freeze        # minus, KP_Subtract
      RESET = [0x30, 0xffb0].freeze      # 0, KP_0

      module_function

      # :zoom_in, :zoom_out, :zoom_reset, or nil.
      def action(keyval, ctrl:, alt:)
        return nil unless ctrl && !alt

        if IN.include?(keyval) then :zoom_in
        elsif OUT.include?(keyval) then :zoom_out
        elsif RESET.include?(keyval) then :zoom_reset
        end
      end
    end
  end
end
