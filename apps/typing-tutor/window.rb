# frozen_string_literal: true

module TypingTutor
  # Framework: builds the Tutor with the real adapters, turns GTK key events
  # into plain Domain::KeyEvents, and maps each Snapshot onto the pages
  # (lessons, drill, error). No typing logic lives here.
  class Window < Gtk::Window
    include GtkKit::Timers

    APP_ROOT = __dir__
    TICK_MS = 250

    def initialize(application:, options:)
      super()
      set_application(application)
      set_title('Typing Tutor')
      set_default_size(1100, 820)
      add_css_class('typing-tutor')

      @tutor = Managers::Tutor.new(
        layout_id: options.fetch(:layout), keymap_id: options.fetch(:keymap), input_mode: options.fetch(:input),
        yaml: Adapters::YamlFiles, lesson_files: Adapters::LessonFiles.new(File.join(APP_ROOT, 'lessons')),
        progress_store: Adapters::ProgressStore.new(Adapters::ProgressStore.default_path(ENV)),
        settings_store: Adapters::SettingsStore.new(Adapters::SettingsStore.default_path(ENV)),
        clock: Adapters::MonotonicClock.new, rng: Random.new, app_root: APP_ROOT
      )

      @font_css = Gtk::CssProvider.new
      Gtk::StyleContext.add_provider_for_display(Gdk::Display.default, @font_css,
                                                 Gtk::StyleProvider::PRIORITY_USER + 1)
      build_header
      build_pages
      connect_keys
      signal_connect('notify::is-active') { render(@tutor.release_all) unless active? }
      every_ms(TICK_MS) { render(@tutor.snapshot) if @tutor.running? }
      render(@tutor.start)
    end

    private

    # --- text size ---------------------------------------------------------

    # A- / percent (click to reset) / A+ in the title bar. Not focusable, so
    # a click never moves focus and Space or Return still reach the lesson.
    def build_header
      bar = Gtk::HeaderBar.new
      @zoom_out = zoom_button('A-', 'Smaller text (Ctrl+-)') { render(@tutor.zoom_out) }
      @zoom_reset = zoom_button('100%', 'Reset text size (Ctrl+0)') { render(@tutor.zoom_reset) }
      @zoom_in = zoom_button('A+', 'Larger text (Ctrl+=)') { render(@tutor.zoom_in) }
      [@zoom_in, @zoom_reset, @zoom_out].each { |b| bar.pack_end(b) }
      set_titlebar(bar)
    end

    def zoom_button(text, tooltip, &action)
      b = Gtk::Button.new(label: text)
      b.focusable = false
      b.tooltip_text = tooltip
      b.signal_connect('clicked', &action)
      b
    end

    def apply_font_scale(scale)
      return if scale == @applied_scale

      @applied_scale = scale
      @font_css.load(data: UI::FontCss.build(scale))
      @zoom_reset.label = "#{scale.percent}%"
      @zoom_in.sensitive = !scale.at_max?
      @zoom_out.sensitive = !scale.at_min?
    end

    # --- pages -------------------------------------------------------------

    def build_pages
      @stack = Gtk::Stack.new
      @stack.transition_type = :crossfade
      @stack.add_named(build_lessons_page, 'lessons')
      @stack.add_named(build_drill_page, 'drill')
      @stack.add_named(build_error_page, 'error')
      set_child(@stack)
    end

    def build_lessons_page
      page = vbox(14)
      page.append(label('Typing Tutor', 'tt-heading'))
      page.append(label('Pick any lesson, in any order. Passed lessons are marked.', 'tt-subtle'))
      @lessons_message = label('', 'tt-message')
      @lessons_message.wrap = true
      page.append(@lessons_message)
      @lesson_list = UI::LessonList.new(on_choose: ->(id) { render(@tutor.choose(id)) })
      page.append(@lesson_list)
      page.append(label('Enter or double-click a lesson to start.', 'tt-hint'))
      page
    end

    def build_drill_page
      page = vbox(16)
      @drill_title = label('', 'tt-heading')
      @drill_goal = label('', 'tt-subtle')
      @drill_goal.wrap = true
      page.append(@drill_title)
      page.append(@drill_goal)
      @stats = UI::StatsBar.new
      page.append(@stats)
      @text_pane = UI::TextPane.new
      page.append(@text_pane)
      @drill_message = label('', 'tt-message')
      page.append(@drill_message)
      @result_panel = UI::ResultPanel.new(on_retry: -> { render(@tutor.retry_lesson) },
                                          on_next: -> { render(@tutor.next_lesson) },
                                          on_lessons: -> { render(@tutor.abort) })
      page.append(@result_panel)
      @matrix = UI::KeyboardMatrix.new
      @matrix.margin_top = 24
      page.append(@matrix)
      spacer = Gtk::Box.new(:vertical, 0)
      spacer.vexpand = true
      page.append(spacer)
      page.append(label('Esc: back to lessons. A wrong key turns red; the cursor waits for the right one.', 'tt-hint'))
      page
    end

    def build_error_page
      page = vbox(14)
      page.append(label('The typing tutor cannot start', 'tt-heading'))
      @error_text = label('', 'tt-error-text')
      @error_text.wrap = true
      @error_text.selectable = true
      page.append(@error_text)
      page
    end

    def vbox(spacing)
      box = Gtk::Box.new(:vertical, spacing)
      box.add_css_class('tt-root')
      box
    end

    def label(text, css_class)
      l = Gtk::Label.new(text)
      l.halign = :start
      l.xalign = 0
      l.add_css_class(css_class)
      l
    end

    # --- rendering ---------------------------------------------------------

    def render(snap)
      previous = @screen
      @screen = snap.screen
      apply_font_scale(snap.font_scale)
      case snap.screen
      when :error then render_error(snap)
      when :lessons then render_lessons(snap, entering: previous != :lessons)
      when :drill then render_drill(snap)
      end
    end

    def render_error(snap)
      @error_text.text = snap.message.to_s
      @stack.visible_child_name = 'error'
    end

    def render_lessons(snap, entering:)
      show_message(@lessons_message, snap.message)
      return unless entering

      @lesson_list.render(snap.lessons, current_id: @last_lesson_id)
      @stack.visible_child_name = 'lessons'
      @lesson_list.focus_selected
    end

    def render_drill(snap)
      @last_lesson_id = snap.lesson.id
      @drill_title.text = snap.lesson.title
      @drill_goal.text = snap.lesson.goal
      @stats.render(snap.stats)
      @text_pane.render(snap.spans)
      @matrix.render(snap.keyboard)
      show_message(@drill_message, snap.message)
      @result_panel.visible = !snap.result.nil?
      @result_panel.render(snap.result, snap.lesson) if snap.result
      @stack.visible_child_name = 'drill'
    end

    def show_message(widget, text)
      widget.text = text.to_s
      widget.visible = !text.nil?
    end

    # --- keys --------------------------------------------------------------

    # Capture phase on the window, so a focused button never eats Space or
    # Return during a run. Keys go to the tutor only on the drill page; the
    # lesson list keeps its own keyboard navigation.
    def connect_keys
      keys = Gtk::EventControllerKey.new
      keys.propagation_phase = :capture
      keys.signal_connect('key-pressed') do |_, keyval, keycode, state|
        zoom = UI::ZoomShortcuts.action(keyval, ctrl: state.control_mask?, alt: state.alt_mask?)
        if zoom
          render(@tutor.public_send(zoom))
          next true
        end
        next false unless @screen == :drill

        render(@tutor.key_down(key_event(keyval, keycode, state)))
        true
      end
      keys.signal_connect('key-released') do |_, keyval, keycode, state|
        next if UI::ZoomShortcuts.action(keyval, ctrl: state.control_mask?, alt: state.alt_mask?)

        snap = @tutor.key_up(key_event(keyval, keycode, state))
        render(snap) if @screen == :drill
      end
      add_controller(keys)
    end

    SPECIAL_KEYS = {
      Gdk::Keyval::KEY_space => :space,
      Gdk::Keyval::KEY_Escape => :escape,
      Gdk::Keyval::KEY_Return => :return,
      Gdk::Keyval::KEY_KP_Enter => :return
    }.freeze

    def key_event(keyval, keycode, state)
      char = Gdk::Keyval.to_unicode(keyval)
      char = char.positive? ? [char].pack('U').downcase : nil
      Domain::KeyEvent.new(keycode: keycode, char: char&.match?(/\A[a-z]\z/) ? char : nil,
                           special: SPECIAL_KEYS[keyval], ctrl: state.control_mask?, alt: state.alt_mask?)
    end
  end
end
