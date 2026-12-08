# frozen_string_literal: true

module TypingTutor
  module Domain
    # One run's items from a lesson: per exercise, in lesson order, `sample`
    # items drawn with the injected rng, each typed `repeat` times in a row.
    module Drill
      module_function

      def build(lesson, rng:)
        lesson.exercises.flat_map do |ex|
          ex.items.sample(ex.sample, random: rng).flat_map { |item| [item] * ex.repeat }
        end
      end
    end
  end
end
