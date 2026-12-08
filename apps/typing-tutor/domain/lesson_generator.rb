# frozen_string_literal: true

module TypingTutor
  module Domain
    # Turns a layout, the corpus and the lesson plan into a lesson series
    # (plain hashes in the lesson file format). Pure and deterministic: the
    # same inputs always give byte-identical lessons, so the committed files
    # can be regenerated and diffed.
    #
    # A thin pool is an error, never an empty or silently short lesson: an
    # exercise with fewer than `min_items` items raises Error naming the
    # lesson, the exercise and the pool size.
    module LessonGenerator
      class Error < StandardError; end

      Result = Struct.new(:lessons, :report, keyword_init: true)

      PLAN_SCHEMA_VERSION = 1
      LESSON_KEYS = %w[slug title goal unlock pass exercises].freeze
      UNLOCK_KEYS = %w[rows fingers halves stretch].freeze
      EXERCISE_KEYS = %w[kind title source sources items filter take sample repeat min_items].freeze
      FILTER_KEYS = %w[min_length max_length rank_from rank_to alternating same_hand require_new contains_top].freeze
      CONTAINS_TOP_KEYS = %w[source top].freeze
      COMBO_SOURCES = (Corpus::SOURCES - ['words']).freeze
      SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
      DEFAULT_MIN_ITEMS = 5

      module_function

      def generate(layout:, corpus:, plan:)
        problems = plan_errors(plan)
        raise Error, "invalid lesson plan: #{problems.join('; ')}" unless problems.empty?

        unlocked = []
        lessons = []
        report = []
        plan['lessons'].each do |spec|
          new_keys = spec['unlock'] ? unlock_letters(layout, spec['unlock']) - unlocked : []
          if spec['unlock'] && new_keys.empty?
            report << "skipped #{spec['slug']}: its unlock selects no letter this layout has not already unlocked"
            next
          end

          unlocked += new_keys
          lesson = build_lesson(spec, order: lessons.size + 1, layout: layout, corpus: corpus,
                                      new_keys: new_keys, available: unlocked.dup)
          report << summary_line(lesson)
          lessons << lesson
        end

        errors = LessonValidator.series_errors(lessons, layout: layout)
        raise Error, "generated lessons fail validation: #{errors.join('; ')}" unless errors.empty?

        Result.new(lessons: lessons, report: report)
      end

      # --- plan checks: unknown keys are typos, and a typo must not pass as
      # "no filter" --------------------------------------------------------
      def plan_errors(plan)
        return ['plan must be a mapping'] unless plan.is_a?(Hash)

        errors = []
        errors << "schema_version must be #{PLAN_SCHEMA_VERSION}" unless plan['schema_version'] == PLAN_SCHEMA_VERSION
        specs = plan['lessons']
        return errors << 'lessons must be a non-empty list' unless specs.is_a?(Array) && !specs.empty?

        slugs = specs.filter_map { |s| s['slug'] if s.is_a?(Hash) }
        slugs.tally.each { |slug, n| errors << "slug #{slug} is used more than once" if n > 1 }
        specs.each_with_index { |spec, i| errors.concat(lesson_spec_errors(spec, "lessons[#{i}]")) }
        errors
      end

      def lesson_spec_errors(spec, at)
        return ["#{at} must be a mapping"] unless spec.is_a?(Hash)

        at = "#{at} (#{spec['slug']})" if spec['slug']
        errors = unknown_keys(spec, LESSON_KEYS, at)
        errors << "#{at}.slug must be lower-case words joined by -" unless spec['slug'].is_a?(String) && spec['slug'].match?(SLUG)
        %w[title goal].each { |f| errors << "#{at}.#{f} must be a string" unless spec[f].is_a?(String) }
        errors << "#{at}.pass must be a mapping" unless spec['pass'].is_a?(Hash)
        if spec.key?('unlock')
          unlock = spec['unlock']
          if unlock.is_a?(Hash)
            errors.concat(unknown_keys(unlock, UNLOCK_KEYS, "#{at}.unlock"))
          else
            errors << "#{at}.unlock must be a mapping"
          end
        end
        exercises = spec['exercises']
        return errors << "#{at}.exercises must be a non-empty list" unless exercises.is_a?(Array) && !exercises.empty?

        exercises.each_with_index { |ex, i| errors.concat(exercise_spec_errors(ex, "#{at}.exercises[#{i}]")) }
        errors
      end

      def exercise_spec_errors(ex, at)
        return ["#{at} must be a mapping"] unless ex.is_a?(Hash)

        errors = unknown_keys(ex, EXERCISE_KEYS, at)
        given = %w[source sources items].select { |k| ex.key?(k) }
        errors << "#{at} needs exactly one of source, sources, items (got #{given.join(', ')})" unless given.size == 1
        Array(ex['source'] || ex['sources']).each do |src|
          errors << "#{at}: unknown source #{src.inspect} (#{Corpus::SOURCES.join('|')})" unless Corpus::SOURCES.include?(src)
        end
        filter = ex.fetch('filter', {})
        if filter.is_a?(Hash)
          errors.concat(unknown_keys(filter, FILTER_KEYS, "#{at}.filter"))
          errors << "#{at}.filter: alternating and same_hand exclude each other" if filter['alternating'] && filter['same_hand']
          errors.concat(contains_top_errors(filter['contains_top'], "#{at}.filter.contains_top")) if filter.key?('contains_top')
        else
          errors << "#{at}.filter must be a mapping"
        end
        errors
      end

      # contains_top: {source: four, top: 10} keeps only items holding one of
      # the `top` most frequent combos of `source` (by the table's counts).
      def contains_top_errors(spec, at)
        return ["#{at} must be a mapping with source and top"] unless spec.is_a?(Hash)

        errors = unknown_keys(spec, CONTAINS_TOP_KEYS, at)
        errors << "#{at}.source must be one of #{COMBO_SOURCES.join('|')}" unless COMBO_SOURCES.include?(spec['source'])
        errors << "#{at}.top must be a positive integer" unless spec['top'].is_a?(Integer) && spec['top'].positive?
        errors
      end

      def unknown_keys(hash, allowed, at)
        (hash.keys - allowed).map { |k| "#{at}: unknown key #{k.inspect} (allowed: #{allowed.join(', ')})" }
      end

      # --- building --------------------------------------------------------
      def unlock_letters(layout, unlock)
        layout.letters_where(rows: unlock['rows'], fingers: unlock['fingers'],
                             halves: unlock['halves'], stretch: unlock['stretch'])
      end

      def build_lesson(spec, order:, layout:, corpus:, new_keys:, available:)
        id = format('%<order>02d-%<slug>s', order: order, slug: spec['slug'])
        fingers = finger_names(layout, new_keys)
        vars = { new_keys: new_keys.join(' '), fingers: fingers.join(', ') }
        exercises = spec['exercises'].each_with_index.map do |ex, i|
          build_exercise(ex, lesson_id: id, index: i, layout: layout, corpus: corpus,
                             new_keys: new_keys, available: available)
        end
        {
          'schema_version' => LessonValidator::SCHEMA_VERSION,
          'id' => id,
          'order' => order,
          'layout' => layout.id,
          'title' => format(spec['title'], vars).strip,
          'goal' => format(spec['goal'], vars).strip,
          'unlocks' => new_keys,
          'available' => available,
          'focus' => { 'keys' => new_keys.dup,'fingers' => fingers },
          'pass' => {
            'min_accuracy' => spec['pass'].fetch('min_accuracy'),
            'min_wpm' => spec['pass'].fetch('min_wpm')
          },
          'exercises' => exercises
        }
      end

      # Fingers in a fixed order (left pinky .. right pinky), each once.
      def finger_names(layout, letters)
        keys = letters.map { |l| layout.key_for(l) }
        order = ->(k) { [Layout::HALVES.index(k.half), k.half == 'left' ? Layout::FINGERS.index(k.finger) : -Layout::FINGERS.index(k.finger)] }
        keys.sort_by(&order).map(&:finger_name).uniq
      end

      def build_exercise(ex, lesson_id:, index:, layout:, corpus:, new_keys:, available:)
        filter = ex.fetch('filter', {})
        require_new = filter.fetch('require_new', !new_keys.empty?)
        items =
          if ex['items']
            literal_items(ex['items'], lesson_id, index, available)
          else
            pools = Array(ex['source'] || ex['sources']).map do |src|
              pick(corpus.entries(src), filter: filter, layout: layout, available: available, corpus: corpus,
                                        new_keys: require_new ? new_keys : [], take: ex['take'])
            end
            interleave(pools).uniq
          end
        min_items = ex.fetch('min_items', DEFAULT_MIN_ITEMS)
        if items.size < min_items
          raise Error, "#{lesson_id} exercises[#{index}] (#{ex['title']}): only #{items.size} items " \
                       "fit its keys and filter (min_items #{min_items}); widen the filter or lower min_items"
        end

        sample = [ex.fetch('sample', items.size), items.size].min
        { 'kind' => ex.fetch('kind'), 'title' => ex['title'], 'sample' => sample,
          'repeat' => ex.fetch('repeat', 1), 'items' => items }.compact
      end

      # Hand-written items must obey the same key rule as generated ones.
      def literal_items(items, lesson_id, index, available)
        locked = items.reject { |item| item.chars.all? { |c| available.include?(c) } }
        return items.dup unless locked.any?

        raise Error, "#{lesson_id} exercises[#{index}]: literal items use keys not yet unlocked: #{locked.join(' ')}"
      end

      # Most frequent first. Filters apply in a fixed order, then `take`.
      def pick(entries, filter:, layout:, available:, new_keys:, take:, corpus:)
        set = available.to_h { |l| [l, true] }
        combos = top_combos(corpus, filter['contains_top'])
        chosen = entries.select do |e|
          text = e.text
          rank_ok?(e, filter) && length_ok?(text, filter) &&
            text.each_char.all? { |c| set[c] } &&
            (new_keys.empty? || new_keys.any? { |k| text.include?(k) }) &&
            hand_ok?(text, filter, layout) &&
            (combos.nil? || combos.any? { |c| text.include?(c) })
        end
        texts = balance(chosen.map(&:text), new_keys)
        take ? texts.first(take) : texts
      end

      # Round-robin across the new keys, each list in frequency order, so a
      # rare new letter (j beside m) is not crowded out by a common one.
      def balance(texts, new_keys)
        return texts if new_keys.size < 2

        interleave(new_keys.map { |k| texts.select { |t| t.include?(k) } }).uniq
      end

      # The `top` most frequent combos of a table (ranked by count, table
      # order breaking ties, as Corpus.parse_table ranks them); nil = no filter.
      def top_combos(corpus, spec)
        spec && corpus.entries(spec['source']).first(spec['top']).map(&:text)
      end

      def rank_ok?(entry, filter)
        entry.rank >= filter.fetch('rank_from', 1) && entry.rank <= filter.fetch('rank_to', Float::INFINITY)
      end

      def length_ok?(text, filter)
        text.length >= filter.fetch('min_length', 1) && text.length <= filter.fetch('max_length', Float::INFINITY)
      end

      # alternating: every adjacent pair switches hands (so no doubled letter).
      # same_hand: every letter on one hand.
      def hand_ok?(text, filter, layout)
        return true unless filter['alternating'] || filter['same_hand']

        hands = text.each_char.map { |c| layout.key_for(c).hand }
        return hands.each_cons(2).all? { |a, b| a != b } if filter['alternating']

        hands.uniq.size == 1
      end

      # Round-robin across sources so a mixed exercise alternates kinds.
      def interleave(pools)
        return pools.first if pools.size == 1

        longest = pools.map(&:size).max || 0
        (0...longest).flat_map { |i| pools.filter_map { |p| p[i] } }
      end

      def summary_line(lesson)
        counts = lesson['exercises'].map { |e| "#{e['title']} #{e['items'].size}" }.join(', ')
        "#{lesson['id']}: unlocks [#{lesson['unlocks'].join(' ')}]; #{counts}"
      end

      private_class_method :plan_errors, :lesson_spec_errors, :exercise_spec_errors, :contains_top_errors, :unknown_keys,
                           :unlock_letters, :build_lesson, :finger_names, :build_exercise, :literal_items,
                           :pick, :balance, :top_combos, :rank_ok?, :length_ok?, :hand_ok?, :interleave, :summary_line
    end
  end
end
