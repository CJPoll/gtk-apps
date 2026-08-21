# frozen_string_literal: true

module Airlock
  module UI
    # The current association, at a glance: signal glyph, SSID, and the
    # details worth a second line. A Network::WifiStatus already knows how to
    # describe itself — this only arranges what it answers.
    class StatusHeader < Gtk::Box
      DISCONNECTED = 'Not connected'
      NO_INTERFACE = 'No wifi interface'

      def initialize
        super(:horizontal, 12)
        add_css_class('status-header')

        @icon = Gtk::Label.new(Network::Signal.icon(:none))
        @icon.add_css_class('status-icon')

        @ssid = Gtk::Label.new(DISCONNECTED)
        @ssid.halign = :start
        @ssid.ellipsize = :end
        @ssid.add_css_class('status-ssid')

        @detail = Gtk::Label.new(nil)
        @detail.halign = :start
        @detail.add_css_class('status-detail')

        text = Gtk::Box.new(:vertical, 2)
        text.hexpand = true
        text.append(@ssid)
        text.append(@detail)

        append(@icon)
        append(text)
      end

      # `status` is nil when the daemon could not be reached at all; the
      # manager has already reported why through the error banner.
      def render(status)
        @status = status
        refresh
      end

      # The address is the kernel's news, not wpa_supplicant's — it arrives
      # from the links poll, seconds after the association it belongs to, so
      # it is held rather than passed in with the status.
      def render_address(ipv4)
        return if ipv4 == @ipv4

        @ipv4 = ipv4
        refresh
      end

      private

      def refresh
        if @status.nil?
          render_text(Network::Signal.icon(:none), NO_INTERFACE, nil)
        elsif @status.connected?
          render_text(@status.icon, @status.ssid.to_s, connected_detail(@status))
        else
          render_text(Network::Signal.icon(:none), DISCONNECTED, humanize(@status.wpa_state))
        end
      end

      def render_text(icon, ssid, detail)
        @icon.text = icon
        @ssid.text = ssid
        @detail.text = detail.to_s
      end

      def connected_detail(status)
        percent = status.percent
        [percent && "#{percent}%", status.band, status.key_mgmt, @ipv4].compact.join(' · ')
      end

      # wpa_supplicant states are SHOUTED_CONSTANTS; the header is prose.
      def humanize(state)
        return nil if state.nil?

        state.tr('_', ' ').downcase.capitalize
      end
    end
  end
end
