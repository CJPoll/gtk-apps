# frozen_string_literal: true

module Airlock
  module UI
    # Asks for the credentials a network needs: a passphrase for WPA-PSK, an
    # identity and password for PEAP/MSCHAPv2. Open and OWE networks never
    # get here — the window connects to those directly.
    #
    # Nothing is stored: the answer goes to the block and the dialog is
    # destroyed. What the user typed exists only for as long as the manager
    # needs to hand it to wpa_supplicant.
    class ConnectDialog < Gtk::Dialog
      # WPA-PSK passphrases are 8–63 characters. Refusing a shorter one here
      # turns a confusing "wpa_supplicant rejected set psk" into a button that
      # is simply not clickable yet.
      MIN_PASSPHRASE = 8

      def initialize(parent:, ssid:, security:, error: nil)
        super(title: "Connect to #{ssid}", parent: parent, flags: :modal,
              buttons: [['Cancel', :cancel], ['Connect', :ok]])
        set_default_size(420, -1)
        set_default_response(Gtk::ResponseType::OK)

        @security = security
        build(ssid, error)
        refresh_sensitivity
      end

      # Presents the dialog and yields exactly once: the credentials hash, or
      # nil if the user cancelled. GTK4 has no blocking Dialog#run, so
      # everything that follows an answer lives in the block.
      def ask(&block)
        signal_connect('response') do |_dialog, response|
          credentials = collect
          destroy
          block.call(response == Gtk::ResponseType::OK ? credentials : nil)
        end
        present
        @password.grab_focus
      end

      private

      def eap?
        @security == :eap
      end

      def collect
        return { identity: @identity.text, password: @password.text } if eap?

        { passphrase: @password.text }
      end

      def build(ssid, error)
        content_area.spacing = 8
        content_area.margin_top = 12
        content_area.margin_bottom = 12
        content_area.margin_start = 12
        content_area.margin_end = 12

        content_area.append(error_label(error)) if error
        content_area.append(prompt_label(ssid))
        content_area.append(identity_field) if eap?
        content_area.append(password_field)
      end

      def error_label(error)
        label = Gtk::Label.new(error)
        label.halign = :start
        label.wrap = true
        label.add_css_class('dialog-error')
        label
      end

      def prompt_label(ssid)
        text = eap? ? "#{ssid} requires an enterprise account." : "#{ssid} requires a password."
        label = Gtk::Label.new(text)
        label.halign = :start
        label.wrap = true
        label
      end

      def identity_field
        @identity = Gtk::Entry.new
        @identity.placeholder_text = 'Username'
        @identity.activates_default = true
        @identity.signal_connect('changed') { refresh_sensitivity }
        @identity
      end

      def password_field
        @password = Gtk::PasswordEntry.new
        @password.placeholder_text = 'Password'
        # The peek icon is the reveal toggle; the entry is masked until then.
        @password.show_peek_icon = true
        @password.signal_connect('changed') { refresh_sensitivity }
        # Enter must honour the same completeness rule as the Connect button.
        @password.signal_connect('activate') { response(Gtk::ResponseType::OK) if complete? }
        @password
      end

      def refresh_sensitivity
        button = get_widget_for_response(Gtk::ResponseType::OK)
        button.sensitive = complete?
      end

      def complete?
        return false if @password.text.length < minimum_length
        return false if eap? && @identity.text.empty?

        true
      end

      # An enterprise password has no length rule we can rely on; a PSK does.
      def minimum_length
        eap? ? 1 : MIN_PASSPHRASE
      end
    end
  end
end
