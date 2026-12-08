# frozen_string_literal: true

module TypingTutor
  module Adapters
    # The real clock for scoring: monotonic seconds, so a wall-clock change
    # mid-run cannot skew WPM. Tests pass a fake with the same #now.
    class MonotonicClock
      def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
