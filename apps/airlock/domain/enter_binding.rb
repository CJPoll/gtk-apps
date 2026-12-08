# frozen_string_literal: true

module Airlock
  module Domain
    # Wires an entry's Enter key (its `activate` signal) to a submit action
    # that runs only when CredentialRules allows it. It takes anything that
    # answers `signal_connect`, so the wiring that once ignored the rule can be
    # driven by a test without a display.
    module EnterBinding
      module_function

      # `typed` is called on every Enter for the current
      # { eap:, password:, identity: }; `submit` runs when the rule passes.
      def bind(entry, typed:, &submit)
        entry.signal_connect('activate') do
          CredentialRules.on_enter(**typed.call, &submit)
        end
      end
    end
  end
end
