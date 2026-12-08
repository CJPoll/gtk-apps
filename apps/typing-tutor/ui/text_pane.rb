# frozen_string_literal: true

module TypingTutor
  module UI
    # The text being typed: a wrapping monospace label whose Pango markup
    # SpanMarkup builds from the session's WordSpans.
    class TextPane < Gtk::Box
      def initialize
        super(:vertical, 0)
        add_css_class('tt-text-pane')
        @label = Gtk::Label.new('')
        @label.wrap = true
        @label.wrap_mode = :word
        @label.xalign = 0
        @label.yalign = 0
        @label.hexpand = true
        @label.width_chars = 40
        @label.max_width_chars = 60
        @label.lines = 4
        append(@label)
      end

      def render(spans)
        @label.set_markup(SpanMarkup.render(spans))
      end
    end
  end
end
