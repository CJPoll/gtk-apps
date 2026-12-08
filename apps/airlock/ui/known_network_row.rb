# frozen_string_literal: true

module Airlock
  module UI
    # One configured network, in auto-join order. The arrows say "move me";
    # what a move does to wpa_supplicant's priorities is the manager's
    # business, so the row reports the direction and nothing more.
    class KnownNetworkRow < Gtk::ListBoxRow
      attr_reader :known_network

      def initialize(known_network, first:, last:, on_move:, on_forget:)
        super()
        @known_network = known_network
        @first = first
        @last = last
        @on_move = on_move
        @on_forget = on_forget

        build
      end

      private

      def build
        box = Gtk::Box.new(:horizontal, 8)
        box.add_css_class('known-row')

        box.append(text)
        badges.each { |badge| box.append(badge) }
        box.append(move_button('󰁝', :up, 'Prefer this network', disabled: @first))
        box.append(move_button('󰁅', :down, 'Prefer other networks first', disabled: @last))
        box.append(forget_button)

        self.child = box
      end

      def text
        ssid = Gtk::Label.new(@known_network.ssid)
        ssid.halign = :start
        ssid.hexpand = true
        ssid.ellipsize = :end
        ssid.add_css_class('known-ssid')
        ssid
      end

      def badges
        return [UI::Badge.new('connected', 'badge-current')] if @known_network.current?
        return [UI::Badge.new('disabled', 'badge-disabled')] if @known_network.disabled?
        # The daemon's own back-off after a rejected passphrase; it clears on
        # its own, so the row says why rather than offering a fix.
        return [UI::Badge.new('auth failed', 'badge-failed')] if @known_network.temp_disabled?

        []
      end

      def move_button(glyph, direction, tooltip, disabled:)
        button = Gtk::Button.new(label: glyph)
        button.valign = :center
        button.tooltip_text = tooltip
        button.add_css_class('move-button')
        button.sensitive = !disabled
        button.signal_connect('clicked') { @on_move.call(@known_network.id, direction) }
        button
      end

      def forget_button
        button = Gtk::Button.new(label: 'Forget')
        button.valign = :center
        button.tooltip_text = 'Remove this network and its credentials'
        button.add_css_class('forget-button')
        button.signal_connect('clicked') { @on_forget.call(@known_network.id) }
        button
      end
    end
  end
end
