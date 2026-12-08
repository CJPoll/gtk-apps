# frozen_string_literal: true

module Airlock
  module UI
    # The wifi half of the window: what we are connected to, what is in range,
    # and what wpa_supplicant already knows about.
    #
    # The panel renders what it is given and reports what was clicked. It
    # holds no manager and no adapter — every action is a callback the window
    # supplied, and every list arrives as domain objects.
    class WifiPanel < Gtk::Box
      KNOWN_LIST_HEIGHT = 150

      def initialize(on_refresh:, on_connect:, on_move:, on_forget:)
        super(:vertical, 12)
        add_css_class('wifi-panel')

        @on_refresh = on_refresh
        @on_connect = on_connect
        @on_move = on_move
        @on_forget = on_forget

        build
      end

      def render_status(status)
        @header.render(status)
      end

      # The address of the wifi interface, once the links poll has seen it.
      def render_address(ipv4)
        @header.render_address(ipv4)
      end

      # Scan results always arrive as the end of a scan, so this is also where
      # the spinner stops.
      def render_access_points(access_points)
        self.scanning = false
        @scan_list.remove_all
        access_points.each do |access_point|
          @scan_list.append(UI::AccessPointRow.new(access_point, on_connect: @on_connect))
        end
      end

      # `networks` is in auto-join order, most preferred first — which is what
      # makes the first row's "up" and the last row's "down" meaningless.
      def render_known_networks(networks)
        @known_list.remove_all
        last = networks.length - 1
        networks.each_with_index do |network, index|
          @known_list.append(
            UI::KnownNetworkRow.new(network, first: index.zero?, last: index == last,
                                             on_move: @on_move, on_forget: @on_forget)
          )
        end
      end

      def scanning=(flag)
        @spinner.visible = flag
        flag ? @spinner.start : @spinner.stop
        @refresh_button.sensitive = !flag
      end

      private

      def build
        @header = UI::StatusHeader.new
        append(@header)

        append(scan_section_heading)
        append(scan_list)
        append(known_section_heading)
        append(known_list)
      end

      def scan_section_heading
        box = Gtk::Box.new(:horizontal, 8)

        heading = Gtk::Label.new('Networks in range')
        heading.halign = :start
        heading.hexpand = true
        heading.add_css_class('section-heading')

        @spinner = Gtk::Spinner.new
        @spinner.valign = :center
        @spinner.visible = false

        @refresh_button = Gtk::Button.new(label: '󰑐 Scan')
        @refresh_button.tooltip_text = 'Scan for networks now'
        @refresh_button.signal_connect('clicked') { @on_refresh.call }

        box.append(heading)
        box.append(@spinner)
        box.append(@refresh_button)
        box
      end

      def scan_list
        @scan_list = Gtk::ListBox.new
        @scan_list.selection_mode = :none
        @scan_list.set_placeholder(placeholder('Scanning…'))

        scrolled = Gtk::ScrolledWindow.new
        scrolled.set_policy(:never, :automatic)
        scrolled.child = @scan_list
        scrolled.vexpand = true
        scrolled
      end

      def known_section_heading
        heading = Gtk::Label.new('Saved networks')
        heading.halign = :start
        heading.add_css_class('section-heading')
        heading
      end

      def known_list
        @known_list = Gtk::ListBox.new
        @known_list.selection_mode = :none
        @known_list.set_placeholder(placeholder('No saved networks'))

        scrolled = Gtk::ScrolledWindow.new
        scrolled.set_policy(:never, :automatic)
        scrolled.set_min_content_height(KNOWN_LIST_HEIGHT)
        scrolled.child = @known_list
        scrolled
      end

      def placeholder(text)
        label = Gtk::Label.new(text)
        label.add_css_class('list-placeholder')
        label
      end
    end
  end
end
