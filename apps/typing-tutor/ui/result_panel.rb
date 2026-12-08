# frozen_string_literal: true

module TypingTutor
  module UI
    # Shown when a run finishes: pass or fail against the lesson's bar, the
    # scores, the most-missed keys, and Retry / Next lesson / Lessons.
    class ResultPanel < Gtk::Box
      def initialize(on_retry:, on_next:, on_lessons:)
        super(:vertical, 8)
        add_css_class('tt-result')
        @verdict = Gtk::Label.new('')
        @verdict.add_css_class('tt-result-verdict')
        @verdict.halign = :start
        @detail = Gtk::Label.new('')
        @detail.halign = :start
        @missed = Gtk::Label.new('')
        @missed.add_css_class('tt-subtle')
        @missed.halign = :start
        [@verdict, @detail, @missed].each { |w| append(w) }

        buttons = Gtk::Box.new(:horizontal, 8)
        @next = button('Next lesson (Enter)', on_next)
        @retry = button('Retry', on_retry)
        buttons.append(@next)
        buttons.append(@retry)
        buttons.append(button('Lessons (Esc)', on_lessons))
        append(buttons)
      end

      # result: Domain::Scoring::Result; lesson: Domain::Lesson
      def render(result, lesson)
        @verdict.text = result.passed ? 'Passed' : 'Not yet'
        @verdict.remove_css_class(result.passed ? 'failed' : 'passed')
        @verdict.add_css_class(result.passed ? 'passed' : 'failed')
        @detail.text = format('%<wpm>.1f WPM (need %<need_wpm>.0f) · %<acc>.1f%% accuracy (need %<need_acc>.0f%%) · %<errors>d errors',
                              wpm: result.wpm, need_wpm: lesson.min_wpm, acc: result.accuracy * 100,
                              need_acc: lesson.min_accuracy * 100, errors: result.errors)
        missed = result.most_missed.map { |char, n| "#{char == ' ' ? 'space' : char} ×#{n}" }
        @missed.text = missed.empty? ? 'No missed keys.' : "Most missed: #{missed.join(', ')}"
        @next.visible = result.passed
        @retry.label = result.passed ? 'Retry' : 'Retry (Enter)'
      end

      private

      def button(label, callback)
        b = Gtk::Button.new(label: label)
        b.focusable = false
        b.signal_connect('clicked') { callback.call }
        b
      end
    end
  end
end
