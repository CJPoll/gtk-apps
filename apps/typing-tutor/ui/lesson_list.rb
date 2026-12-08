# frozen_string_literal: true

module TypingTutor
  module UI
    # The lesson picker. Every row can be chosen at any time; each shows its
    # status (passed, attempted, not yet taken) as a mark, a word and a
    # colour, and its best WPM and accuracy once it has runs. Choosing a row
    # calls on_choose(id).
    class LessonList < Gtk::ScrolledWindow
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

      # statuses: Array<Domain::Progress::LessonStatus>; current_id: the lesson
      # just left, which stays highlighted. Without one, the highlight starts
      # on the first lesson not yet passed (else the first).
      def render(statuses, current_id: nil)
        @list.remove(@list.first_child) while @list.first_child
        @ids = statuses.map(&:id)
        rows = statuses.map { |status| build_row(status) }
        rows.each { |row| @list.append(row) }
        return if rows.empty?

        index = statuses.index { |st| st.id == current_id } ||
                statuses.index { |st| st.state != :passed } || 0
        @list.select_row(rows[index])
      end

      def focus_selected
        @list.selected_row&.grab_focus
      end

      private

      def build_row(status)
        row = Gtk::ListBoxRow.new
        box = Gtk::Box.new(:horizontal, 12)
        title = Gtk::Label.new(format('%<order>02d  %<title>s', order: status.order, title: status.title))
        title.add_css_class('tt-lesson-title')
        title.halign = :start
        title.hexpand = true
        title.ellipsize = :end
        box.append(title)
        state = Gtk::Label.new(LessonStatusText.render(status))
        state.add_css_class('tt-lesson-state')
        state.add_css_class(status.state.to_s)
        box.append(state)
        row.child = box
        row
      end
    end
  end
end
