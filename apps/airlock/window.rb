# frozen_string_literal: true

module Airlock
  class Window < Gtk::Window
    DEFAULT_WIDTH = 520
    DEFAULT_HEIGHT = 640

    def initialize(application:)
      super()
      set_application(application)
      set_title('Airlock')
      set_default_size(DEFAULT_WIDTH, DEFAULT_HEIGHT)

      setup_ui
    end

    private

    def setup_ui
      root = Gtk::Box.new(:vertical, 12)
      root.add_css_class('airlock-root')
      root.append(placeholder)

      set_child(root)
    end

    # Replaced by the wifi and interface panels in the UI tasks; the shell
    # ships bootable so the boot path can be exercised on its own.
    def placeholder
      label = Gtk::Label.new('Airlock')
      label.add_css_class('section-heading')
      label.halign = :start
      label
    end
  end
end
