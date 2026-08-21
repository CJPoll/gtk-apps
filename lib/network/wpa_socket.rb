# frozen_string_literal: true

require 'socket'
require 'tmpdir'

module Network
  # A client connection to one wpa_supplicant control socket.
  #
  # The control interface is a UNIX *datagram* socket: the daemon replies to
  # whatever address the request came from, so a client that never bound a
  # path of its own would be shouting into a void. Every instance therefore
  # binds a private path under XDG_RUNTIME_DIR and unlinks it on close.
  #
  # This is the shared transport under WpaControl (request/reply) and
  # WpaEvents (ATTACH stream). It moves bytes and nothing else — no command
  # vocabulary, no parsing, no logging (replies and commands carry
  # credentials).
  class WpaSocket
    MAX_MESSAGE = 65_536
    DEFAULT_TIMEOUT = 5

    class Error < StandardError; end

    # The daemon accepted the request but never answered in time.
    class TimeoutError < Error; end

    # The control socket could not be reached at all: no daemon, no
    # interface, or no permission (membership of its ctrl_interface_group).
    class UnavailableError < Error; end

    @counter = 0
    @counter_mutex = Mutex.new

    class << self
      # Client paths must be unique per socket, not merely per process: the
      # app holds a control socket and an event socket at once, and tests
      # open several.
      def next_client_path
        ordinal = @counter_mutex.synchronize { @counter += 1 }
        File.join(ENV['XDG_RUNTIME_DIR'] || Dir.tmpdir, "airlock-#{Process.pid}-#{ordinal}")
      end
    end

    attr_reader :server_path, :client_path

    def initialize(server_path, timeout: DEFAULT_TIMEOUT)
      @server_path = server_path
      @timeout = timeout
      @client_path = self.class.next_client_path
      @socket = connect
    end

    # The raw socket, for a GLib watch on the event stream.
    def io
      @socket
    end

    def closed?
      @socket.nil?
    end

    def send_message(message)
      raise Error, "control socket for #{@server_path} is closed" if closed?

      @socket.send(message, 0)
    rescue SystemCallError => e
      raise UnavailableError, "cannot write to #{@server_path}: #{e.message}"
    end

    # Blocks up to `timeout` seconds for one datagram.
    def receive(timeout: @timeout)
      raise Error, "control socket for #{@server_path} is closed" if closed?
      raise TimeoutError, "no reply from #{@server_path} within #{timeout}s" unless
        IO.select([@socket], nil, nil, timeout)

      decode(@socket.recv(MAX_MESSAGE))
    rescue SystemCallError => e
      raise UnavailableError, "cannot read from #{@server_path}: #{e.message}"
    end

    # One pending datagram, or nil when the queue is empty. Never blocks.
    def receive_nonblock
      return nil if closed?

      decode(@socket.recv_nonblock(MAX_MESSAGE))
    rescue IO::WaitReadable
      nil
    rescue SystemCallError
      nil
    end

    # Throw away anything still queued. A request whose reply timed out
    # leaves that reply to arrive later; without this the next request would
    # read the stale answer and every reply after it would be off by one.
    def discard_pending
      nil while receive_nonblock
    end

    def close
      return if closed?

      socket = @socket
      @socket = nil
      begin
        socket.close
      rescue IOError, SystemCallError
        nil
      end
      unlink_client_path
    end

    private

    def connect
      socket = Socket.new(Socket::AF_UNIX, Socket::SOCK_DGRAM, 0)
      bind(socket)
      begin
        socket.connect(Socket.pack_sockaddr_un(@server_path))
      rescue SystemCallError => e
        socket.close
        unlink_client_path
        raise UnavailableError, "cannot reach wpa_supplicant at #{@server_path}: #{e.message}"
      end
      socket
    end

    def bind(socket)
      socket.bind(Socket.pack_sockaddr_un(@client_path))
    rescue SystemCallError => e
      socket.close
      raise UnavailableError, "cannot bind client socket #{@client_path}: #{e.message}"
    end

    def unlink_client_path
      File.unlink(@client_path) if File.exist?(@client_path)
    rescue SystemCallError
      nil
    end

    # Replies are printf-encoded ASCII on the wire, but a truncated multi-byte
    # sequence must not blow up a caller mid-scan.
    def decode(message)
      text = message.dup.force_encoding(Encoding::UTF_8)
      text.valid_encoding? ? text : text.scrub
    end
  end
end
