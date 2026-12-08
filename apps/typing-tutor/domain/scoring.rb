# frozen_string_literal: true

module TypingTutor
  module Domain
    # WPM and accuracy. WPM = (correct characters / 5) per minute, spaces
    # counted, timed from the first keystroke. Accuracy = right keystrokes /
    # all keystrokes. Pure: the current time is an argument.
    module Scoring
      Result = Struct.new(:wpm, :accuracy, :errors, :most_missed, :passed, keyword_init: true)
      Live = Struct.new(:wpm, :accuracy, :errors, :typed, :total, keyword_init: true)

      module_function

      def wpm(correct_chars:, seconds:)
        return 0.0 unless seconds.positive?

        (correct_chars / 5.0) / (seconds / 60.0)
      end

      def accuracy(keystrokes:, errors:)
        return 1.0 if keystrokes.zero?

        (keystrokes - errors).to_f / keystrokes
      end

      # The top 3 missed characters by count, ties broken by the character.
      def most_missed(missed)
        missed.sort_by { |char, count| [-count, char] }.first(3)
      end

      def result(session, lesson)
        wpm = wpm(correct_chars: session.typed_chars, seconds: session.finished_at - session.started_at)
        accuracy = accuracy(keystrokes: session.keystrokes, errors: session.errors)
        Result.new(wpm: wpm, accuracy: accuracy, errors: session.errors, most_missed: most_missed(session.missed),
                   passed: lesson.passed_by?(accuracy: accuracy, wpm: wpm))
      end

      # Stats during a run, from the characters typed so far.
      def live(session, now:)
        seconds = session.started_at ? (session.finished_at || now) - session.started_at : 0
        Live.new(wpm: wpm(correct_chars: session.typed_chars, seconds: seconds),
                 accuracy: accuracy(keystrokes: session.keystrokes, errors: session.errors),
                 errors: session.errors, typed: session.typed_chars, total: session.target.length)
      end
    end
  end
end
