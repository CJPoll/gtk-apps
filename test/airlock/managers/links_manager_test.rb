# frozen_string_literal: true

require 'test_helper'

# Interface state and the privileged toggle that changes it, against faked
# adapters. The link_control double answers synchronously; the real one
# answers from a waiting thread through GLib::Idle, which is why the contract is a completion
# block rather than a return value.
class AirlockLinksManagerTest < Minitest::Test
  # A scripted Network::Links: each call to #all takes the next list, and the
  # last one repeats.
  class FakeLinks
    attr_reader :calls

    def initialize(*answers)
      @answers = answers.empty? ? [[]] : answers
      @calls = 0
    end

    def all
      @calls += 1
      @answers.length > 1 ? @answers.shift : @answers.first
    end
  end

  # A scripted Airlock::Adapters::LinkControl.
  class FakeLinkControl
    attr_reader :calls

    def initialize(succeeds: true)
      @succeeds = succeeds
      @calls = []
    end

    def set(name, up:)
      @calls << [name, up]
      yield @succeeds if block_given?
    end
  end

  WIFI = Network::Link.new(name: 'wlo1', kind: :wifi, operstate: 'up',
                           ipv4: '10.0.0.128', default_route: true)
  ETHERNET = Network::Link.new(name: 'enp0s13f0u1', kind: :ethernet, operstate: 'down',
                               ipv4: nil, default_route: false)

  def manager(links: FakeLinks.new([WIFI, ETHERNET]), link_control: FakeLinkControl.new)
    @links = links
    @link_control = link_control
    @manager = Airlock::Managers::LinksManager.new(links: links, link_control: link_control)
  end

  def test_links_are_empty_until_the_first_refresh
    assert_empty manager.links
  end

  def test_refresh_reads_the_current_links
    manager

    assert_equal %w[wlo1 enp0s13f0u1], @manager.refresh.map(&:name)
    assert_equal %w[wlo1 enp0s13f0u1], @manager.links.map(&:name)
  end

  def test_refresh_publishes_the_new_state
    published = nil
    manager.on_links_change { |links| published = links }
    @manager.refresh

    assert_equal %w[wlo1 enp0s13f0u1], published.map(&:name)
  end

  # A five-second poll that rebuilt the panel every tick would fight the
  # user's pointer for no reason.
  def test_an_unchanged_refresh_publishes_nothing
    published = 0
    manager.on_links_change { published += 1 }
    3.times { @manager.refresh }

    assert_equal 1, published
  end

  def test_a_changed_refresh_publishes_again
    up = Network::Link.new(name: 'enp0s13f0u1', kind: :ethernet, operstate: 'up',
                           ipv4: '10.0.0.77', default_route: true)
    published = 0
    manager(links: FakeLinks.new([WIFI, ETHERNET], [WIFI, up]))
    @manager.on_links_change { published += 1 }
    2.times { @manager.refresh }

    assert_equal 2, published
  end

  def test_set_link_asks_the_privileged_adapter
    manager.set_link('enp0s13f0u1', up: true)

    assert_equal [['enp0s13f0u1', true]], @link_control.calls
  end

  # dhcpcd reconfigures on its own, so the panel just has to look again.
  def test_a_completed_toggle_refreshes
    manager.set_link('enp0s13f0u1', up: true)

    assert_equal 1, @links.calls
  end

  def test_a_refused_toggle_is_reported
    message = nil
    manager(link_control: FakeLinkControl.new(succeeds: false))
    @manager.on_error { |text| message = text }
    @manager.set_link('enp0s13f0u1', up: false)

    assert_includes message, 'enp0s13f0u1'
  end

  def test_a_completed_toggle_is_not_reported
    message = nil
    manager.on_error { |text| message = text }
    @manager.set_link('enp0s13f0u1', up: true)

    assert_nil message
  end

  def test_a_broken_adapter_is_reported_not_raised
    broken = Object.new
    def broken.all = raise(Errno::ENOENT, 'ip')
    message = nil
    manager(links: broken)
    @manager.on_error { |text| message = text }

    assert_empty @manager.refresh
    assert_includes message, 'interfaces'
  end

  # An exception from a callback would unwind out of the GLib main loop.
  def test_a_failing_callback_does_not_escape
    manager.on_links_change { raise 'boom' }

    _out, err = capture_io { @manager.refresh }

    assert_includes err, 'boom'
  end
end
