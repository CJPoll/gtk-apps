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
    :flags,
    keyword_init: true
  ) do
    # Whether the interface is administratively up (the `UP` flag), which is
    # what `ip link set up|down` changes. operstate is only the carrier, so a
    # disassociated wifi interface or unplugged cable is up with no carrier.
    # Without flags (older captures) it falls back to operstate.
    def up?
      return flags.include?('UP') if flags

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
