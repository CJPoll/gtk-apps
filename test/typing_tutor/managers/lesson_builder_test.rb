# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

# Every adapter is a fake: no file is read or written.
class TypingTutorLessonBuilderTest < Minitest::Test
  include TypingTutorFixtures

  class FakeYaml
    def initialize(files) = @files = files

    def read(path) = @files.fetch(path) { raise TypingTutor::Adapters::YamlFiles::Error, "#{path}: file not found" }
  end

  class FakeCorpusFiles
    def initialize(corpus) = @corpus = corpus
    def load = @corpus
  end

  class FakeLessonFiles
    attr_reader :written

    def write_all(layout_id, lessons)
      @written = [layout_id, lessons]
      lessons.map { |l| "#{layout_id}/#{l['id']}.yaml" }
    end
  end

  PLAN = {
    'schema_version' => 1,
    'lessons' => [{ 'slug' => 'home-row', 'title' => 'Home', 'goal' => 'Home', 'unlock' => { 'rows' => ['home'] },
                    'pass' => { 'min_accuracy' => 0.9, 'min_wpm' => 10 },
                    'exercises' => [{ 'kind' => 'word', 'source' => 'words', 'min_items' => 1 }] }]
  }.freeze

  def builder(files, lesson_files = FakeLessonFiles.new)
    TypingTutor::Managers::LessonBuilder.new(yaml: FakeYaml.new(files), corpus_files: FakeCorpusFiles.new(corpus),
                                             lesson_files: lesson_files)
  end

  def test_builds_and_writes_the_series_for_the_layout
    sink = FakeLessonFiles.new

    outcome = builder({ 'layout.yaml' => layout_hash, 'plan.yaml' => PLAN }, sink)
              .build(layout_path: 'layout.yaml', plan_path: 'plan.yaml')

    assert_equal ['02-alternation/01-home-row.yaml'], outcome.paths
    assert_equal '02-alternation', sink.written[0]
    assert_equal ['01-home-row'], sink.written[1].map { |l| l['id'] }
    assert(outcome.report.first.start_with?('01-home-row: unlocks [o a e i u v t s n r]'))
  end

  def test_an_invalid_layout_raises_and_writes_nothing
    sink = FakeLessonFiles.new

    assert_raises(TypingTutor::Domain::Layout::Invalid) do
      builder({ 'layout.yaml' => layout_hash.merge('id' => nil), 'plan.yaml' => PLAN }, sink)
        .build(layout_path: 'layout.yaml', plan_path: 'plan.yaml')
    end
    assert_nil sink.written
  end

  def test_a_generation_error_writes_nothing
    sink = FakeLessonFiles.new
    thin = Marshal.load(Marshal.dump(PLAN))
    thin['lessons'][0]['exercises'][0]['min_items'] = 500

    assert_raises(TypingTutor::Domain::LessonGenerator::Error) do
      builder({ 'layout.yaml' => layout_hash, 'plan.yaml' => thin }, sink).build(layout_path: 'layout.yaml', plan_path: 'plan.yaml')
    end
    assert_nil sink.written
  end

  def test_a_missing_file_surfaces_the_adapter_error
    assert_raises(TypingTutor::Adapters::YamlFiles::Error) do
      builder({ 'plan.yaml' => PLAN }).build(layout_path: 'layout.yaml', plan_path: 'plan.yaml')
    end
  end
end
