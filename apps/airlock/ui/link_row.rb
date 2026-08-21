# frozen_string_literal: true

module Airlock
  module UI
    # One kernel interface: what it is, whether it carries a link, what
    # address it holds, and whether the machine's traffic currently leaves
    # through it.
    #
    # The button says what the click will do, not what the state is — "Down"
    # on an interface that is up. Whether that needs a password is the
    # adapter's problem; the row only reports the interface and the direction.
    class LinkRow < Gtk::ListBoxRow
      ICONS = { wifi: '󰖩', ethernet: '󰈀' }.freeze
      UNKNOWN_ICON = '󰛳'
      NO_ADDRESS = 'no address'

      attr_reader :link

      def initialize(link, on_toggle:)
        super()
        @link = link
        @on_toggle = on_toggle

        build
      end

      private

      def build
        box = Gtk::Box.new(:horizontal, 8)
        box.add_css_class('link-row')

        box.append(icon)
        box.append(text)
        box.append(UI::Badge.new('default route', 'badge-current')) if @link.default_route?
        box.append(toggle_button)

        self.child = box
      end

      def icon
        label = Gtk::Label.new(ICONS.fetch(@link.kind, UNKNOWN_ICON))
        label.valign = :center
        label.add_css_class('link-icon')
        label
      end

      def text
        box = Gtk::Box.new(:vertical, 2)
        box.hexpand = true

        name = Gtk::Label.new(@link.name)
        name.halign = :start
        name.add_css_class('link-name')

        detail = Gtk::Label.new(detail_text)
        detail.halign = :start
        detail.add_css_class('link-detail')

        box.append(name)
        box.append(detail)
        box
      end

      # operstate is the kernel's own word ('up', 'down', 'unknown',
      # 'dormant'); it is short and exact, so it goes through as it is.
      def detail_text
        [@link.operstate, @link.ipv4 || NO_ADDRESS].compact.join(' · ')
      end

      # No pending state on purpose: `ip link set` is idempotent, so a second
      # click while the first is still waiting on the password dialog asks for
      # the state it is already asking for. A button that disabled itself
      # would have to be re-enabled by a refresh that a failed toggle never
      # produces.
      def toggle_button
        button = Gtk::Button.new(label: @link.up? ? 'Down' : 'Up')
        button.valign = :center
        button.add_css_class('link-toggle')
        button.tooltip_text = "Bring #{@link.name} #{@link.up? ? 'down' : 'up'} (needs your password)"
        button.signal_connect('clicked') { @on_toggle.call(@link.name, !@link.up?) }
        button
      end
    end
  end
end
