# frozen_string_literal: true

module TypingTutor
  module UI
    # The tutor's text and key-cap sizes for a FontScale, as CSS. Every size
    # derives from the BASE table (the px values in assets/typing-tutor.css),
    # so one number scales the typing text, the keyboard matrix, the stats,
    # the lesson list and the result panel together. Loaded over the static
    # sheets at a higher priority (Window). Pure, so it is unit-tested.
    module FontCss
      # [selector, base px]. Generic first, specific after.
      FONT_BASES = [
        ['', 14],
        ['.tt-heading', 24], ['.tt-subtle', 15], ['.tt-hint', 13], ['.tt-message', 15],
        ['.tt-error-text', 16], ['.tt-lesson-title', 16], ['.tt-lesson-state', 14],
        ['.tt-text-pane label', 28], ['.tt-stats label', 16], ['.tt-keycap label', 22],
        ['.tt-result-verdict', 26]
      ].freeze
      KEYCAP_BASE = 58

      module_function

      def build(scale)
        fonts = FONT_BASES.map do |selector, base|
          target = selector.empty? ? '.tt-root, .tt-root *' : selector
          "#{target} { font-size: #{scale.px(base)}px; }"
        end
        cap = scale.px(KEYCAP_BASE)
        (fonts + [".tt-keycap { min-width: #{cap}px; min-height: #{cap}px; }"]).join("\n")
      end
    end
  end
end
