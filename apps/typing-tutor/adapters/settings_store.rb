# frozen_string_literal: true

module TypingTutor
  module Adapters
    # The settings file (JSON, today just the text size), kept beside the
    # progress file with the same atomic write and the same Corrupt error.
    class SettingsStore < ProgressStore
      # ${XDG_STATE_HOME:-~/.local/state}/typing-tutor/settings.json
      def self.default_path(env)
        File.join(File.dirname(super), 'settings.json')
      end
    end
  end
end
