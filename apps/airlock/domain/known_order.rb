# frozen_string_literal: true

module Airlock
  module Domain
    # The known-networks list as the user reorders it. The up/down buttons
    # answer "what is the new order", and the manager turns that order into a
    # dense run of wpa_supplicant priorities — the two concerns stay apart so
    # this one can be reasoned about without a daemon.
    #
    # The list is most-preferred first, so :up means toward index 0.
    module KnownOrder
      OFFSETS = { up: -1, down: 1 }.freeze

      module_function

      # Answers a new list with `id` moved one place, or an equal list when
      # the move is impossible: the id is absent, it is already at that end,
      # or the direction is not one we know.
      def move(ids, id, direction)
        reordered = ids.dup
        offset = OFFSETS[direction]
        from = reordered.index(id)
        return reordered unless offset && from

        to = from + offset
        return reordered unless to.between?(0, reordered.length - 1)

        reordered[from], reordered[to] = reordered[to], reordered[from]
        reordered
      end
    end
  end
end
