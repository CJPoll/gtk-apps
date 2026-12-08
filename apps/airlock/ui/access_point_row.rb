# frozen_string_literal: true

module Airlock
  module UI
    # One SSID from the scan table. The row states what it is and offers the
    # one action it supports; deciding whether that means a password prompt,
    # a saved network, or an immediate join belongs to the window.
    class AccessPointRow < Gtk::ListBoxRow
      attr_reader :access_point

      def initialize(access_point, on_connect:)
        super()
        @access_point = access_point
        @on_connect = on_connect

        build
      end

      private

      def build
        box = Gtk::Box.new(:horizontal, 12)
        box.add_css_class('ap-row')

        box.append(signal_icon)
        box.append(text)
        box.append(UI::Badge.new('saved', 'badge-saved')) if @access_point.known?
        box.append(connect_button)

        self.child = box
      end

      def signal_icon
        icon = Gtk::Label.new(@access_point.icon)
        icon.add_css_class('signal-icon')
        icon.tooltip_text = "#{@access_point.signal_dbm} dBm"
        icon
      end

      def text
        box = Gtk::Box.new(:vertical, 2)
        box.hexpand = true

        ssid = Gtk::Label.new(@access_point.ssid)
        ssid.halign = :start
        ssid.ellipsize = :end
        ssid.add_css_class('ap-ssid')

        detail = Gtk::Label.new(detail_text)
        detail.halign = :start
        detail.add_css_class('ap-detail')

        box.append(ssid)
        box.append(detail)
        box
      end

      def detail_text
        percent = @access_point.percent
        [percent && "#{percent}%",
         @access_point.band,
         Network::Security.label(@access_point.security)].compact.join(' · ')
      end

      def connect_button
        button = Gtk::Button.new(label: 'Connect')
        button.valign = :center
        button.add_css_class('connect-button')
        button.signal_connect('clicked') { @on_connect.call(@access_point) }
        button
      end
    end
  end
end
