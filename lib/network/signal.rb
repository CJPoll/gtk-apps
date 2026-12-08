# frozen_string_literal: true

module Network
  # Signal strength as the UI needs it: a percentage, a coarse quality bucket,
  # and the nerd-font glyph for that bucket.
  module Signal
    # The usable span of a 2.4/5 GHz client radio: -90 dBm is unusable,
    # -30 dBm is as good as it gets.
    FLOOR_DBM = -90
    CEILING_DBM = -30

    ICONS = {
      excellent: '󰤨',
      good: '󰤥',
      fair: '󰤢',
      weak: '󰤟',
      none: '󰤯'
    }.freeze

    module_function

    def percent(dbm)
      return nil if dbm.nil?

      span = CEILING_DBM - FLOOR_DBM
      (((dbm.to_i - FLOOR_DBM) * 100) / span.to_f).round.clamp(0, 100)
    end

    def quality(percent)
      case percent
      when nil then :none
      when 75.. then :excellent
      when 50...75 then :good
      when 25...50 then :fair
      when 1...25 then :weak
      else :none
      end
    end

    def icon(quality)
      ICONS.fetch(quality, ICONS.fetch(:none))
    end
  end
end
