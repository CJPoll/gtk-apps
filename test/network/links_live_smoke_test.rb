# frozen_string_literal: true

require 'test_helper'

# Read-only smoke test against the real iproute2 on this machine: the JSON
# shape `ip` emits here is what LinkParser's fixtures were captured from, and
# a distro that changes it should fail loudly rather than silently return an
# empty panel. Skipped where iproute2 or a physical interface is absent.
class NetworkLinksLiveSmokeTest < Minitest::Test
  SYS_CLASS_NET = '/sys/class/net'

  def setup
    skip 'iproute2 is not installed' if Network::Links.capture('ip', '-V').empty?
    skip 'no physical wifi or ethernet interface' if physical_interfaces.empty?
  end

  def test_all_reports_every_physical_interface
    assert_equal physical_interfaces.sort, Network::Links.all.map(&:name).sort
  end

  def test_all_classifies_every_link_it_returns
    kinds = Network::Links.all.map(&:kind)

    assert_equal kinds, kinds.select { |kind| %i[wifi ethernet].include?(kind) }
  end

  def test_at_most_one_link_holds_the_default_route
    assert_operator Network::Links.all.count(&:default_route?), :<=, 1
  end

  private

  # The same prefixes LinkParser classifies by, read straight from sysfs so
  # the assertion above does not simply restate the parser.
  def physical_interfaces
    @physical_interfaces ||= Dir.children(SYS_CLASS_NET).select do |name|
      name.start_with?('wl', 'en')
    end
  rescue SystemCallError
    []
  end
end
