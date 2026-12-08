# frozen_string_literal: true

module TypingTutor
  module UI
    # Turns TextSpans::WordSpan values into Pango markup for UI::TextPane.
    # Pure (no GTK), so the colour rules are unit-tested:
    #   done     Palette::DONE       current  Palette::CURRENT (typed chars
    #   next     Palette::NEXT                bold, cursor char underlined)
    #   upcoming Palette::UPCOMING   errored  Palette::ERROR in any role
    # An errored space is drawn as a red middle dot so it is visible.
    module SpanMarkup
      ROLE_COLOURS = {
        done: Palette::DONE, current: Palette::CURRENT, next: Palette::NEXT, upcoming: Palette::UPCOMING
      }.freeze
      ERRORED_SPACE = '·'

      module_function

      def render(spans)
        styled = spans.each_with_index.flat_map do |span, i|
          chars = span.text.chars
          chars << ' ' if i < spans.size - 1
          chars.each_with_index.map { |char, j| styled_char(span, char, j) }
        end
        styled.chunk_while { |a, b| a[1] == b[1] }.map do |run|
          text = escape(run.map(&:first).join)
          "<span #{attributes(run.first[1])}>#{text}</span>"
        end.join
      end

      def escape(text)
        text.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;')
      end

      # [char, style] where style is [colour, weight, underline].
      def styled_char(span, char, index)
        errored = span.errored.include?(index)
        char = ERRORED_SPACE if errored && char == ' '
        colour = errored ? Palette::ERROR : ROLE_COLOURS.fetch(span.role)
        current = span.role == :current && span.cursor
        bold = current && index < span.cursor && char != ' '
        underline = current && index == span.cursor
        [char, [colour, bold, underline]]
      end

      def attributes((colour, bold, underline))
        attrs = [%(foreground="#{colour}")]
        attrs << 'weight="bold"' if bold
        attrs << 'underline="single"' if underline
        attrs.join(' ')
      end

      private_class_method :styled_char, :attributes
    end
  end
end
