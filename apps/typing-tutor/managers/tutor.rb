# frozen_string_literal: true

module TypingTutor
  module Managers
    # The typing tutor's use cases: the lesson list (statuses, unlocks) and a
    # run (keys in, session, scoring, progress saved). Every outer effect is
    # injected: yaml (reads data files), lesson_files, progress_store, settings_store, clock
    # and rng, so a test fakes each one. Every method returns a
    # Domain::Snapshot for the window to render.
    #
    # Load failures never look like "no lessons": a bad layout, keymap or
    # lesson set gives screen :error with a message naming the file and the
    # fix. A corrupt progress file gives a banner and disables saving, so it
    # is never overwritten with empty progress.
    class Tutor
      def initialize(layout_id:, keymap_id:, input_mode:, yaml:, lesson_files:, progress_store:,
                     settings_store:, clock:, rng:, app_root:)
        @layout_id = layout_id
        @keymap_id = keymap_id
        @input_mode = input_mode
        @yaml = yaml
        @lesson_files = lesson_files
        @store = progress_store
        @settings = settings_store
        @font_scale = Domain::FontScale.default
        @clock = clock
        @rng = rng
        @app_root = app_root
        @keys = Domain::KeyboardState.new
        @screen = :lessons
      end

      def start
        @layout = load_layout
        @keymap = load_keymap
        @lessons = load_lessons
        @progress = load_progress
        load_font_scale
        @screen = :lessons
        snapshot
      rescue LoadFailure => e
        @screen = :error
        @message = e.message
        snapshot
      end

      # Refuses a locked or unknown lesson here, not only in the list UI.
      def choose(lesson_id)
        return snapshot if @screen == :error

        lesson = @lessons.find { |l| l.id == lesson_id }
        return to_lessons("No lesson #{lesson_id} in layout #{@layout_id}.") unless lesson

        unless @progress.unlocked?(@layout_id, @lessons, lesson_id)
          before = @lessons.select { |l| l.order < lesson.order }.max_by(&:order)
          return to_lessons("#{lesson.title} is locked: pass #{before.id} (#{before.title}) first.")
        end

        begin_run(lesson)
      end

      def key_down(event)
        return snapshot unless @screen == :drill

        action = Domain::KeyInput.translate(event, mode: @input_mode, layout: @layout, keymap: @keymap)
        return snapshot if @keys.press(event.keycode, action.position) == :repeat

        case action.kind
        when :abort then abort
        when :confirm then confirm
        when :type then type(action.char)
        else snapshot
        end
      end

      def key_up(event)
        @keys.release(event.keycode)
        snapshot
      end

      # The window lost focus: a key released elsewhere never sends key-up.
      def release_all
        @keys.clear
        snapshot
      end

      # Text size. Each returns a Snapshot carrying the new size; a change is
      # saved, and a save that fails is said aloud (the size still applies).
      def zoom_in = change_font_scale(@font_scale.zoom_in)
      def zoom_out = change_font_scale(@font_scale.zoom_out)
      def zoom_reset = change_font_scale(@font_scale.reset)

      # Back to the list; an unfinished run is discarded, never saved.
      def abort
        to_lessons(nil)
      end

      def retry_lesson
        return snapshot unless @lesson

        begin_run(@lesson)
      end

      def next_lesson
        following = @lesson && @lessons.find { |l| l.order == @lesson.order + 1 }
        return to_lessons(nil) unless following && @progress.unlocked?(@layout_id, @lessons, following.id)

        begin_run(following)
      end

      # Running state for the window; live stats read clock.now.
      def snapshot
        return Domain::Snapshot.new(screen: :error, message: @message, font_scale: @font_scale) if @screen == :error

        Domain::Snapshot.new(
          screen: @screen,
          lessons: @progress.statuses(@layout_id, @lessons),
          lesson: @screen == :drill ? @lesson : nil,
          spans: @session && Domain::TextSpans.window(@session),
          keyboard: Domain::KeyboardView.build(layout: @layout, lesson: @screen == :drill ? @lesson : nil,
                                               pressed: @keys.pressed_positions),
          stats: @session && Domain::Scoring.live(@session, now: @clock.now),
          result: @result,
          message: @message || @banner,
          font_scale: @font_scale
        )
      end

      def running? = @screen == :drill && @session && !@session.finished?

      private

      class LoadFailure < StandardError; end

      def begin_run(lesson)
        @lesson = lesson
        @session = Domain::Session.new(Domain::Drill.build(lesson, rng: @rng))
        @result = nil
        @message = nil
        @screen = :drill
        snapshot
      end

      def to_lessons(message)
        @session = nil
        @result = nil
        @message = message
        @screen = :lessons
        snapshot
      end

      def change_font_scale(scale)
        return snapshot if scale == @font_scale

        @font_scale = scale
        save_font_scale
        snapshot
      end

      def save_font_scale
        return unless @saving_font

        @settings.save(@font_scale.to_h)
      rescue SystemCallError => e
        @message = "Your text size was not kept: could not save settings (#{e.message})."
      end

      def confirm
        return snapshot unless @result

        @result.passed ? next_lesson : retry_lesson
      end

      def type(char)
        return snapshot if @session.nil? || @session.finished?

        @session.type(char, at: @clock.now)
        finish if @session.finished?
        snapshot
      end

      def finish
        @result = Domain::Scoring.result(@session, @lesson)
        @progress = @progress.record(@layout_id, @lesson.id, @result)
        save
      end

      def save
        return unless @saving

        @store.save(@progress.to_h)
      rescue SystemCallError => e
        @message = "Your score was not kept: could not save progress (#{e.message})."
      end

      # --- loading ---------------------------------------------------------

      def data_path(dir, id) = File.join(@app_root, dir, "#{id}.yaml")

      def load_layout
        path = data_path('layouts', @layout_id)
        Domain::Layout.build(@yaml.read(path))
      rescue Adapters::YamlFiles::Error, Domain::Layout::Invalid => e
        raise LoadFailure, "Layout #{path}: #{e.message}"
      end

      def load_keymap
        path = data_path('keymaps', @keymap_id)
        Domain::Keymap.build(@yaml.read(path))
      rescue Adapters::YamlFiles::Error, Domain::Keymap::Invalid => e
        raise LoadFailure, "Keymap #{path}: #{e.message}"
      end

      def load_lessons
        hashes = @lesson_files.read_all(@layout_id)
        if hashes.empty?
          raise LoadFailure, "No lessons for layout #{@layout_id}: run bin/typing-tutor-lessons --layout #{@layout_id}"
        end

        errors = Domain::LessonValidator.series_errors(hashes, layout: @layout)
        unless errors.empty?
          raise LoadFailure, "The lessons for layout #{@layout_id} are invalid:\n#{errors.first(10).join("\n")}\n" \
                             "Fix: run bin/typing-tutor-lessons --layout #{@layout_id}"
        end

        hashes.map { |h| Domain::Lesson.from_h(h) }.sort_by(&:order)
      rescue Adapters::YamlFiles::Error => e
        raise LoadFailure, "Lessons for layout #{@layout_id}: #{e.message}"
      end

      # A bad settings file never blocks the tutor: default size, a banner,
      # and no saving, so the file is never overwritten with a default.
      def load_font_scale
        @saving_font = true
        stored = @settings.load
        @font_scale = stored ? Domain::FontScale.from_h(stored) : Domain::FontScale.default
      rescue Adapters::ProgressStore::Corrupt, Domain::FontScale::Invalid => e
        @saving_font = false
        @font_scale = Domain::FontScale.default
        @banner = [@banner, "Text size not saved this session: #{e.message}. Fix: move #{@settings.path} aside and restart."]
                  .compact.join(' ')
      end

      def load_progress
        @saving = true
        stored = @store.load
        stored ? Domain::Progress.from_h(stored) : Domain::Progress.empty
      rescue Adapters::ProgressStore::Corrupt, Domain::Progress::Invalid => e
        @saving = false
        @banner = "Progress not saved this session: #{e.message}. Fix: move #{@store.path} aside and restart."
        Domain::Progress.empty
      end
    end
  end
end
