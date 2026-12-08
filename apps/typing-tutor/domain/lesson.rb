# frozen_string_literal: true

module TypingTutor
  module Domain
    # One lesson as the app uses it. Build only from a hash that
    # LessonValidator passed; from_h does not re-check.
    Lesson = Struct.new(:id, :order, :layout, :title, :goal, :unlocks, :available,
                        :focus_keys, :focus_fingers, :min_accuracy, :min_wpm, :exercises,
                        keyword_init: true) do
      def self.from_h(hash)
        new(
          id: hash['id'], order: hash['order'], layout: hash['layout'],
          title: hash['title'], goal: hash['goal'],
          unlocks: hash['unlocks'].freeze, available: hash['available'].freeze,
          focus_keys: hash.dig('focus', 'keys').freeze,
          focus_fingers: hash.dig('focus', 'fingers').freeze,
          min_accuracy: hash.dig('pass', 'min_accuracy').to_f,
          min_wpm: hash.dig('pass', 'min_wpm').to_f,
          exercises: hash['exercises'].map { |e| Exercise.from_h(e) }.freeze
        )
      end

      # Whether a finished run's scores clear this lesson's bar.
      def passed_by?(accuracy:, wpm:) = accuracy >= min_accuracy && wpm >= min_wpm
    end
  end
end
