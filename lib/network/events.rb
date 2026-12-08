# frozen_string_literal: true

module Network
  # Unsolicited control-socket lines → Event structs.
  #
  #   <3>CTRL-EVENT-CONNECTED - Connection to 88:da:… completed [id=5 id_str=]
  #   <3>CTRL-EVENT-SSID-TEMP-DISABLED id=1 ssid="Halda" … reason=WRONG_KEY
  #
  # Only the events airlock acts on get a type of their own. Everything else
  # is :unknown with its line preserved, so an unrecognized event can be
  # logged without being misinterpreted.
  module Events
    PREFIX = /\A<\d+>/.freeze
    IFNAME = /\AIFNAME=\S+\s+/.freeze
    NAME = /\ACTRL-EVENT-(\S+)/.freeze
    BSSID = /\b(\h{2}(?::\h{2}){5})\b/.freeze
    # Values are bare or double-quoted; a quoted SSID may contain spaces and
    # backslash escapes (an SSID with a quote arrives as \").
    PAIR = /(\w+)=(?:"((?:\\.|[^"\\])*)"|(\S*))/.freeze

    TYPES = {
      'SCAN-RESULTS' => :scan_results,
      'CONNECTED' => :connected,
      'DISCONNECTED' => :disconnected
    }.freeze

    AUTH_FAILURE_REASON = 'WRONG_KEY'

    module_function

    # Returns nil for a blank line so a drained socket buffer can be mapped
    # straight through without producing phantom events.
    def parse(line)
      raw = line.to_s.strip
      return if raw.empty?

      message = strip_prefixes(raw)
      payload = pairs(message).merge(raw: raw)

      Event.new(type: classify(message, payload), payload: payload)
    end

    def strip_prefixes(raw)
      raw.sub(PREFIX, '').sub(IFNAME, '')
    end

    def classify(message, payload)
      name = message[NAME, 1]
      return :unknown unless name

      return temp_disabled_type(payload) if name == 'SSID-TEMP-DISABLED'

      TYPES.fetch(name, :unknown)
    end

    # A temporary disable is only interesting when it means the passphrase was
    # rejected; the daemon backs off for other reasons on its own.
    def temp_disabled_type(payload)
      payload[:reason] == AUTH_FAILURE_REASON ? :auth_failure : :unknown
    end

    # CONNECTED spells its BSSID into prose ("Connection to <bssid>
    # completed") while DISCONNECTED gives it as a pair, so it is picked up
    # positionally either way.
    def pairs(message)
      payload = message.scan(PAIR).to_h do |key, quoted, bare|
        [key.downcase.to_sym, value_for(key, quoted, bare)]
      end

      bssid = message[BSSID, 1]
      payload[:bssid] ||= bssid if bssid

      payload
    end

    def value_for(key, quoted, bare)
      return Ssid.decode(quoted) if quoted
      return Integer(bare, 10) if bare.match?(/\A-?\d+\z/)

      key.casecmp('ssid').zero? ? Ssid.decode(bare) : bare
    end
  end
end
