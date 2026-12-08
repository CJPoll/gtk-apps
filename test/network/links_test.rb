# frozen_string_literal: true

require 'test_helper'

# The `ip -j` wrapper. Parsing is LinkParser's job and is covered
# exhaustively there, so these tests only prove the process boundary: which
# commands run, that both outputs reach the parser, and that a missing or
# noisy `ip` degrades to an empty list instead of raising.
class NetworkLinksTest < Minitest::Test
  ADDR_JSON = <<~JSON
    [
      {"ifindex":2,"ifname":"wlo1","operstate":"UP",
       "addr_info":[{"family":"inet","local":"10.0.0.128","prefixlen":24,"scope":"global"}]},
      {"ifindex":3,"ifname":"enp0s13f0u1","operstate":"UP",
       "addr_info":[{"family":"inet","local":"10.0.0.77","prefixlen":24,"scope":"global"}]},
      {"ifindex":5,"ifname":"docker0","operstate":"DOWN","addr_info":[]}
    ]
  JSON

  ROUTE_JSON = <<~JSON
    [{"dst":"default","gateway":"10.0.0.2","dev":"enp0s13f0u1","metric":1019}]
  JSON

  ADDR_COMMAND = %w[ip -j addr show].freeze
  ROUTE_COMMAND = %w[ip -j route show default].freeze

  def test_all_returns_the_physical_links_ip_reports
    assert_equal %w[wlo1 enp0s13f0u1], scripted_links.map(&:name)
  end

  def test_all_feeds_the_route_output_to_the_parser
    holder = scripted_links.find(&:default_route?)

    assert_equal 'enp0s13f0u1', holder.name
  end

  def test_all_asks_ip_for_addresses_and_default_routes
    commands = []
    Network::Links.all(run: ->(*command) { commands << command; '[]' })

    assert_equal [ADDR_COMMAND, ROUTE_COMMAND], commands
  end

  def test_all_is_empty_when_ip_produces_nothing
    assert_empty Network::Links.all(run: ->(*_command) { '' })
  end

  def test_capture_returns_the_commands_standard_output
    assert_equal "out\n", Network::Links.capture('echo', 'out')
  end

  def test_capture_discards_standard_error
    output = nil
    _stdout, stderr = capture_subprocess_io do
      output = Network::Links.capture('sh', '-c', 'echo out; echo boom >&2')
    end

    assert_equal "out\n", output
    assert_empty stderr
  end

  def test_capture_of_a_missing_command_is_empty
    assert_equal '', Network::Links.capture('airlock-no-such-command')
  end

  # Output printed before a nonzero exit is not a usable answer.
  def test_capture_of_a_command_that_prints_then_fails_is_empty
    assert_equal '', Network::Links.capture('sh', '-c', 'echo partial; exit 1')
  end

  def test_capture_returns_the_output_of_a_command_that_succeeds
    assert_equal "ok\n", Network::Links.capture('sh', '-c', 'echo ok')
  end

  def test_capture_of_a_failing_command_is_empty
    assert_equal '', Network::Links.capture('sh', '-c', 'exit 1')
  end

  private

  # The shell-out is the only thing worth faking here: below it is the
  # kernel, above it is LinkParser, and both are covered elsewhere.
  def scripted_links
    replies = { ADDR_COMMAND => ADDR_JSON, ROUTE_COMMAND => ROUTE_JSON }

    Network::Links.all(run: ->(*command) { replies.fetch(command) })
  end
end
