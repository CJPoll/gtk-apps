# frozen_string_literal: true

require 'test_helper'
require_relative '../support/fixtures'

# Every adapter is a fake: no file, clock or GTK. Keycodes are the
# qwerty-positions keymap's; on layout 02 the home row is
#   left  o a e i u  (38 39 40 41 42)
#   right v t s n r  (43 44 45 46 47)
class TypingTutorTutorTest < Minitest::Test
  include TypingTutorFixtures

  KeyEvent = TypingTutor::Domain::KeyEvent
  Corrupt = TypingTutor::Adapters::ProgressStore::Corrupt
  APP = '/app'
  CODES = { 'o' => 38, 'a' => 39, 'e' => 40, 'i' => 41, 'u' => 42,
            'v' => 43, 't' => 44, 's' => 45, 'n' => 46, 'r' => 47 }.freeze
  SPACE = 65

  class FakeYaml
    def initialize(files) = @files = files

    def read(path) = @files.fetch(path) { raise TypingTutor::Adapters::YamlFiles::Error, "#{path}: file not found" }
  end

  class FakeLessonFiles
    def initialize(by_layout) = @by_layout = by_layout
    def read_all(layout_id) = @by_layout.fetch(layout_id, [])
  end

  class FakeStore
    attr_reader :saves

    def initialize(data: nil, corrupt: false)
      @data = data
      @corrupt = corrupt
      @saves = []
    end

    def path = '/state/typing-tutor/progress.json'

    def load
      raise Corrupt, "#{path}: not valid JSON" if @corrupt

      @data
    end

    def save(hash) = @saves << hash
  end

  class FakeSettings
    attr_reader :saves

    def initialize(data: nil, corrupt: false, fail_save: false)
      @data = data
      @corrupt = corrupt
      @fail_save = fail_save
      @saves = []
    end

    def path = '/state/typing-tutor/settings.json'

    def load
      raise Corrupt, "#{path}: not valid JSON" if @corrupt

      @data
    end

    def save(hash)
      raise Errno::EACCES, path if @fail_save

      @saves << hash
    end
  end

  class FakeClock
    attr_accessor :now

    def initialize = @now = 0.0
  end

  def lesson_one(overrides = {})
    lesson_hash({ 'exercises' => [{ 'kind' => 'word', 'items' => %w[sit], 'sample' => 1, 'repeat' => 1 }] }
                .merge(overrides))
  end

  def lesson_two
    lesson_hash('id' => '02-bottom-index', 'order' => 2, 'title' => 'Bottom index',
                'unlocks' => %w[h d], 'available' => HOME + %w[h d],
                'focus' => { 'keys' => %w[h d], 'fingers' => %w[left-index right-index] },
                'exercises' => [{ 'kind' => 'word', 'items' => %w[had], 'sample' => 1 }])
  end

  def tutor(lessons: [lesson_one, lesson_two], store: FakeStore.new, settings: FakeSettings.new,
            input_mode: :physical, files: {})
    @clock = FakeClock.new
    @store = store
    yaml = FakeYaml.new({ "#{APP}/layouts/02-alternation.yaml" => layout_hash,
                          "#{APP}/keymaps/qwerty-positions.yaml" => keymap_hash }.merge(files))
    TypingTutor::Managers::Tutor.new(
      layout_id: '02-alternation', keymap_id: 'qwerty-positions', input_mode: input_mode,
      yaml: yaml, lesson_files: FakeLessonFiles.new({ '02-alternation' => lessons }),
      progress_store: store, settings_store: settings, clock: @clock, rng: Random.new(1), app_root: APP
    )
  end

  def down(tutor, letter_or_code)
    code = letter_or_code.is_a?(Integer) ? letter_or_code : CODES.fetch(letter_or_code)
    special = code == SPACE ? :space : nil
    tutor.key_down(KeyEvent.new(keycode: code, char: nil, special: special, ctrl: false, alt: false))
  end

  def up(tutor, letter)
    tutor.key_up(KeyEvent.new(keycode: CODES.fetch(letter), char: nil, special: nil, ctrl: false, alt: false))
  end

  def tap(tutor, letter)
    snap = down(tutor, letter)
    up(tutor, letter)
    snap
  end

  def special(tutor, name, code)
    tutor.key_down(KeyEvent.new(keycode: code, char: nil, special: name, ctrl: false, alt: false))
  end

  def lit(snapshot) = snapshot.keyboard.values.flatten.select(&:pressed).map(&:letter)

  def started(**opts)
    t = tutor(**opts)
    t.start
    t.choose('01-home-row')
    t
  end

  # --- start ---------------------------------------------------------------

  def test_start_lists_lessons_with_statuses
    snap = tutor.start

    assert_equal :lessons, snap.screen
    assert_equal %i[untaken untaken], snap.lessons.map(&:state)
    assert_nil snap.message
  end

  def test_a_missing_lesson_dir_is_an_error_not_an_empty_list
    snap = tutor(lessons: []).start

    assert_equal :error, snap.screen
    assert_includes snap.message, 'bin/typing-tutor-lessons --layout 02-alternation'
  end

  def test_invalid_lessons_are_shown_not_loaded
    bad = lesson_one('exercises' => [{ 'kind' => 'word', 'items' => %w[sit zap] }])

    snap = tutor(lessons: [bad]).start

    assert_equal :error, snap.screen
    assert_includes snap.message, '"zap" uses locked keys: z p'
  end

  def test_a_bad_keymap_is_an_error_naming_the_keymap
    snap = tutor(files: { "#{APP}/keymaps/qwerty-positions.yaml" => keymap_hash.merge('schema_version' => 3) }).start

    assert_equal :error, snap.screen
    assert_includes snap.message, 'keymaps/qwerty-positions.yaml'
  end

  def test_a_missing_layout_is_an_error_naming_the_file
    t = TypingTutor::Managers::Tutor.new(
      layout_id: '09-nope', keymap_id: 'qwerty-positions', input_mode: :physical,
      yaml: FakeYaml.new({}), lesson_files: FakeLessonFiles.new({}), progress_store: FakeStore.new, settings_store: FakeSettings.new,
      clock: FakeClock.new, rng: Random.new(1), app_root: APP
    )

    snap = t.start

    assert_equal :error, snap.screen
    assert_includes snap.message, 'layouts/09-nope.yaml'
  end

  def test_corrupt_progress_shows_a_banner_and_disables_saving
    t = tutor(store: FakeStore.new(corrupt: true))

    snap = t.start
    assert_equal :lessons, snap.screen
    assert_includes snap.message, 'not saved'

    t.choose('01-home-row')
    %w[s i t].each { |c| tap(t, c) }
    assert_empty @store.saves
  end

  def test_stored_progress_restores_statuses
    data = TypingTutor::Domain::Progress.empty
                                        .record('02-alternation', '01-home-row',
                                                TypingTutor::Domain::Scoring::Result.new(wpm: 30.0, accuracy: 1.0, passed: true))
                                        .to_h

    assert_equal %i[passed untaken], tutor(store: FakeStore.new(data: data)).start.lessons.map(&:state)
  end

  # --- choose --------------------------------------------------------------

  def test_choosing_an_open_lesson_starts_a_run
    t = tutor
    t.start

    snap = t.choose('01-home-row')

    assert_equal :drill, snap.screen
    assert_equal '01-home-row', snap.lesson.id
    assert_equal :current, snap.spans.first.role
    assert_equal 'sit', snap.spans.first.text
    assert_nil snap.result
  end

  def test_any_lesson_can_be_chosen_whatever_the_progress
    t = tutor
    t.start

    snap = t.choose('02-bottom-index')

    assert_equal :drill, snap.screen
    assert_equal '02-bottom-index', snap.lesson.id
  end

  def test_an_unknown_lesson_id_is_refused
    t = tutor
    t.start

    snap = t.choose('99-nope')

    assert_equal :lessons, snap.screen
    assert_includes snap.message, '99-nope'
  end

  # --- keys ----------------------------------------------------------------

  def test_a_correct_key_advances_and_lights_the_key
    snap = down(started, 's')

    assert_equal 1, snap.spans.first.cursor
    assert_equal ['s'], lit(snap)
  end

  def test_key_up_unlights
    t = started
    down(t, 's')

    assert_empty lit(up(t, 's'))
  end

  def test_a_repeated_press_does_not_type
    t = started
    down(t, 's')
    snap = down(t, 's')

    assert_equal 1, snap.stats.typed
    assert_equal 0, snap.stats.errors
  end

  def test_a_wrong_key_marks_an_error
    snap = down(started, 'o')

    assert_equal 1, snap.stats.errors
    assert_equal [0], snap.spans.first.errored
    assert_equal 0, snap.spans.first.cursor
  end

  def test_finishing_scores_records_and_saves_once
    t = started
    @clock.now = 0.0
    tap(t, 's')
    @clock.now = 0.3
    tap(t, 'i')
    @clock.now = 0.6
    snap = tap(t, 't')

    assert_equal :drill, snap.screen
    assert snap.result.passed
    assert_in_delta 60.0, snap.result.wpm, 1e-9
    assert_equal 1, @store.saves.size
    lessons = @store.saves.first.dig('layouts', '02-alternation', 'lessons')
    assert_equal true, lessons.dig('01-home-row', 'passed')
    assert_equal %i[passed untaken], snap.lessons.map(&:state)
  end

  def test_a_failing_run_saves_and_marks_the_lesson_attempted
    t = started
    tap(t, 's')
    3.times { tap(t, 'o') }
    tap(t, 'i')
    snap = tap(t, 't')

    refute snap.result.passed
    assert_equal 1, @store.saves.size
    assert_equal %i[attempted untaken], snap.lessons.map(&:state)
  end

  def test_escape_aborts_without_saving
    t = started
    tap(t, 's')

    snap = special(t, :escape, 9)

    assert_equal :lessons, snap.screen
    assert_empty @store.saves
  end

  def test_release_all_clears_lit_keys
    t = started
    down(t, 's')
    down(t, 'o')

    assert_empty lit(t.release_all)
  end

  def test_keysym_mode_uses_the_os_letter
    t = started(input_mode: :keysym)

    snap = t.key_down(KeyEvent.new(keycode: 39, char: 's', special: nil, ctrl: false, alt: false))

    assert_equal 1, snap.spans.first.cursor
    assert_equal ['s'], lit(snap)
  end

  def test_live_stats_come_from_the_clock
    t = started
    @clock.now = 0.0
    tap(t, 's')
    tap(t, 'i')
    @clock.now = 6.0

    assert_in_delta 4.0, t.snapshot.stats.wpm
  end

  # --- result screen -------------------------------------------------------

  def test_return_after_a_pass_goes_to_the_next_lesson
    t = started
    @clock.now = 0.0
    %w[s i].each { |c| tap(t, c) }
    @clock.now = 0.6
    tap(t, 't')

    snap = special(t, :return, 36)

    assert_equal :drill, snap.screen
    assert_equal '02-bottom-index', snap.lesson.id
    assert_nil snap.result
  end

  def test_retry_starts_the_same_lesson_again
    t = started
    %w[s i t].each { |c| tap(t, c) }

    snap = t.retry_lesson

    assert_equal '01-home-row', snap.lesson.id
    assert_nil snap.result
    assert_equal 0, snap.stats.typed
  end

  def test_next_goes_to_the_following_lesson_even_if_this_one_was_not_passed
    t = started
    tap(t, 's')
    3.times { tap(t, 'o') }
    %w[i t].each { |c| tap(t, c) }

    snap = t.next_lesson

    assert_equal :drill, snap.screen
    assert_equal '02-bottom-index', snap.lesson.id
  end

  def test_next_after_the_last_lesson_returns_to_the_list
    t = tutor
    t.start
    t.choose('02-bottom-index')

    assert_equal :lessons, t.next_lesson.screen
  end

  def test_a_failed_save_is_reported_not_raised
    store = FakeStore.new
    def store.save(_hash) = raise(Errno::EACCES, '/state/typing-tutor/progress.json')
    t = started(store: store)

    snap = %w[s i t].map { |c| tap(t, c) }.last

    assert snap.result
    assert_includes snap.message, 'could not save progress'
  end

  # --- text size -----------------------------------------------------------

  def test_the_text_size_starts_at_the_default
    assert_equal 100, tutor.start.font_scale.percent
  end

  def test_zoom_in_and_out_step_the_size_and_save_each_change
    settings = FakeSettings.new
    t = tutor(settings: settings)
    t.start
    assert_equal 110, t.zoom_in.font_scale.percent
    assert_equal 100, t.zoom_out.font_scale.percent
    assert_equal [110, 100], settings.saves.map { |h| h['font_percent'] }
  end

  def test_zoom_reset_returns_to_the_default
    t = tutor
    t.start
    t.zoom_in
    t.zoom_in
    assert_equal 100, t.zoom_reset.font_scale.percent
  end

  def test_zoom_at_the_limit_changes_nothing_and_saves_nothing
    settings = FakeSettings.new(data: { 'schema_version' => 1, 'font_percent' => TypingTutor::Domain::FontScale::MAX })
    t = tutor(settings: settings)
    t.start
    assert_equal TypingTutor::Domain::FontScale::MAX, t.zoom_in.font_scale.percent
    assert_empty settings.saves
  end

  def test_a_saved_size_is_restored_on_start
    settings = FakeSettings.new(data: { 'schema_version' => 1, 'font_percent' => 130 })
    assert_equal 130, tutor(settings: settings).start.font_scale.percent
  end

  def test_a_corrupt_settings_file_gives_the_default_a_banner_and_no_saving
    settings = FakeSettings.new(corrupt: true)
    t = tutor(settings: settings)
    snap = t.start
    assert_equal 100, snap.font_scale.percent
    assert_match(/Text size not saved this session.*settings\.json/, snap.message)
    t.zoom_in
    assert_empty settings.saves
  end

  def test_an_invalid_settings_value_gives_the_default_and_a_banner
    settings = FakeSettings.new(data: { 'schema_version' => 1, 'font_percent' => 'big' })
    snap = tutor(settings: settings).start
    assert_equal 100, snap.font_scale.percent
    assert_match(/Text size not saved/, snap.message)
  end

  def test_a_failed_save_still_applies_the_size_and_says_so
    t = tutor(settings: FakeSettings.new(fail_save: true))
    t.start
    snap = t.zoom_in
    assert_equal 110, snap.font_scale.percent
    assert_match(/text size was not kept/, snap.message)
  end

  def test_zooming_mid_run_keeps_the_run_and_its_typing
    t = started
    before = t.snapshot.stats.typed
    snap = t.zoom_in
    assert_equal :drill, snap.screen
    assert_equal before, snap.stats.typed
    assert_equal before + 1, tap(t, 's').stats.typed
  end
end
