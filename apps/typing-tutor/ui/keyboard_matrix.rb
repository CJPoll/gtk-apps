# frozen_string_literal: true

module TypingTutor
  module UI
    # The split keyboard: two 3x5 grids of KeyCaps with a gap between the
    # halves. The caps are built once and re-rendered from each
    # KeyboardView, so a key press only toggles CSS classes.
    class KeyboardMatrix < Gtk::Box
      ROWS = 3
      COLUMNS = 5
      HALF_GAP = 64

      def initialize
        super(:horizontal, HALF_GAP)
        add_css_class('tt-matrix')
        self.halign = :center
        self.valign = :end
        self.vexpand = false
        @caps = %w[left right].to_h do |half|
          grid = Gtk::Grid.new
          grid.row_spacing = 6
          grid.column_spacing = 6
          caps = Array.new(ROWS) do |r|
            Array.new(COLUMNS) do |c|
              cap = KeyCap.new
              grid.attach(cap, c, r, 1, 1)
              cap
            end
          end
          append(grid)
          [half, caps]
        end
      end

      # view: Domain::KeyboardView.build output (rows in display order).
      def render(view)
        view.each do |half, rows|
          rows.each_with_index do |row, r|
            row.each_with_index { |cap, c| @caps.fetch(half)[r][c].render(cap) }
          end
        end
      end
    end
  end
end
