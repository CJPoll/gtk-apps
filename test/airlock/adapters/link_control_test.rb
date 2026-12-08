# frozen_string_literal: true

require 'test_helper'

# The only privileged thing airlock does. The process boundary is injected,
# so these tests assert the command and the environment that would be handed
# to sudo without ever running it.
class AirlockLinkControlTest < Minitest::Test
  # Stands in for the real `sudo` boundary: records what it was asked to run
  # and answers the caller's block with a scripted outcome.
  class FakeRunner
    attr_reader :calls

    def initialize(succeeds: true)
      @succeeds = succeeds
      @calls = []
    end

    def to_proc
      lambda do |env, *command, &on_done|
        @calls << [env, command]
        on_done&.call(@succeeds)
      end
    end
  end

  IFACE = 'enp0s13f0u1'

  def setup
    @runner = FakeRunner.new
  end

  def set(name = IFACE, up: true, runner: @runner, &on_done)
    Airlock::Adapters::LinkControl.set(name, up: up, run: runner.to_proc, &on_done)
  end

  def command
    @runner.calls.first.last
  end

  def env
    @runner.calls.first.first
  end

  def test_bringing_a_link_up
    set(up: true)

    assert_equal ['sudo', '-A', 'ip', 'link', 'set', IFACE, 'up'], command
  end

  def test_bringing_a_link_down
    set(up: false)

    assert_equal ['sudo', '-A', 'ip', 'link', 'set', IFACE, 'down'], command
  end

  # sudo -A collects the password through a GUI helper; without the variable
  # it would try to prompt on a terminal that does not exist.
  def test_sudo_is_pointed_at_the_askpass_helper
    set

    assert_equal Airlock::Adapters::LinkControl.askpass_path, env['SUDO_ASKPASS']
  end

  def test_the_askpass_helper_is_there_and_executable
    path = Airlock::Adapters::LinkControl.askpass_path

    assert_path_exists path
    assert File.executable?(path), "#{path} is not executable"
  end

  def test_a_successful_toggle_answers_true
    outcome = nil
    set { |success| outcome = success }

    assert outcome
  end

  def test_a_refused_toggle_answers_false
    outcome = nil
    set(runner: FakeRunner.new(succeeds: false)) { |success| outcome = success }

    refute outcome
  end

  def test_the_outcome_is_only_ever_the_block
    assert_nil set
  end

  def test_a_missing_block_is_allowed
    set

    assert_equal 1, @runner.calls.length
  end

  # Interface names come from the kernel, so anything else is a bug upstream
  # rather than something to hand to sudo. The manager turns this into a
  # message in the window.
  def test_a_name_that_is_not_an_interface_is_refused
    ['', '  ', 'eth0; rm -rf /', "eth0\n", nil].each do |name|
      assert_raises(ArgumentError) { set(name) }
    end

    assert_empty @runner.calls
  end
end
