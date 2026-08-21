# frozen_string_literal: true

module Airlock
  module UI
    # Where anything the daemon refused ends up. Managers report failures
    # instead of raising, so the window has a message and nowhere else to put
    # it; a banner keeps it visible without stealing focus the way a dialog
    # would.
    class ErrorBanner < Gtk::Box
      def initialize
        super(:horizontal, 8)
        add_css_class('error-banner')

        @message = Gtk::Label.new(nil)
        @message.halign = :start
        @message.xalign = 0
        @message.wrap = true
        @message.hexpand = true
        @message.add_css_class('error-message')

        dismiss = Gtk::Button.new(label: '✕')
        dismiss.add_css_class('banner-dismiss')
        dismiss.tooltip_text = 'Dismiss'
        dismiss.signal_connect('clicked') { clear }

        append(@message)
        append(dismiss)
        self.visible = false
      end

      def report(text)
        return if text.nil? || text.empty?

        @message.text = text
        self.visible = true
      end

      def clear
        @message.text = ''
        self.visible = false
      end
    end
  end
end
