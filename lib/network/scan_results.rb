# frozen_string_literal: true

require 'set'

module Network
  # SCAN_RESULTS output → AccessPoint structs, one per SSID.
  #
  #   bssid / frequency / signal level / flags / ssid
  #   88:da:36:71:ee:de	5745	-66	[WPA2-PSK-CCMP][ESS]	KGB Surveillance Van
  #
  # Columns are tab-separated and the SSID comes last, printf-encoded — a
  # literal tab inside an SSID arrives as `\t`, so the split is unambiguous.
  module ScanResults
    COLUMNS = 5
    HEADER_PREFIX = 'bssid'

    module_function

    # `known_ssids` is any enumerable of SSIDs wpa_supplicant already has a
    # network for; matching is exact. Hidden networks (empty SSID) are
    # dropped: they cannot be joined without typing the name, which is out of
    # scope. Duplicates collapse to the strongest radio for the SSID, and the
    # list comes back strongest-first — the order the UI renders.
    def parse(text, known_ssids: [])
      known = known_ssids.to_a.to_set

      access_points = each_row(text).filter_map { |row| build(row, known) }
      strongest_per_ssid(access_points).sort_by { |point| -point.signal_dbm }
    end

    def each_row(text)
      return [].each unless text

      text.to_s.each_line.filter_map do |line|
        stripped = line.chomp
        next if stripped.strip.empty?
        next if stripped.start_with?(HEADER_PREFIX)

        columns = stripped.split("\t", COLUMNS)
        columns if columns.length == COLUMNS
      end.each
    end

    def build(columns, known_ssids)
      bssid, frequency, signal, flags, raw_ssid = columns
      ssid = Ssid.decode(raw_ssid)
      # An empty or NUL-bearing SSID is a hidden (cloaked) network: nothing
      # displayable, and a NUL makes GTK labels raise.
      return if ssid.empty? || ssid.include?("\0")
      return unless integer?(frequency) && integer?(signal)

      AccessPoint.new(
        bssid: bssid,
        ssid: ssid,
        frequency_mhz: Integer(frequency, 10),
        signal_dbm: Integer(signal, 10),
        flags: flags,
        security: Security.classify(flags),
        known: known_ssids.include?(ssid)
      )
    end

    def strongest_per_ssid(access_points)
      access_points
        .group_by(&:ssid)
        .values
        .map { |duplicates| duplicates.max_by(&:signal_dbm) }
    end

    def integer?(text)
      Integer(text, 10)
      true
    rescue ArgumentError, TypeError
      false
    end
  end
end
