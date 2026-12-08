# frozen_string_literal: true

module TypingTutor
  module Domain
    # What the text pane colours, one span per item:
    #   role     :done, :current, :next (the two after current), :upcoming
    #   errored  sorted char indices marked red (text.length = the space after)
    #   cursor   char index within the current item, nil elsewhere
    # Only a window around the current item is returned, so a long run never
    # renders hundreds of words.
    module TextSpans
      WordSpan = Struct.new(:text, :role, :errored, :cursor, keyword_init: true)

      NEXT_COUNT = 2

      module_function

      def window(session, before: 8, after: 40)
        current = session.finished? ? session.items.size : session.word_index
        errored = session.errored.group_by(&:first).transform_values { |pairs| pairs.map(&:last).sort }
        first = [current - before, 0].max
        last = [current + after, session.items.size - 1].min
        (first..last).map do |i|
          WordSpan.new(text: session.items[i], role: role(i, current), errored: errored.fetch(i, []),
                       cursor: i == current ? session.char_index : nil)
        end
      end

      def role(index, current)
        if index < current then :done
        elsif index == current then :current
        elsif index <= current + NEXT_COUNT then :next
        else :upcoming
        end
      end

      private_class_method :role
    end
  end
end
