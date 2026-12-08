# frozen_string_literal: true

# Shared, in-memory test data for the typing tutor's domain tests: the
# proposal-02 layout as the hash its YAML file loads into, a tiny corpus,
# and a lesson hash builder. No files are read.
module TypingTutorFixtures
  module_function

  def layout_hash
    {
      'schema_version' => 1, 'id' => '02-alternation', 'name' => 'Alternation first',
      'halves' => {
        'left' => {
          'fingers' => %w[pinky ring middle index index], 'stretch_columns' => [4],
          'rows' => { 'top' => ['x', nil, nil, 'j', nil], 'home' => %w[o a e i u],
                      'bottom' => ['g', 'k', 'y', 'h', nil] }
        },
        'right' => {
          'fingers' => %w[index index middle ring pinky], 'stretch_columns' => [0],
          'rows' => { 'top' => %w[z m f b w], 'home' => %w[v t s n r], 'bottom' => %w[q d c p l] }
        }
      }
    }
  end

  def layout = TypingTutor::Domain::Layout.build(layout_hash)

  HOME = %w[o a e i u v t s n r].freeze

  def lesson_hash(overrides = {})
    {
      'schema_version' => 1, 'id' => '01-home-row', 'order' => 1, 'layout' => '02-alternation',
      'title' => 'Home row', 'goal' => 'Learn the home row.',
      'unlocks' => HOME.dup, 'available' => HOME.dup,
      'focus' => { 'keys' => HOME.dup, 'fingers' => %w[left-pinky right-index] },
      'pass' => { 'min_accuracy' => 0.92, 'min_wpm' => 10 },
      'exercises' => [{ 'kind' => 'combo', 'title' => 'Combos', 'sample' => 2, 'repeat' => 2,
                        'items' => %w[ion tion ent] }]
    }.merge(overrides)
  end

  # words: rank order; tables: name => [[combo, count], ...]
  def corpus(words: %w[the to in is on it not of and art], tables: nil)
    tables ||= {
      'two' => [%w[in 9], %w[on 8], %w[th 7], %w[st 6], %w[re 5], %w[at 4]],
      'three' => [%w[ion 9], %w[tio 8], %w[ent 7], %w[the 6], %w[ate 5], %w[ers 4], %w[sta 3]],
      'four' => [%w[tion 9], %w[atio 8], %w[ions 7], %w[ents 6], %w[inte 5], %w[nter 4]]
    }
    TypingTutor::Domain::Corpus.parse(
      words_text: words.join("\n"),
      tables: tables.transform_values { |rows| table_text(rows) }
    )
  end

  # The default keymap (keymaps/qwerty-positions.yaml) as its loaded hash.
  def keymap_hash
    {
      'schema_version' => 1, 'id' => 'qwerty-positions',
      'halves' => {
        'left' => { 'top' => [24, 25, 26, 27, 28], 'home' => [38, 39, 40, 41, 42], 'bottom' => [52, 53, 54, 55, 56] },
        'right' => { 'top' => [29, 30, 31, 32, 33], 'home' => [43, 44, 45, 46, 47], 'bottom' => [57, 58, 59, 60, 61] }
      }
    }
  end

  def keymap = TypingTutor::Domain::Keymap.build(keymap_hash)

  def table_text(rows)
    "| combination | count |\n|---|---|\n" + rows.map { |c, n| "| #{c} | #{n} |\n" }.join
  end
end
