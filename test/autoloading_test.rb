# frozen_string_literal: true

require 'test_helper'

# Guards the Zeitwerk roots wired up in test_helper. A misconfigured root
# surfaces here as one clear failure instead of NameErrors scattered across
# every domain test.
class AutoloadingTest < Minitest::Test
  def test_shared_lib_constants_autoload_at_the_top_level
    assert_kind_of Module, Network
  end

  def test_app_roots_are_registered_under_their_namespaces
    roots = TEST_LOADER.dirs(namespaces: true)

    assert_equal Airlock, roots[app_dir('airlock')]
    assert_equal Portland, roots[app_dir('portland')]
    assert_equal HyprManager, roots[app_dir('hypr-manager')]
    assert_equal Bar, roots[app_dir('bar')]
    assert_equal TypingTutor, roots[app_dir('typing-tutor')]
  end

  private

  def app_dir(name)
    File.expand_path("../apps/#{name}", __dir__)
  end
end
