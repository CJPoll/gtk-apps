# frozen_string_literal: true

module Airlock
  module UI
    # The small outlined labels that qualify a row: "saved", "connected",
    # "WPA". A function rather than a class — there is no state and no
    # behaviour, only a Gtk::Label with two css classes.
    module Badge
      module_function

      def new(text, variant)
        label = Gtk::Label.new(text)
        label.valign = :center
        label.add_css_class('badge')
        label.add_css_class(variant)
        label
      end
    end
  end
end
