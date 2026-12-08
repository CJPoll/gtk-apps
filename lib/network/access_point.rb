# frozen_string_literal: true

module Network
  # One SSID as seen in a scan. `flags` is the raw scan-result flag string the
  # security symbol was derived from, kept for display and diagnostics.
  AccessPoint = Struct.new(
    :bssid,
    :ssid,
    :frequency_mhz,
    :signal_dbm,
    :flags,
    :security,
    :known,
    keyword_init: true
  ) do
    def percent
      Signal.percent(signal_dbm)
    end

    def quality
      Signal.quality(percent)
    end

    def icon
      Signal.icon(quality)
    end

    def band
      Frequency.band(frequency_mhz)
    end

    # Whether wpa_supplicant already has a configured network for this SSID.
    def known?
      !!known
    end

    def requires_credentials?
      Security.requires_credentials?(security)
    end
  end
end
