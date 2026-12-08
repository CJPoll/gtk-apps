# frozen_string_literal: true

module TypingTutor
  module Domain
    # Each lesson's status and best scores, per layout. Immutable: record
    # returns a new Progress. Every lesson can be chosen at any time; a lesson
    # is :passed once a run met its bar (set once, never unset), :attempted
    # when it has runs but no pass, else :untaken. Records for a lesson id no
    # longer in the series are kept (to_h) but ignored.
    #
    # Stored form (ProgressStore writes it as JSON):
    #   {"schema_version" => 1, "layouts" => {"02-alternation" => {"lessons" => {
    #     "01-home-row" => {"passed" => true, "runs" => 5, "best_wpm" => 23.4, "best_accuracy" => 0.97}}}}}
    class Progress
      class Invalid < StandardError; end

      LessonStatus = Struct.new(:id, :order, :title, :state, :runs, :best_wpm, :best_accuracy, keyword_init: true)

      SCHEMA_VERSION = 1

      def self.empty = new({})

      def self.from_h(hash)
        unless hash.is_a?(Hash) && hash['schema_version'] == SCHEMA_VERSION && hash['layouts'].is_a?(Hash)
          raise Invalid, "progress must be a mapping with schema_version #{SCHEMA_VERSION} and layouts"
        end

        new(hash['layouts'])
      end

      def initialize(layouts)
        @layouts = Marshal.load(Marshal.dump(layouts)).freeze
      end

      def to_h = { 'schema_version' => SCHEMA_VERSION, 'layouts' => Marshal.load(Marshal.dump(@layouts)) }

      # result: anything with wpm, accuracy and passed (Scoring::Result).
      def record(layout_id, lesson_id, result)
        layouts = Marshal.load(Marshal.dump(@layouts))
        lessons = ((layouts[layout_id] ||= {})['lessons'] ||= {})
        old = lessons.fetch(lesson_id, {})
        lessons[lesson_id] = {
          'passed' => old['passed'] == true || result.passed == true,
          'runs' => old.fetch('runs', 0) + 1,
          'best_wpm' => [old['best_wpm'], result.wpm].compact.max,
          'best_accuracy' => [old['best_accuracy'], result.accuracy].compact.max
        }
        self.class.new(layouts)
      end

      # One LessonStatus per lesson, state :passed, :attempted or :untaken.
      def statuses(layout_id, lessons)
        records = @layouts.dig(layout_id, 'lessons') || {}
        lessons.sort_by(&:order).map do |lesson|
          rec = records.fetch(lesson.id, {})
          runs = rec.fetch('runs', 0)
          state = if rec['passed'] == true then :passed
                  elsif runs.positive? then :attempted
                  else :untaken
                  end
          LessonStatus.new(id: lesson.id, order: lesson.order, title: lesson.title, state: state,
                           runs: runs, best_wpm: rec['best_wpm'], best_accuracy: rec['best_accuracy'])
        end
      end
    end
  end
end
