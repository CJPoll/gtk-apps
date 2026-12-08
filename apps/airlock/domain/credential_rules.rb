# frozen_string_literal: true

module Airlock
  module Domain
    # When what the user typed is enough to submit. The connect dialog's
    # Connect button asks here; Enter activates that button, so it cannot
    # disagree.
    module CredentialRules
      # WPA-PSK passphrases are 8-63 characters. Refusing a shorter one up
      # front turns a confusing "wpa_supplicant rejected set psk" into a
      # button that is simply not clickable yet.
      MIN_PASSPHRASE = 8

      module_function

      # An enterprise password has no length rule we can rely on; a PSK does.
      def complete?(eap:, password:, identity: '')
        return false if password.to_s.length < minimum_length(eap)
        return false if eap && identity.to_s.empty?

        true
      end

      def minimum_length(eap)
        eap ? 1 : MIN_PASSPHRASE
      end
    end
  end
end
