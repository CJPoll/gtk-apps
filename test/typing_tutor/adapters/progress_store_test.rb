# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

# Runs against a real temporary directory; the path is injected, so no ENV
# and no real state directory is touched.
class TypingTutorProgressStoreTest < Minitest::Test
  ProgressStore = TypingTutor::Adapters::ProgressStore

  def setup
    @dir = Dir.mktmpdir('typing-tutor-test')
    @path = File.join(@dir, 'state', 'typing-tutor', 'progress.json')
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def test_no_file_yet_loads_nil
    assert_nil ProgressStore.new(@path).load
  end

  def test_save_then_load_round_trips_with_mode_0600
    data = { 'schema_version' => 1, 'layouts' => { '02-alternation' => { 'lessons' => {} } } }
    store = ProgressStore.new(@path)

    store.save(data)

    assert_equal data, store.load
    assert_equal 0o600, File.stat(@path).mode & 0o777
  end

  def test_atomic_write_leaves_no_temp_file
    store = ProgressStore.new(@path)
    store.save({ 'a' => 1 })
    store.save({ 'a' => 2 })

    assert_equal ['progress.json'], Dir.children(File.dirname(@path))
  end

  def test_corrupt_json_raises_naming_the_path
    FileUtils.mkdir_p(File.dirname(@path))
    File.write(@path, '{nope')

    error = assert_raises(ProgressStore::Corrupt) { ProgressStore.new(@path).load }
    assert_includes error.message, @path
  end

  def test_default_path_follows_xdg_state_home
    assert_equal '/x/state/typing-tutor/progress.json',
                 ProgressStore.default_path({ 'XDG_STATE_HOME' => '/x/state', 'HOME' => '/home/u' })
    assert_equal '/home/u/.local/state/typing-tutor/progress.json',
                 ProgressStore.default_path({ 'HOME' => '/home/u' })
    assert_equal '/home/u/.local/state/typing-tutor/progress.json',
                 ProgressStore.default_path({ 'XDG_STATE_HOME' => '', 'HOME' => '/home/u' })
  end
end
