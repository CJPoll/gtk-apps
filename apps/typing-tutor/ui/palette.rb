# frozen_string_literal: true

module TypingTutor
  module UI
    # The cyberpunk theme's colours for what CSS cannot reach: Pango markup in
    # the text pane. Every value also appears in assets/base.css or
    # apps/typing-tutor/assets/typing-tutor.css (test/typing_tutor/ui/palette_test.rb),
    # so the two cannot drift. No GTK here, so the test loads it headless.
    module Palette
      CURRENT = '#00f3ff'    # Neon Cyan, base0D: the current item ("neon teal")
      NEXT = '#f1fa8c'       # Neon Yellow, base08: the next two items
      ERROR = '#ff0066'      # Neon Red, base0F: errored characters
      UPCOMING = '#9b9dc7'   # Muted purple, base04: items further ahead
      DONE = '#5a5b7d'       # Purple-gray, base03: items already typed
      BACKGROUND = '#0a0e27' # Deep Dark, base00
      KEY_FILL = '#1a1b3d'   # Dark Purple, base01
      KEY_BORDER = '#252847' # Lighter Purple, base02
      KEY_LETTER = '#e0e0ff' # Soft White, base05
      PRESSED = '#ff00ff'    # Neon Magenta, base09: keys held down
      FOCUS = '#599cff'      # Electric Blue, base0B: keys new in the lesson
    end
  end
end
