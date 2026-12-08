# frozen_string_literal: true

module Airlock
  module Managers
    # Callback registration and delivery, shared by the managers.
    #
    # Managers publish to the window rather than reaching into it, so each one
    # exposes named `on_<something>` registrars. What they have in common is
    # this: one handler per name, and a handler that raises must never take
    # the main loop down with it.
    module Callbacks
      private

      def register(name, block)
        callbacks[name] = block
        self
      end

      # A callback runs UI code. An exception from it inside a GLib timer or
      # watch unwinds out of the main loop and kills the process, so it is
      # logged and swallowed here instead.
      def notify(name, *arguments)
        callback = callbacks[name]
        return unless callback

        callback.call(*arguments)
      rescue StandardError => e
        warn "airlock: #{name} handler failed: #{e.class}: #{e.message}"
        warn e.backtrace.take(5).join("\n")
      end

      def callbacks
        @callbacks ||= {}
      end
    end
  end
end
