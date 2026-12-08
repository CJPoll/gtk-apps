# frozen_string_literal: true

module TypingTutor
  module UI
    # One key of the matrix: its letter (blank on a spare key), lit while
    # held (pressed), dimmed when the lesson has not unlocked it (locked),
    # outlined when it is new in the lesson (focus).
    class KeyCap < Gtk::Box
      STATES = %i[spare pressed locked focus].freeze

      # A fixed square (min-width/height in CSS, scaled by UI::FontCss): no
      # child sets vexpand, which would propagate up and stretch the whole
      # matrix into the page's free height.
      def initialize
        super(:horizontal, 0)
        add_css_class('tt-keycap')
        self.vexpand = false
        @label = Gtk::Label.new('')
        @label.hexpand = true
        @label.halign = :center
        @label.valign = :center
        append(@label)
      end

      # cap: Domain::KeyboardView::KeyCap
      def render(cap)
        @label.text = cap.letter.to_s
        STATES.each do |state|
          cap[state] ? add_css_class(state.to_s) : remove_css_class(state.to_s)
        end
      end
    end
  end
end
