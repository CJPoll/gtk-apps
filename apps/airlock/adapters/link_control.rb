# frozen_string_literal: true

module Airlock
  module Adapters
    # Bringing an interface up or down — the one thing in airlock that needs
    # root. Everything wifi does goes through wpa_supplicant's control socket
    # unprivileged; only `ip link set` does not.
    #
    # It runs headless through `sudo -A`: the askpass helper collects the
    # password in a GTK dialog, so no terminal is involved. That prompt takes
    # as long as the user takes, which is why the contract is a completion
    # block rather than a return value — blocking the main loop on a password
    # would freeze the window that asked for it.
    module LinkControl
      # Kernel interface names: letters, digits, and the separators udev's
      # predictable naming uses. Anything else did not come from
      # /sys/class/net and has no business in a sudo command line.
      INTERFACE = /\A[a-zA-Z0-9][a-zA-Z0-9._@-]*\z/

      module_function

      # Answers `on_done` with true/false once the command finishes, on the
      # main loop. `run` is the process boundary, injected so a test can
      # assert the command without invoking sudo.
      def set(name, up:, run: method(:sudo), &on_done)
        raise ArgumentError, "#{name.inspect} is not an interface name" unless name.to_s.match?(INTERFACE)

        run.call(environment, *command(name, up: up), &on_done)
        nil
      end

      def command(name, up:)
        ['sudo', '-A', 'ip', 'link', 'set', name.to_s, up ? 'up' : 'down']
      end

      def environment
        { 'SUDO_ASKPASS' => askpass_path }
      end

      def askpass_path
        File.join(GtkKit.root, 'bin', 'askpass')
      end

      # The real boundary. The wait happens on its own thread; the answer
      # hops back onto the main loop, because everything it wakes up (the
      # error banner, the panel's refresh) is UI.
      def sudo(env, *command, &on_done)
        Thread.new do
          success = system(env, *command)

          GLib::Idle.add do
            on_done&.call(!!success)
            false
          end
        end
      end
    end
  end
end
