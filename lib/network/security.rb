# frozen_string_literal: true

module Network
  # Classifies a scan result's flag string (`[WPA2-PSK-CCMP][ESS]`) into the
  # kind of credential exchange a connection would need.
  #
  # WEP-only networks carry no WPA/RSN flag and therefore classify as :open.
  # Airlock does not support WEP; such a connection simply fails to associate.
  module Security
    # What the badge beside an SSID says about the credentials a connection
    # needs. A security kind with no entry gets no badge rather than one
    # reading "unknown".
    LABELS = {
      psk: 'WPA',
      eap: '802.1X',
      open: 'Open',
      owe: 'OWE'
    }.freeze

    module_function

    # EAP outranks PSK: an AP advertising both is an enterprise network whose
    # PSK offer belongs to a guest SSID we cannot distinguish from here.
    def classify(flags)
      text = flags.to_s.upcase

      return :eap if text.include?('EAP')
      return :psk if text.include?('PSK') || text.include?('SAE')
      return :owe if text.include?('OWE')

      :open
    end

    # Whether connecting prompts the user for anything. OWE encrypts without
    # credentials, so it joins as silently as an open network.
    def requires_credentials?(security)
      %i[psk eap].include?(security)
    end

    def label(security)
      LABELS[security]
    end
  end
end
