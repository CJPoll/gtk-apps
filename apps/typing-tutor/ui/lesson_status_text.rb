# frozen_string_literal: true

module TypingTutor
  module UI
    # The words shown for one lesson's status, so the state never rests on
    # colour alone: a check mark and "passed", "attempted", or "not yet
    # taken", plus best scores once a lesson has runs. Pure (no GTK).
    module LessonStatusText
      LABELS = { passed: '✓ passed', attempted: '○ attempted', untaken: '· not yet taken' }.freeze

      module_function

      # status: Domain::Progress::LessonStatus
      def render(status)
        label = LABELS.fetch(status.state)
        return label unless status.best_wpm

        format('%<label>s · best %<wpm>.0f wpm · %<acc>.0f%% · %<runs>d %<noun>s',
               label: label, wpm: status.best_wpm, acc: status.best_accuracy * 100, runs: status.runs,
               noun: status.runs == 1 ? 'run' : 'runs')
      end
    end
  end
end
