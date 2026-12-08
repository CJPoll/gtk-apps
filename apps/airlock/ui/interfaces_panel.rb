# frozen_string_literal: true

module Airlock
  module UI
    # The kernel's side of the story: every real interface on the machine,
    # wired and wireless, with the toggle that takes it up or down.
    #
    # Like every other panel here it holds no manager — it renders the links
    # it is handed and reports which one was toggled.
    class InterfacesPanel < Gtk::Box
      LIST_HEIGHT = 120

      def initialize(on_toggle:)
        super(:vertical, 8)
        add_css_class('interfaces-panel')

        @on_toggle = on_toggle
        build
      end

      def render(links)
        @list.remove_all
        links.each { |link| @list.append(UI::LinkRow.new(link, on_toggle: @on_toggle)) }
      end

      private

      def build
        heading = Gtk::Label.new('Interfaces')
        heading.halign = :start
        heading.add_css_class('section-heading')

        @list = Gtk::ListBox.new
        @list.selection_mode = :none
        @list.set_placeholder(placeholder)

        scrolled = Gtk::ScrolledWindow.new
        scrolled.set_policy(:never, :automatic)
        scrolled.set_min_content_height(LIST_HEIGHT)
        scrolled.child = @list

        append(heading)
        append(scrolled)
      end

      def placeholder
        label = Gtk::Label.new('No interfaces')
        label.add_css_class('list-placeholder')
        label
      end
    end
  end
end
