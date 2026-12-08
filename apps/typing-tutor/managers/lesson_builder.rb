# frozen_string_literal: true

module TypingTutor
  module Managers
    # Generates and writes one layout's lesson series: reads the layout, plan
    # and corpus through adapters, runs the pure generator (which validates
    # its own output), and writes the files. Collaborators are injected so a
    # test can replace every one of them with a fake.
    class LessonBuilder
      Outcome = Struct.new(:paths, :report, keyword_init: true)

      def initialize(yaml:, corpus_files:, lesson_files:, generator: Domain::LessonGenerator)
        @yaml = yaml
        @corpus_files = corpus_files
        @lesson_files = lesson_files
        @generator = generator
      end

      # Raises Domain::Layout::Invalid, Domain::Corpus::Invalid,
      # Domain::LessonGenerator::Error or Adapters::YamlFiles::Error, before
      # anything is written: a failed build leaves the old lessons in place.
      def build(layout_path:, plan_path:)
        layout = Domain::Layout.build(@yaml.read(layout_path))
        result = @generator.generate(layout: layout, corpus: @corpus_files.load, plan: @yaml.read(plan_path))
        Outcome.new(paths: @lesson_files.write_all(layout.id, result.lessons), report: result.report)
      end
    end
  end
end
