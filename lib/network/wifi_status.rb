# frozen_string_literal: true

module Network
  # The supplicant's view of the current association: STATUS merged with the
  # RSSI from SIGNAL_POLL.
  WifiStatus = Struct.new(
    :wpa_state,
    :ssid,
    :bssid,
    :freq_mhz,
    :key_mgmt,
    :signal_dbm,
    keyword_init: true
  ) do
    # wpa_supplicant reports COMPLETED once the four-way handshake is done;
    # every other state is some stage of not-yet-connected.
    def connected?
      wpa_state == 'COMPLETED'
    end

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
      Frequency.band(freq_mhz)
    end
  end
end
