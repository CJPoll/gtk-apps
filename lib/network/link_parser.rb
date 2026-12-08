# frozen_string_literal: true

require 'json'

module Network
  # Turns `ip -j addr show` and `ip -j route show default` output into Link
  # structs. Everything virtual is dropped: this machine runs ~16 docker
  # bridges plus their veth pairs, and none of them are user-manageable.
  module LinkParser
    # Kernel naming (net.ifnames): wl* for wireless, en* for wired ethernet.
    # Anything else is loopback, a bridge, a veth, or a tunnel.
    KIND_BY_PREFIX = { 'wl' => :wifi, 'en' => :ethernet }.freeze

    module_function

    # Both arguments are raw JSON strings; malformed output yields no links
    # rather than raising, because `ip` may be missing or mid-upgrade.
    def parse(addr_json, route_json = '[]')
      holder = default_route_holder(decode(route_json))

      decode(addr_json).filter_map do |entry|
        kind = classify(entry['ifname'])
        next unless kind

        build_link(entry, kind, holder)
      end
    end

    def classify(ifname)
      return nil unless ifname

      KIND_BY_PREFIX.each { |prefix, kind| return kind if ifname.start_with?(prefix) }
      nil
    end

    # The lowest metric wins; dhcpcd already prefers wired (1019) over
    # wifi (3002). A route with no metric is metric 0, the strongest of all.
    def default_route_holder(routes)
      defaults = routes.select { |route| route['dst'] == 'default' && route['dev'] }
      defaults.min_by { |route| route['metric'].to_i }&.fetch('dev')
    end

    def build_link(entry, kind, default_route_holder)
      name = entry['ifname']

      Link.new(
        name: name,
        kind: kind,
        operstate: (entry['operstate'] || 'unknown').downcase,
        ipv4: global_ipv4(entry['addr_info']),
        default_route: name == default_route_holder,
        flags: entry['flags']
      )
    end

    def global_ipv4(addr_info)
      addresses = addr_info || []
      address = addresses.find do |info|
        info['family'] == 'inet' && info['scope'] == 'global'
      end
      address && address['local']
    end

    def decode(json)
      parsed = JSON.parse(json.to_s)
      parsed.is_a?(Array) ? parsed : []
    rescue JSON::ParserError
      []
    end
  end
end
