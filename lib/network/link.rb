# frozen_string_literal: true

module Network
  # A physical network interface: its kind, carrier state, address, and
  # whether it currently owns the default route.
  Link = Struct.new(
    :name,
    :kind,
    :operstate,
    :ipv4,
    :default_route,
    keyword_init: true
  ) do
    def up?
      operstate == 'up'
    end

    def default_route?
      !!default_route
    end

    def wifi?
      kind == :wifi
    end

    def ethernet?
      kind == :ethernet
    end
  end
end
