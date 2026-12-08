# frozen_string_literal: true

require 'set'

module Network
  # STATUS and SIGNAL_POLL replies — `key=value`, one pair per line — into a
  # symbol-keyed hash. STATUS spells its keys lowercase and SIGNAL_POLL
  # uppercase; both are downcased here so the manager merges one vocabulary.
  module StatusReply
    # Only these keys are numbers. Coercing by "looks like digits" instead
    # would turn an all-numeric SSID into an Integer.
    INTEGER_KEYS = %i[
      freq frequency id rssi avg_rssi avg_beacon_rssi noise linkspeed
      center_frq1 center_frq2 wifi_generation
    ].to_set.freeze

    # SSIDs are printf-encoded in this reply exactly as they are in scan
    # results.
    ENCODED_KEYS = %i[ssid].to_set.freeze

    module_function

    def parse(text)
      return {} unless text

      text.to_s.each_line.each_with_object({}) do |line, reply|
        key, value = split_pair(line)
        next unless key

        reply[key] = coerce(key, value)
      end
    end

    def split_pair(line)
      stripped = line.chomp
      return unless stripped.include?('=')

      key, value = stripped.split('=', 2)
      return if key.empty?

      [key.downcase.to_sym, value]
    end

    def coerce(key, value)
      return Ssid.decode(value) if ENCODED_KEYS.include?(key)
      return value unless INTEGER_KEYS.include?(key)

      Integer(value, 10)
    rescue ArgumentError, TypeError
      value
    end
  end
end
