# frozen_string_literal: true

module TypingTutor
  module Domain
    # Checks lesson hashes (as loaded from lessons/<layout>/*.yaml) against the
    # format in ai-artifacts/typing-tutor/lesson-format.md. Shared by the app's
    # loader and the generator, which validates its own output before writing.
    #
    # Returns error strings, never raises: an empty list means valid. Every
    # error names the lesson and the field, so a hand edit is fixable from the
    # message alone.
    module LessonValidator
      SCHEMA_VERSION = 1
      ID = /\A\d{2}-[a-z0-9]+(?:-[a-z0-9]+)*\z/
      ITEM = /\A[a-z]+\z/
      KINDS = %w[combo word mixed].freeze

      module_function

      # One lesson on its own: shape, ranges, and every item typeable with
      # the lesson's `available` keys on this layout.
      def lesson_errors(hash, layout:)
        return ['lesson must be a mapping'] unless hash.is_a?(Hash)

        name = hash['id'].is_a?(String) ? hash['id'] : '(no id)'
        errors = header_errors(hash, layout) + key_errors(hash, layout) +
                 pass_errors(hash) + exercise_errors(hash)
        errors.map { |e| "#{name}: #{e}" }
      end

      # A whole series: each lesson, plus the rules that span lessons.
      # The key invariant: lesson N's `available` is exactly the union of the
      # `unlocks` of lessons 1..N, so no item ever needs a key not yet taught.
      def series_errors(hashes, layout:)
        return ['a lesson series must contain at least one lesson'] if hashes.empty?

        errors = hashes.flat_map { |h| lesson_errors(h, layout: layout) }
        return errors unless errors.empty?

        errors.concat(duplicate_errors(hashes))
        errors.concat(order_errors(hashes))
        errors.concat(cumulative_errors(hashes.sort_by { |h| h['order'] })) if errors.empty?
        errors
      end

      def header_errors(hash, layout)
        errors = []
        errors << "schema_version must be #{SCHEMA_VERSION}" unless hash['schema_version'] == SCHEMA_VERSION
        errors << 'id must look like NN-slug (e.g. 01-home-row)' unless hash['id'].is_a?(String) && hash['id'].match?(ID)
        errors << 'order must be a positive integer' unless hash['order'].is_a?(Integer) && hash['order'].positive?
        errors << "layout must be #{layout.id.inspect}" unless hash['layout'] == layout.id
        %w[title goal].each do |field|
          errors << "#{field} must be a non-empty string" unless hash[field].is_a?(String) && !hash[field].strip.empty?
        end
        errors
      end

      def key_errors(hash, layout)
        errors = []
        %w[unlocks available].each do |field|
          list = hash[field]
          unless letter_list?(list)
            errors << "#{field} must be a list of single letters"
            next
          end
          off = list - layout.letters
          errors << "#{field} has letters not on layout #{layout.id}: #{off.join(' ')}" unless off.empty?
          errors << "#{field} lists a letter twice" unless list.uniq.size == list.size
        end
        return errors unless errors.empty?

        missing = hash['unlocks'] - hash['available']
        errors << "available must include every unlocked letter (missing #{missing.join(' ')})" unless missing.empty?
        errors.concat(focus_errors(hash['focus'], hash['available']))
        errors
      end

      def focus_errors(focus, available)
        return ['focus must be a mapping with keys and fingers'] unless focus.is_a?(Hash)

        errors = []
        if letter_list?(focus['keys'])
          extra = focus['keys'] - available
          errors << "focus.keys must be available letters (not available: #{extra.join(' ')})" unless extra.empty?
        else
          errors << 'focus.keys must be a list of single letters'
        end
        fingers = focus['fingers']
        valid = Layout::HALVES.product(Layout::FINGERS).map { |h, f| "#{h}-#{f}" }
        unless fingers.is_a?(Array) && fingers.all? { |f| valid.include?(f) }
          errors << "focus.fingers must be a list of #{valid.first}..#{valid.last} style names"
        end
        errors
      end

      def pass_errors(hash)
        pass = hash['pass']
        return ['pass must be a mapping with min_accuracy and min_wpm'] unless pass.is_a?(Hash)

        errors = []
        acc = pass['min_accuracy']
        errors << 'pass.min_accuracy must be a number above 0 and at most 1' unless acc.is_a?(Numeric) && acc.positive? && acc <= 1
        wpm = pass['min_wpm']
        errors << 'pass.min_wpm must be a number of 0 or more' unless wpm.is_a?(Numeric) && !wpm.negative?
        errors
      end

      def exercise_errors(hash)
        exercises = hash['exercises']
        return ['exercises must be a non-empty list'] unless exercises.is_a?(Array) && !exercises.empty?

        available = letter_list?(hash['available']) ? hash['available'] : []
        exercises.each_with_index.flat_map { |ex, i| single_exercise_errors(ex, "exercises[#{i}]", available) }
      end

      def single_exercise_errors(ex, at, available)
        return ["#{at} must be a mapping"] unless ex.is_a?(Hash)

        errors = []
        errors << "#{at}.kind must be one of #{KINDS.join('|')}" unless KINDS.include?(ex['kind'])
        errors << "#{at}.title must be a string" unless ex['title'].nil? || ex['title'].is_a?(String)
        items = ex['items']
        unless items.is_a?(Array) && !items.empty?
          return errors << "#{at}.items must be a non-empty list"
        end

        items.each_with_index do |item, j|
          unless item.is_a?(String) && item.match?(ITEM)
            errors << "#{at}.items[#{j}] #{item.inspect} must be lower-case letters only"
            next
          end
          locked = item.chars.uniq - available
          errors << "#{at}.items[#{j}] #{item.inspect} uses locked keys: #{locked.join(' ')}" unless locked.empty?
        end
        sample = ex.fetch('sample', items.size)
        unless sample.is_a?(Integer) && sample.between?(1, items.size)
          errors << "#{at}.sample must be an integer from 1 to #{items.size} (the item count)"
        end
        repeat = ex.fetch('repeat', 1)
        errors << "#{at}.repeat must be a positive integer" unless repeat.is_a?(Integer) && repeat.positive?
        errors
      end

      def duplicate_errors(hashes)
        hashes.map { |h| h['id'] }.tally.select { |_, n| n > 1 }.keys.map { |id| "#{id}: id used by more than one lesson" }
      end

      def order_errors(hashes)
        orders = hashes.map { |h| h['order'] }.sort
        return [] if orders == (1..hashes.size).to_a

        ["lesson order must run 1..#{hashes.size} with no gaps or repeats (got #{orders.join(', ')})"]
      end

      def cumulative_errors(sorted)
        unlocked = []
        sorted.flat_map do |h|
          again = h['unlocks'] & unlocked
          unlocked |= h['unlocks']
          errors = []
          errors << "#{h['id']}: unlocks letters an earlier lesson already unlocked: #{again.join(' ')}" unless again.empty?
          unless h['available'].sort == unlocked.sort
            errors << "#{h['id']}: available must be exactly the letters unlocked by lessons 1..#{h['order']} " \
                      "(expected #{unlocked.sort.join}, got #{h['available'].sort.join})"
          end
          errors
        end
      end

      def letter_list?(list) = list.is_a?(Array) && list.all? { |l| l.is_a?(String) && l.match?(/\A[a-z]\z/) }

      private_class_method :header_errors, :key_errors, :focus_errors, :pass_errors, :exercise_errors,
                           :single_exercise_errors, :duplicate_errors, :order_errors, :cumulative_errors,
                           :letter_list?
    end
  end
end
