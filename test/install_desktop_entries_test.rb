# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'
require 'open3'
require 'fileutils'

# bin/install-desktop-entries renders desktop/*.desktop into an applications
# dir. Every test installs into a temp dir (--dest), never the real one.
class InstallDesktopEntriesTest < Minitest::Test
  ROOT = File.expand_path('..', __dir__)
  SCRIPT = File.join(ROOT, 'bin', 'install-desktop-entries')
  NAMES = %w[typing-tutor portland hypr-manager airlock].freeze
  REQUIRED = %w[Type Name Comment Exec Icon Terminal Categories].freeze

  def run_script(*args)
    Open3.capture3(SCRIPT, *args)
  end

  def with_dest
    Dir.mktmpdir('apps') { |d| yield d }
  end

  def entry(dir, name)
    File.readlines(File.join(dir, "#{name}.desktop"), chomp: true)
         .grep(/\A[A-Za-z-]+=/).to_h { |l| l.split('=', 2) }
  end

  def test_source_entries_exist_with_placeholder
    NAMES.each do |n|
      text = File.read(File.join(ROOT, 'desktop', "#{n}.desktop"))
      assert_includes text, 'Exec=@WIDGETS_ROOT@/bin/', n
    end
  end

  def test_install_renders_absolute_existing_exec_and_required_keys
    with_dest do |d|
      _o, e, st = run_script('--dest', d)
      assert st.success?, e
      NAMES.each do |n|
        kv = entry(d, n)
        REQUIRED.each { |k| refute_nil kv[k], "#{n} lacks #{k}" }
        assert_equal 'Application', kv['Type']
        assert_equal 'false', kv['Terminal']
        assert kv['Exec'].start_with?('/'), "#{n} Exec not absolute"
        assert File.executable?(kv['Exec']), "#{n} Exec target missing: #{kv['Exec']}"
        assert_equal File.join(ROOT, 'bin', n), kv['Exec']
        refute_includes File.read(File.join(d, "#{n}.desktop")), '@WIDGETS_ROOT@'
      end
    end
  end

  def test_install_is_idempotent
    with_dest do |d|
      run_script('--dest', d)
      before = NAMES.to_h { |n| [n, File.mtime(File.join(d, "#{n}.desktop"))] }
      _o, _e, st = run_script('--dest', d)
      assert st.success?
      NAMES.each { |n| assert_equal before[n], File.mtime(File.join(d, "#{n}.desktop")) }
    end
  end

  def test_check_reports_missing_then_clean_then_stale
    with_dest do |d|
      out, _e, st = run_script('--check', '--dest', d)
      assert_equal 1, st.exitstatus
      NAMES.each { |n| assert_match(/missing.*#{n}/, out) }

      run_script('--dest', d)
      _out, _e, st = run_script('--check', '--dest', d)
      assert_equal 0, st.exitstatus

      File.write(File.join(d, 'portland.desktop'), "[Desktop Entry]\nExec=/old\n")
      FileUtils.rm(File.join(d, 'hypr-manager.desktop'))
      out, _e, st = run_script('--check', '--dest', d)
      assert_equal 1, st.exitstatus
      assert_match(/stale.*portland/, out)
      assert_match(/missing.*hypr-manager/, out)
      refute_match(/typing-tutor/, out)
    end
  end

  def test_check_writes_nothing
    with_dest do |d|
      run_script('--check', '--dest', d)
      assert_empty Dir.children(d)
    end
  end

  def test_uninstall_removes_only_own_files
    with_dest do |d|
      run_script('--dest', d)
      other = File.join(d, 'other.desktop')
      File.write(other, "[Desktop Entry]\n")
      _o, e, st = run_script('--uninstall', '--dest', d)
      assert st.success?, e
      NAMES.each { |n| refute File.exist?(File.join(d, "#{n}.desktop")) }
      assert File.exist?(other)
      _o, _e, st = run_script('--uninstall', '--dest', d)
      assert st.success?, 'uninstall twice is fine'
    end
  end

  def test_help_exits_zero_on_stdout_and_writes_nothing
    with_dest do |d|
      out, _e, st = run_script('--help', '--dest', d)
      assert st.success?
      assert_match(/install-desktop-entries/, out)
      assert_empty Dir.children(d)
    end
  end

  def test_rendered_entries_validate
    skip 'desktop-file-validate not installed' unless system('which desktop-file-validate >/dev/null 2>&1')
    with_dest do |d|
      run_script('--dest', d)
      NAMES.each do |n|
        out, st = Open3.capture2e('desktop-file-validate', File.join(d, "#{n}.desktop"))
        assert st.success?, out
      end
    end
  end
end
