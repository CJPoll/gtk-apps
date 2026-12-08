# frozen_string_literal: true

module Network
  # A network configured in wpa_supplicant, as listed by LIST_NETWORKS.
  # `flags` holds the bare markers from that listing ("CURRENT", "DISABLED",
  # "TEMP-DISABLED"); `priority` is enriched separately via GET_NETWORK.
  KnownNetwork = Struct.new(
    :id,
    :ssid,
    :flags,
    :priority,
    keyword_init: true
  ) do
    # Struct readers are defined on the class itself, so an override reads
    # the member through #[] rather than super.
    def flags
      self[:flags] || []
    end

    def current?
      flags.include?('CURRENT')
    end

    # Explicitly disabled by us, as opposed to the daemon's temporary
    # back-off after an auth failure.
    def disabled?
      flags.include?('DISABLED')
    end

    def temp_disabled?
      flags.include?('TEMP-DISABLED')
    end
  end
end
