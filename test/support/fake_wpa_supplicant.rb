# frozen_string_literal: true

require 'fileutils'
require 'socket'
require 'tmpdir'

# A scripted stand-in for the wpa_supplicant control interface: a UNIX
# datagram server that answers commands from a reply table and can push
# unsolicited event lines to every ATTACHed client.
#
# It exists to prove the real socket mechanics — datagram bind, reply-to-
# sender addressing, ATTACH broadcast — without root and without touching the
# live daemon. Replace it with a mock and the tests stop proving anything.
#
#   fake = FakeWpaSupplicant.new.start
#   fake.on('SCAN', "OK\n")
#   control = Network::WpaControl.new(interface: fake.interface,
#                                     socket_dir: fake.socket_dir)
#   ...
#   fake.stop
#
# Assertions about traffic block on the event (`wait_for_command` waits on a
# condition variable that `record` signals) up to a deadline; nothing here
# sleeps or polls.
class FakeWpaSupplicant
  MAX_MESSAGE = 65_536
  UNKNOWN_COMMAND = "UNKNOWN COMMAND\n"
  DEFAULT_TIMEOUT = 2

  attr_reader :interface, :socket_dir, :path

  def initialize(interface: 'wlan-test')
    @interface = interface
    @socket_dir = Dir.mktmpdir('fake-wpa-supplicant')
    @path = File.join(@socket_dir, interface)
    @server = Socket.new(Socket::AF_UNIX, Socket::SOCK_DGRAM, 0)
    @server.bind(Socket.pack_sockaddr_un(@path))
    @mutex = Mutex.new
    @received_changed = ConditionVariable.new
    @replies = { 'PING' => "PONG\n", 'ATTACH' => "OK\n", 'DETACH' => "OK\n" }
    @silenced = []
    @received = []
    @attached = []
    @last_client = nil
  end

  # Script a reply. `pattern` is an exact command string or a Regexp.
  def on(pattern, reply)
    @mutex.synchronize { @replies[pattern] = reply }
    self
  end

  # Script silence, so a caller's receive timeout can be exercised.
  def silence(pattern)
    @mutex.synchronize { @silenced << pattern }
    self
  end

  def start
    @thread = Thread.new do
      loop do
        begin
          message, address = @server.recvfrom(MAX_MESSAGE)
        rescue IOError, Errno::EBADF
          break
        end
        handle(message, address.unix_path)
      end
    end
    self
  end

  def stop
    @server.close unless @server.closed?
    @thread&.join(DEFAULT_TIMEOUT)
    FileUtils.remove_entry(@socket_dir) if File.directory?(@socket_dir)
  end

  # Deliver an unsolicited event line to every ATTACHed client.
  def push_event(line)
    attached_clients.each { |client| send_to(client, line) }
    self
  end

  # Deliver a datagram to whichever client spoke last — used to prove that a
  # reply arriving after its request timed out cannot be mistaken for the
  # answer to the next request.
  def send_to_last_client(message)
    client = @mutex.synchronize { @last_client }
    send_to(client, message) if client
    self
  end

  def commands
    @mutex.synchronize { @received.dup }
  end

  def attached_clients
    @mutex.synchronize { @attached.dup }
  end

  # Blocks until the daemon has received `command`, or the deadline passes
  # (false). `record` signals each arrival, so this returns the moment it lands.
  def wait_for_command(command, timeout: DEFAULT_TIMEOUT)
    deadline = now + timeout
    @mutex.synchronize do
      until @received.include?(command)
        remaining = deadline - now
        return false unless remaining.positive?

        @received_changed.wait(@mutex, remaining)
      end
    end
    true
  end

  private

  def handle(command, client_path)
    record(command, client_path)
    return if silenced?(command)

    reply = reply_for(command)
    send_to(client_path, reply) if reply
  end

  def record(command, client_path)
    @mutex.synchronize do
      @received << command
      @last_client = client_path
      @attached << client_path if command == 'ATTACH' && !@attached.include?(client_path)
      @attached.delete(client_path) if command == 'DETACH'
      @received_changed.broadcast
    end
  end

  def silenced?(command)
    @mutex.synchronize { @silenced.any? { |pattern| matches?(pattern, command) } }
  end

  def reply_for(command)
    entry = @mutex.synchronize { @replies.find { |pattern, _| matches?(pattern, command) } }
    entry ? entry.last : UNKNOWN_COMMAND
  end

  def matches?(pattern, command)
    pattern.is_a?(Regexp) ? pattern.match?(command) : pattern == command
  end

  def send_to(client_path, message)
    @server.send(message, 0, Socket.pack_sockaddr_un(client_path))
  rescue SystemCallError, IOError
    nil
  end

  def now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end
end
