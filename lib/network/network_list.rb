# frozen_string_literal: true

module Network
  # LIST_NETWORKS output → KnownNetwork structs.
  #
  #   network id / ssid / bssid / flags
  #   5	KGB Surveillance Van	any	[CURRENT]
  #
  # Priority is absent from this listing; the manager enriches each entry with
  # `GET_NETWORK <id> priority` because that is a side effect, not parsing.
  module NetworkList
    COLUMNS = 4
    HEADER_PREFIX = 'network id'
    FLAG = /\[([^\]]+)\]/.freeze

    module_function

    # Listing order is preserved — it is wpa_supplicant's own network-id order
    # and the tiebreak for equal priorities.
    def parse(text)
      return [] unless text

      text.to_s.each_line.filter_map do |line|
        columns = split_row(line)
        next unless columns

        build(columns)
      end
    end

    def split_row(line)
      stripped = line.chomp
      return if stripped.strip.empty?
      return if stripped.start_with?(HEADER_PREFIX)

      columns = stripped.split("\t", COLUMNS)
      columns if columns.length == COLUMNS
    end

    def build(columns)
      id, ssid, _bssid, flags = columns
      return unless id.match?(/\A\d+\z/)

      KnownNetwork.new(
        id: Integer(id, 10),
        ssid: Ssid.decode(ssid),
        flags: flags.to_s.scan(FLAG).flatten,
        priority: nil
      )
    end
  end
end
