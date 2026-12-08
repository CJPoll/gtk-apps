# frozen_string_literal: true

module TypingTutor
  module Domain
    # How big the app's text is, as a whole-number percent of the stylesheet's
    # sizes. Immutable: zoom_in, zoom_out and reset return a new FontScale,
    # always clamped to MIN..MAX. Pure arithmetic: the UI turns it into CSS.
    #
    # Stored form (SettingsStore writes it as JSON):
    #   {"schema_version" => 1, "font_percent" => 120}
    class FontScale
      class Invalid < StandardError; end

      DEFAULT = 100
      STEP = 10
      MIN = 70
      MAX = 180
      SCHEMA_VERSION = 1

      attr_reader :percent

      def self.default = new(DEFAULT)

      def self.from_h(hash)
        unless hash.is_a?(Hash) && hash['schema_version'] == SCHEMA_VERSION && hash['font_percent'].is_a?(Integer)
          raise Invalid, "settings must be a mapping with schema_version #{SCHEMA_VERSION} and an integer font_percent"
        end

        new(hash['font_percent'])
      end

      def initialize(percent)
        @percent = percent.clamp(MIN, MAX)
        freeze
      end

      def zoom_in = self.class.new(percent + STEP)
      def zoom_out = self.class.new(percent - STEP)
      def reset = self.class.default

      def at_max? = percent >= MAX
      def at_min? = percent <= MIN

      # A stylesheet size in px, scaled and rounded to a whole pixel.
      def px(base) = (base * percent / 100.0).round

      def to_h = { 'schema_version' => SCHEMA_VERSION, 'font_percent' => percent }

      def ==(other) = other.is_a?(FontScale) && other.percent == percent
      alias eql? ==

      def hash = percent.hash
    end
  end
end
