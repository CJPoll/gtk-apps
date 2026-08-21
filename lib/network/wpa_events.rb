# frozen_string_literal: true

module Network
  # The unsolicited-event half of the control interface.
  #
  # A second socket sends ATTACH; from then on the daemon pushes lines like
  # `<3>CTRL-EVENT-SCAN-RESULTS` as they happen. That is what makes scanning
  # and connecting event-driven instead of a poll-and-hope loop.
  #
  # There is deliberately no GLib in here: `#io` hands the socket to whoever
  # runs a main loop (the manager), and `#drain` is called when that watch
  # fires. Keeping the loop out keeps the adapter testable headlessly.
  #
  # Lines are yielded raw — Network::Events.parse turns them into events.
  class WpaEvents
    Error = WpaSocket::Error
    TimeoutError = WpaSocket::TimeoutError
    UnavailableError = WpaSocket::UnavailableError

    # ATTACH reached the daemon and was refused.
    class AttachError < Error; end

    DETACH_TIMEOUT = 1

    attr_reader :interface

    def initialize(interface:, socket_dir: WpaControl::DEFAULT_SOCKET_DIR,
                   timeout: WpaSocket::DEFAULT_TIMEOUT)
      @interface = interface
      @socket = WpaSocket.new(File.join(socket_dir, interface), timeout: timeout)
      @attached = false
      attach
    end

    # The socket itself, for `GLib::IOChannel.unix_new(io.fileno)` — events
    # must arrive on the main thread.
    def io
      @socket.io
    end

    def client_path
      @socket.client_path
    end

    def attached?
      @attached
    end

    # Every event line queued so far, yielded and returned. Never blocks, so
    # a spurious watch wake-up costs nothing.
    def drain
      lines = []
      while (message = @socket.receive_nonblock)
        # One datagram is normally one line, but its trailing newline (and a
        # batched pair) must not become a phantom empty event.
        message.split("\n").each do |line|
          next if line.empty?

          lines << line
          yield line if block_given?
        end
      end
      lines
    end

    def close
      return if @socket.closed?

      detach
      @socket.close
    end

    private

    def attach
      @socket.send_message('ATTACH')
      reply = @socket.receive
      raise AttachError, "wpa_supplicant refused ATTACH on #{@interface}: #{reply.strip}" unless
        reply.strip == 'OK'

      @attached = true
    rescue StandardError
      @socket.close
      raise
    end

    # Best effort: the daemon drops an unresponsive client anyway, and a
    # shutdown must not hang on a silent socket.
    def detach
      @socket.send_message('DETACH')
      @socket.receive(timeout: DETACH_TIMEOUT)
    rescue Error, SystemCallError, IOError
      nil
    ensure
      @attached = false
    end
  end
end
