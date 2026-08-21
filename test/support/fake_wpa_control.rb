# frozen_string_literal: true

# Hand-rolled stand-ins for the two wpa_supplicant adapters, for manager
# tests. Minitest 6 ships no Mock and no stub, so collaborators are faked by
# hand; these two are shared because every manager test needs them.
#
# Both speak the adapters' real contracts: WpaControl answers raw reply
# strings, WpaEvents yields raw lines from #drain. Parsing stays real, so a
# manager test exercises the domain for free.
class FakeWpaControl
  # Command → number of arguments, so a manager that calls
  # `select_network(id, extra)` fails here instead of passing silently.
  COMMANDS = {
    ping: 0, status: 0, signal_poll: 0, scan: 0, scan_results: 0,
    list_networks: 0, add_network: 0, save_config: 0, disconnect: 0,
    reconnect: 0,
    select_network: 1, enable_network: 1, remove_network: 1,
    get_network: 2,
    set_network: 3
  }.freeze

  DEFAULT_REPLY = "OK\n"

  # Every call in order, as [:set_network, 3, 'ssid', 'Halda'].
  attr_reader :calls

  def initialize(replies = {})
    @replies = {}
    @calls = []
    @closed = false
    replies.each { |key, reply| on(key, reply) }
  end

  # `on(:list_networks, text)` answers every call to that command;
  # `on([:get_network, 3, 'priority'], "5\n")` answers only that exact call.
  # An Array reply is a script: each call shifts the next and the last one
  # repeats, which is how "the listing changes after REMOVE_NETWORK" is
  # expressed. An exception class or instance is raised instead of returned.
  def on(key, reply)
    @replies[Array(key)] = reply
    self
  end

  COMMANDS.each do |command, arity|
    define_method(command) do |*arguments|
      raise ArgumentError, "#{command} takes #{arity} argument(s)" unless arguments.length == arity

      call = [command, *arguments]
      @calls << call
      answer(call)
    end
  end

  def close
    @closed = true
  end

  def closed?
    @closed
  end

  # The command names in call order, without their arguments.
  def commands
    @calls.map(&:first)
  end

  def called?(*call)
    @calls.include?(call)
  end

  def calls_of(command)
    @calls.select { |call| call.first == command }
  end

  private

  def answer(call)
    reply = lookup(call)
    reply = advance(reply) if reply.is_a?(Array)
    raise reply if reply.is_a?(Class) || reply.is_a?(Exception)

    reply
  end

  def lookup(call)
    return @replies[call] if @replies.key?(call)

    @replies.fetch([call.first], DEFAULT_REPLY)
  end

  # Shifts the script in place; the final entry answers every later call.
  def advance(script)
    script.length > 1 ? script.shift : script.first
  end
end

# The event half: a queue of raw lines a test pushes and the manager drains.
# There is no socket and no GLib here — manager tests call the drain handler
# directly rather than running a main loop.
class FakeWpaEvents
  def initialize(*lines)
    @lines = lines.flatten
    @closed = false
  end

  def push(*lines)
    @lines.concat(lines.flatten)
    self
  end

  def drain
    queued = @lines.dup
    @lines.clear
    queued.each { |line| yield line } if block_given?
    queued
  end

  def close
    @closed = true
  end

  def closed?
    @closed
  end

  # Reached only if a test starts the GLib watch, which manager tests must
  # not do — failing loudly beats watching a fake file descriptor.
  def io
    raise 'FakeWpaEvents has no socket; call #pump instead of #start'
  end
end
