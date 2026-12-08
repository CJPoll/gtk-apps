# frozen_string_literal: true

module Network
  # The kernel's view of this machine's network interfaces, read through
  # iproute2's JSON output. Two commands, no shell, no interpretation:
  # LinkParser turns the JSON into Link structs, and every consumer that
  # needs interface state — airlock's panel, the bar's status pill — starts
  # here.
  #
  # Read-only by design. Changing a link's state is privileged and lives in
  # Airlock::Adapters::LinkControl.
  module Links
    ADDR_COMMAND = %w[ip -j addr show].freeze
    ROUTE_COMMAND = %w[ip -j route show default].freeze

    module_function

    # `run` is the process boundary, injected so a test can script iproute2's
    # answers instead of depending on the machine it runs on.
    def all(run: method(:capture))
      LinkParser.parse(run.call(*ADDR_COMMAND), run.call(*ROUTE_COMMAND))
    end

    # A command's standard output, or '' when it cannot run. The argument
    # array goes straight to exec — no shell to quote for — and stderr is
    # discarded so a complaint from `ip` never lands in the app's log. An
    # absent iproute2 is a normal outcome (empty output, empty link list),
    # not an exception for the UI to handle. A nonzero exit is '' even if the
    # command printed something first.
    def capture(*command)
      output = IO.popen(command, err: File::NULL, &:read)
      $?&.success? ? output.to_s : ''
    rescue SystemCallError, IOError
      ''
    end
  end
end
