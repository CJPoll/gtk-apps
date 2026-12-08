# frozen_string_literal: true

module TypingTutor
  module Domain
    # A list of items of one kind. A run draws `sample` items from `items`
    # and types each `repeat` times in a row.
    Exercise = Struct.new(:kind, :title, :items, :sample, :repeat, keyword_init: true) do
      def self.from_h(hash)
        items = hash['items'].freeze
        new(kind: hash['kind'], title: hash['title'], items: items,
            sample: hash.fetch('sample', items.size), repeat: hash.fetch('repeat', 1))
      end
    end
  end
end
