# frozen_string_literal: true

require 'test_helper'

# `ip -j addr show` + `ip -j route show default` → the physical links airlock
# manages. Fixtures are trimmed captures from this machine, which runs ~16
# docker bridges alongside the two real interfaces.
class LinkParserTest < Minitest::Test
  ADDR_JSON = <<~JSON
    [
      {"ifindex":1,"ifname":"lo","operstate":"UNKNOWN",
       "addr_info":[{"family":"inet","local":"127.0.0.1","prefixlen":8,"scope":"host"}]},
      {"ifindex":2,"ifname":"wlo1","operstate":"UP",
       "addr_info":[{"family":"inet","local":"10.0.0.128","prefixlen":24,"scope":"global"},
                    {"family":"inet6","local":"fe80::2643:a11b:df8e:c1d","prefixlen":64,"scope":"link"}]},
      {"ifindex":3,"ifname":"enp0s13f0u1","operstate":"UP",
       "addr_info":[{"family":"inet","local":"10.0.0.77","prefixlen":24,"scope":"global"}]},
      {"ifindex":4,"ifname":"br-0a3a2b7457c2","operstate":"DOWN",
       "addr_info":[{"family":"inet","local":"172.30.0.1","prefixlen":16,"scope":"global"}]},
      {"ifindex":5,"ifname":"docker0","operstate":"DOWN",
       "addr_info":[{"family":"inet","local":"172.17.0.1","prefixlen":16,"scope":"global"}]},
      {"ifindex":6,"ifname":"veth3f9c1ab","operstate":"UP","addr_info":[]}
    ]
  JSON

  ROUTE_JSON = <<~JSON
    [
      {"dst":"default","gateway":"10.0.0.2","dev":"enp0s13f0u1","metric":1019},
      {"dst":"default","gateway":"10.0.0.2","dev":"wlo1","metric":3002}
    ]
  JSON

  def links(addr_json = ADDR_JSON, route_json = ROUTE_JSON)
    Network::LinkParser.parse(addr_json, route_json)
  end

  def link(name, addr_json: ADDR_JSON, route_json: ROUTE_JSON)
    links(addr_json, route_json).find { |candidate| candidate.name == name }
  end

  def test_only_physical_wifi_and_ethernet_links_are_kept
    assert_equal %w[wlo1 enp0s13f0u1], links.map(&:name)
  end

  def test_wifi_interfaces_are_classified_by_prefix
    assert_equal :wifi, link('wlo1').kind
  end

  def test_ethernet_interfaces_are_classified_by_prefix
    assert_equal :ethernet, link('enp0s13f0u1').kind
  end

  def test_operstate_is_normalized_to_lowercase
    assert_equal 'up', link('wlo1').operstate
    assert_predicate link('wlo1'), :up?
  end

  def test_global_ipv4_address_is_extracted
    assert_equal '10.0.0.128', link('wlo1').ipv4
  end

  def test_link_local_and_ipv6_addresses_are_ignored
    refute_includes links.map(&:ipv4), 'fe80::2643:a11b:df8e:c1d'
  end

  def test_lowest_metric_default_route_holder_is_marked
    assert_predicate link('enp0s13f0u1'), :default_route?
    refute_predicate link('wlo1'), :default_route?
  end

  def test_default_route_without_a_metric_outranks_a_metered_one
    route_json = '[{"dst":"default","dev":"wlo1"},' \
                 '{"dst":"default","dev":"enp0s13f0u1","metric":1019}]'

    assert_predicate link('wlo1', route_json: route_json), :default_route?
  end

  def test_non_default_routes_do_not_mark_a_holder
    route_json = '[{"dst":"10.0.0.0/24","dev":"wlo1","metric":1}]'

    assert(links(ADDR_JSON, route_json).none?(&:default_route?))
  end

  # operstate is the carrier, not the admin state: an enabled interface with
  # no carrier (disassociated wifi, unplugged cable) is up and must offer Down.
  def test_an_enabled_interface_without_carrier_is_up
    json = '[{"ifindex":2,"ifname":"wlo1","operstate":"DOWN","flags":["BROADCAST","MULTICAST","UP"],"addr_info":[]}]'

    assert_predicate links(json, '[]').first, :up?
  end

  def test_an_unknown_operstate_with_the_up_flag_is_up
    json = '[{"ifindex":3,"ifname":"enp0s13f0u1","operstate":"UNKNOWN","flags":["UP","LOWER_UP"],"addr_info":[]}]'

    assert_predicate links(json, '[]').first, :up?
  end

  def test_an_interface_without_the_up_flag_is_down_whatever_operstate_says
    json = '[{"ifindex":2,"ifname":"wlo1","operstate":"UP","flags":["BROADCAST"],"addr_info":[]}]'

    refute_predicate links(json, '[]').first, :up?
  end

  def test_interface_without_an_address_still_appears
    addr_json = '[{"ifindex":2,"ifname":"wlo1","operstate":"DOWN","addr_info":[]}]'
    down = links(addr_json, '[]').first

    assert_equal 'wlo1', down.name
    assert_nil down.ipv4
    refute_predicate down, :up?
  end

  def test_missing_operstate_is_unknown
    addr_json = '[{"ifindex":2,"ifname":"wlo1"}]'

    assert_equal 'unknown', links(addr_json, '[]').first.operstate
  end

  def test_malformed_json_yields_no_links
    assert_empty links('not json', '[]')
  end

  def test_malformed_route_json_leaves_links_without_a_default_holder
    assert(links(ADDR_JSON, 'not json').none?(&:default_route?))
  end

  def test_empty_input_yields_no_links
    assert_empty links('[]', '[]')
  end
end
