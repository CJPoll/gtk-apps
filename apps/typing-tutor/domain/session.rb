# frozen_string_literal: true

require 'set'

module TypingTutor
  module Domain
    # The typing state machine for one run: :ready -> :running -> :finished.
    #
    # The target is the items joined by single spaces. A position is
    # [word_index, char_index]; char_index == word.length is the space after
    # the word. Stop on error: a wrong key is counted, the expected position
    # is marked errored and the cursor waits for the right key (no
    # backspace). Time is an argument, so the session never reads a clock.
    class Session
      ITEM = /\A[a-z]+\z/

      attr_reader :items, :target, :state, :errored, :keystrokes, :errors, :missed,
                  :started_at, :finished_at, :word_index, :char_index

      def initialize(items)
        raise ArgumentError, 'a run needs at least one item' if items.empty?

        bad = items.reject { |i| i.is_a?(String) && i.match?(ITEM) }
        raise ArgumentError, "items must be lower-case letters: #{bad.inspect}" unless bad.empty?

        @items = items.dup.freeze
        @target = items.join(' ').freeze
        @state = :ready
        @cursor = 0
        @word_index = 0
        @char_index = 0
        @errored = Set.new
        @keystrokes = 0
        @errors = 0
        @missed = Hash.new(0)
      end

      # char: a letter, " ", or nil (a spare key, always wrong).
      # Returns :correct, :error, or :ignored once finished.
      def type(char, at:)
        return :ignored if @state == :finished

        if @state == :ready
          @state = :running
          @started_at = at
        end
        @keystrokes += 1
        expected = @target[@cursor]
        return mark_error(expected) unless char == expected

        advance(at)
        :correct
      end

      # Characters typed correctly so far (spaces included).
      def typed_chars = @cursor

      def finished? = @state == :finished

      private

      def mark_error(expected)
        @errors += 1
        @errored << [@word_index, @char_index]
        @missed[expected] += 1
        :error
      end

      def advance(at)
        @cursor += 1
        if @char_index == @items[@word_index].length
          @word_index += 1
          @char_index = 0
        else
          @char_index += 1
        end
        return unless @cursor == @target.length

        @state = :finished
        @finished_at = at
      end
    end
  end
end
