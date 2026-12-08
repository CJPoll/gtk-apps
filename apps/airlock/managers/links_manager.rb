# frozen_string_literal: true

module Airlock
  module Managers
    # Interface state for the panel: what links exist, whether they carry a
    # link, what address they hold, and which one owns the default route.
    #
    # The kernel does not push any of that, so this manager polls — the one
    # place in airlock that does, and only because there is nothing to
    # subscribe to. Everything else is event-driven.
    #
    # `link_control` has no default on purpose: it is the only privileged
    # collaborator in the app (`sudo -A ip link set`), and a manager that
    # silently acquired one would be a surprising thing to construct.
    class LinksManager
      include Callbacks

      REFRESH_SECONDS = 5

      # The links from the last refresh; empty until one happens.
      attr_reader :links

      def initialize(link_control:, links: Network::Links)
        @link_control = link_control
        @adapter = links
        @links = []
      end

      # Fires with the new Array of Network::Link whenever it differs from
      # the last one.
      def on_links_change(&block)
        register(:links_change, block)
      end

      # Fires with a human-readable message when a toggle or a read fails.
      def on_error(&block)
        register(:error, block)
      end

      def start(interval: REFRESH_SECONDS)
        return self if @timer

        refresh
        @timer = GLib::Timeout.add_seconds(interval) do
          refresh
          true
        end
        self
      end

      def stop
        GLib::Source.remove(@timer) if @timer
        @timer = nil
        self
      end

      # Publishes only on a real change: a five-second poll that rebuilt the
      # panel every tick would fight the pointer for no reason. Link structs
      # compare by value, so equality is the whole test.
      def refresh
        current = guard('reading the interfaces') { @adapter.all }
        return @links unless current && current != @links

        @links = current
        notify(:links_change, @links)
        @links
      end

      # Privileged and asynchronous: the adapter prompts through askpass and
      # answers from a waiting thread (via GLib::Idle), so the outcome arrives in the block rather
      # than as a return value. dhcpcd reconfigures on its own afterwards —
      # the panel only has to look again.
      def set_link(name, up:)
        guard("changing #{name}") do
          @link_control.set(name, up: up) do |success|
            notify(:error, "could not bring #{name} #{up ? 'up' : 'down'}") unless success
            refresh
          end
        end
        self
      end

      private

      def guard(action)
        yield
      rescue StandardError => e
        notify(:error, "#{action} failed: #{e.message}")
        nil
      end
    end
  end
end
