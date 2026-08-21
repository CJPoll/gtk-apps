# frozen_string_literal: true

module Network
  # Channel frequency in MHz → the band label shown beside an SSID.
  module Frequency
    module_function

    def band(mhz)
      return nil unless mhz&.positive?

      case mhz
      when 2400..2500 then '2.4 GHz'
      when 4900..5899 then '5 GHz'
      when 5900..7125 then '6 GHz'
      else "#{(mhz / 1000.0).round(1)} GHz"
      end
    end
  end
end
