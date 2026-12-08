# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

class TypingTutorSettingsStoreTest < Minitest::Test
  Store = TypingTutor::Adapters::SettingsStore

  def test_default_path_is_settings_json_beside_progress_under_xdg_state
    assert_equal '/x/typing-tutor/settings.json', Store.default_path('XDG_STATE_HOME' => '/x')
    assert_equal '/h/.local/state/typing-tutor/settings.json', Store.default_path('HOME' => '/h')
  end

  def test_missing_file_loads_nil_and_a_save_round_trips
    Dir.mktmpdir do |dir|
      store = Store.new(File.join(dir, 'typing-tutor', 'settings.json'))
      assert_nil store.load
      store.save('schema_version' => 1, 'font_percent' => 120)
      assert_equal({ 'schema_version' => 1, 'font_percent' => 120 }, store.load)
    end
  end

  def test_invalid_json_raises_corrupt_naming_the_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, 'settings.json')
      File.write(path, '{nope')
      error = assert_raises(TypingTutor::Adapters::ProgressStore::Corrupt) { Store.new(path).load }
      assert_includes error.message, path
    end
  end
end
