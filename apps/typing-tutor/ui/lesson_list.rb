# frozen_string_literal: true

module TypingTutor
  module UI
    # The lesson picker. Locked rows are visible but insensitive; passed rows
    # show their best WPM and accuracy. Choosing a row calls on_choose(id);
    # the manager still enforces the unlock.
    class LessonList < Gtk::ScrolledWindow
      STATE_TEXT = { passed: 'passed', open: 'open', locked: 'locked' }.freeze

      def initialize(on_choose:)
        super()
        @on_choose = on_choose
        @ids = []
        set_policy(:never, :automatic)
        self.vexpand = true
        @list = Gtk::ListBox.new
        @list.add_css_class('tt-lessons')
        @list.selection_mode = :single
        @list.signal_connect('row-activated') { |_, row| @on_choose.call(@ids[row.index]) }
        self.child = @list
      end

      # statuses: Array<Domain::Progress::LessonStatus>
      def render(statuses)
        @list.remove(@list.first_child) while @list.first_child
        @ids = statuses.map(&:id)
        rows = statuses.map { |status| build_row(status) }
        rows.each { |row| @list.append(row) }
        return if rows.empty?

        # The frontier: the newest open lesson, else the first.
        @list.select_row(rows[statuses.rindex { |s| s.state == :open } || 0])
      end

      def focus_selected
        @list.selected_row&.grab_focus
      end

      private

      def build_row(status)
        row = Gtk::ListBoxRow.new
        row.sensitive = status.state != :locked
        box = Gtk::Box.new(:horizontal, 12)
        title = Gtk::Label.new(format('%<order>02d  %<title>s', order: status.order, title: status.title))
        title.add_css_class('tt-lesson-title')
        title.halign = :start
        title.hexpand = true
        title.ellipsize = :end
        box.append(title)
        state = Gtk::Label.new(state_text(status))
        state.add_css_class('tt-lesson-state')
        state.add_css_class(status.state.to_s)
        box.append(state)
        row.child = box
        row
      end

      def state_text(status)
        text = STATE_TEXT.fetch(status.state)
        return text unless status.best_wpm

        format('%<text>s · best %<wpm>.0f wpm · %<acc>.0f%% · %<runs>d runs',
               text: text, wpm: status.best_wpm, acc: status.best_accuracy * 100, runs: status.runs)
      end
    end
  end
end
