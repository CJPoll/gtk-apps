# frozen_string_literal: true

module TypingTutor
  module UI
    # Live stats during a run: WPM, accuracy, errors, progress.
    class StatsBar < Gtk::Box
      FIELDS = [['WPM', :wpm], ['Accuracy', :accuracy], ['Errors', :errors], ['Progress', :progress]].freeze

      def initialize
        super(:horizontal, 28)
        add_css_class('tt-stats')
        @values = FIELDS.to_h do |caption, key|
          box = Gtk::Box.new(:horizontal, 6)
          box.append(Gtk::Label.new(caption))
          value = Gtk::Label.new('')
          value.add_css_class('tt-stat-value')
          box.append(value)
          append(box)
          [key, value]
        end
      end

      # stats: Domain::Scoring::Live
      def render(stats)
        @values[:wpm].text = format('%.1f', stats.wpm)
        @values[:accuracy].text = format('%.0f%%', stats.accuracy * 100)
        @values[:errors].text = stats.errors.to_s
        @values[:progress].text = "#{stats.typed}/#{stats.total}"
      end
    end
  end
end
