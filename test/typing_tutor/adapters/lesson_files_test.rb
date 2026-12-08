# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'yaml'

# The generated-lesson directory adapter, against a real temp dir. The
# round-trip test is the property `bin/typing-tutor-lessons --check` relies on:
# what write_all dumps, read_all must return unchanged.
class TypingTutorLessonFilesTest < Minitest::Test
  Files = TypingTutor::Adapters::LessonFiles
  APP = File.expand_path('../../../apps/typing-tutor', __dir__)

  def lesson(id, extra = {})
    { 'id' => id, 'title' => id }.merge(extra)
  end

  def test_write_all_removes_stale_yaml_files_and_keeps_other_files
    Dir.mktmpdir do |root|
      files = Files.new(root)
      files.write_all('lay', [lesson('01-a'), lesson('02-stale')])
      File.write(File.join(root, 'lay', 'notes.txt'), 'keep')

      paths = files.write_all('lay', [lesson('01-a')])

      assert_equal [File.join(root, 'lay', '01-a.yaml')], paths
      assert_equal ['01-a.yaml', 'notes.txt'], Dir.children(File.join(root, 'lay')).sort
    end
  end

  def test_read_all_orders_by_file_name_not_write_order
    Dir.mktmpdir do |root|
      files = Files.new(root)
      files.write_all('lay', [lesson('10-j'), lesson('02-b'), lesson('01-a')])

      assert_equal %w[01-a 02-b 10-j], files.read_all('lay').map { |l| l['id'] }
    end
  end

  def test_read_all_of_a_missing_layout_is_empty
    Dir.mktmpdir { |root| assert_empty Files.new(root).read_all('nope') }
  end

  def test_round_trip_preserves_awkward_scalars
    lessons = [lesson('01-a', 'items' => %w[n on 08-top-index yes], 'min_wpm' => 20.0, 'min_accuracy' => 95,
                              'available' => %w[a b])]
    Dir.mktmpdir do |root|
      files = Files.new(root)
      files.write_all('lay', lessons)

      assert_equal lessons, files.read_all('lay')
    end
  end

  def test_a_fresh_generation_survives_write_and_read_unchanged
    yaml = TypingTutor::Adapters::YamlFiles
    layout = TypingTutor::Domain::Layout.build(yaml.read(File.join(APP, 'layouts', '02-alternation.yaml')))
    corpus = TypingTutor::Adapters::CorpusFiles.new(File.join(APP, 'data', 'corpus')).load
    result = TypingTutor::Domain::LessonGenerator.generate(layout: layout, corpus: corpus,
                                                           plan: yaml.read(File.join(APP, 'data', 'lesson-plan.yaml')))
    Dir.mktmpdir do |root|
      files = Files.new(root)
      files.write_all(layout.id, result.lessons)

      assert_equal result.lessons, files.read_all(layout.id)
    end
  end
end
