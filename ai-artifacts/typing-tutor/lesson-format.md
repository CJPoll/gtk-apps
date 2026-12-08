# Typing tutor data formats

**Kind: living normative document** for the typing tutor's data files. The
validators named below are the executable form of this document; where the
two differ, the code is wrong or this page is, and one gets fixed.

Four YAML formats, all under `apps/typing-tutor/`:

| File | Who writes it | Validated by |
|---|---|---|
| `layouts/<layout-id>.yaml` (layout) | a person, one per proposal | `Domain::Layout.errors` |
| `data/lesson-plan.yaml` (lesson plan) | a person | `Domain::LessonGenerator` (plan checks) |
| `lessons/<layout-id>/NN-slug.yaml` (lesson) | `bin/typing-tutor-lessons` only | `Domain::LessonValidator` |
| `keymaps/<keymap-id>.yaml` (keymap) | a person, one per physical keyboard | `Domain::Keymap.errors` (sailor builds it) |

All are parsed with `YAML.safe_load_file(path, aliases: true)`
(`Adapters::YamlFiles`); `~` is null. Every validator returns **all** errors
at once, each naming the file's id and the field (`01-home-row:
exercises[0].items[3] "zap" uses locked keys: z p`).

## The workflow

1. Edit `data/lesson-plan.yaml` (or add a layout file).
2. `bin/typing-tutor-lessons [--layout ID]` regenerates
   `lessons/<ID>/`, replacing every `*.yaml` there, and prints one summary
   line per lesson (unlocked keys, item count per exercise).
3. Commit the plan and the regenerated lessons together.
   `bin/typing-tutor-lessons --check` exits 1 when the committed lessons are
   stale against the plan, layout and corpus.

The lesson files are generated output and say so in their header. To add a
hand-written lesson or drill, add it to the plan with literal `items:` (see
below). Never edit the generated files directly: the next generation
overwrites them.

## Layout file

```yaml
schema_version: 1            # required, 1
id: 02-alternation           # required; names lessons/<id>/ and the progress record
name: Alternation first      # required; shown in the app
source: "..."                # optional; where the proposal came from
halves:                      # required: exactly left and right
  left:
    fingers: [pinky, ring, middle, index, index]  # one per column 0-4
    stretch_columns: [4]                          # optional, default []
    rows:                                         # exactly top, home, bottom
      top:    [x, ~, ~, j, ~]                     # 5 cells: a letter or ~ (spare)
      home:   [o, a, e, i, u]
      bottom: [g, k, y, h, ~]
  right:
    fingers: [index, index, middle, ring, pinky]
    stretch_columns: [0]
    rows: { top: [...], home: [...], bottom: [...] }
```

Rules: each cell is one lower-case letter `a`-`z` or `~`. Every letter
appears exactly once, and all 26 appear (a missing letter would make
words impossible to type). Fingers are `pinky|ring|middle|index`. Row numbers
in code are 0 bottom, 1 home, 2 top. A key's finger name is `<half>-<finger>`
(`left-index`).

To add another proposal from `~/dev/typing-tutor/ai-artifacts/proposals/`:
copy its two grids into a new `layouts/<NN-name>.yaml` (the geometry lines
stay the same; only the letters change), then run
`bin/typing-tutor-lessons --layout <NN-name>`.

## Lesson plan file

The recipe for a series. It never names a letter: lessons unlock keys by
position, and items come from the corpus by frequency, so one plan serves
every layout.

```yaml
schema_version: 1
lessons:                       # in order; becomes lesson 01, 02, ...
  - slug: bottom-index         # required, lower-case-words-with-dashes; unique
    title: "Bottom row: index fingers (%{new_keys})"   # required
    goal: Reach down to %{new_keys} with %{fingers}.   # required
    unlock:                    # optional; omit for a review/drill lesson
      rows: [bottom]           #   any of: top home bottom
      fingers: [index]         #   any of: pinky ring middle index
      halves: [left, right]    #   any of: left right
      stretch: false           #   true = stretch columns only, false = none
    pass: {min_accuracy: 0.93, min_wpm: 12}            # required
    exercises:                 # required, non-empty
      - kind: combo            # combo | word | mixed
        title: Three-letter combos
        source: three          # one of: words two three four
        # or  sources: [four, words]   (round-robin across sources)
        # or  items: [sit, tin]        (literal; checked against unlocked keys)
        filter:                # optional
          rank_from: 1         #   frequency rank band (1 = most common)
          rank_to: 1000
          min_length: 3
          max_length: 6
          alternating: true    #   every adjacent pair switches hands
          same_hand: true      #   every letter on one hand (not with alternating)
          require_new: true    #   default: true if the lesson unlocks keys
          contains_top:        #   keep items holding one of the `top` most frequent
            source: four       #   combos of `source` (two|three|four), ranked by the
            top: 10            #   table's counts; any position (e.g. the top 20
                               #   words with a top-10 four-letter combo: lesson 15)
        take: 30               # optional; keep the N most frequent after filtering
        sample: 10             # optional; items per run (capped at the item count)
        repeat: 2              # optional, default 1; times each item is typed in a row
        min_items: 5           # optional, default 5; fewer is a generation error
```

How a lesson is built:

1. **New keys** are the layout letters matching every `unlock` criterion,
   minus everything already unlocked. A lesson whose unlock selects no new
   letter on this layout is skipped, and the generator prints
   `skipped <slug>`. A layout whose spare keys empty out a stage still gets
   a valid series.
2. **Available keys** are all letters unlocked so far.
3. Each exercise's **items** are corpus entries, most frequent first, that
   pass the filter, use only available keys and, when `require_new`, contain
   at least one new key. With two or more new keys the items rotate across
   the new keys (the most frequent item with `j`, then with `m`, ...), so a
   rare letter is not crowded out. Then `take`.
4. Fewer than `min_items` items is an **error** naming the lesson, the
   exercise and the count. A thin pool never becomes a silently short lesson.

Placeholders `%{new_keys}` (letters, space-separated, layout order) and
`%{fingers}` (finger names) work in `title` and `goal`. YAML anchors
(`&name` / `*name`) may share an exercise list between lessons.

Unknown keys anywhere in the plan are errors, because a typo like
`rank_too` must not run as "no filter".

## Lesson file

Generated; one file per lesson, `lessons/<layout-id>/<id>.yaml`. File-name
order equals lesson order.

```yaml
schema_version: 1
id: 03-bottom-index            # NN-slug; equals the file name
order: 3                       # 1..N, no gaps or repeats across the series
layout: 02-alternation         # must equal the layout file's id
title: 'Bottom row: index fingers (h d)'
goal: Reach down with the index fingers to h d without leaving home.
unlocks: [h, d]                # letters new in this lesson (may be empty)
available: [o, a, e, i, u, v, t, s, "n", r, h, d]   # every letter usable here
focus:
  keys: [h, d]                 # highlighted on the keyboard (subset of available)
  fingers: [left-index, right-index]
pass:
  min_accuracy: 0.93           # 0 < x <= 1; fraction of keystrokes that were right
  min_wpm: 12                  # >= 0; (correct chars / 5) per minute
exercises:
  - kind: combo                # combo | word | mixed
    title: Three-letter combos # optional
    sample: 10                 # optional, 1..items.size, default items.size
    repeat: 2                  # optional, >= 1, default 1
    items: [the, ...]          # non-empty; each item is lower-case letters only
```

(`"n"` is quoted because YAML 1.1 reads a bare `n` as false. The dumper
quotes it for you.)

`Domain::LessonValidator.lesson_errors` checks one lesson: the fields above,
and that every item uses only `available` letters.
`LessonValidator.series_errors` also checks the rules across lessons:

- ids unique; `order` runs 1..N;
- **cumulative unlocks**: lesson N's `available` is exactly the union of
  `unlocks` of lessons 1..N, and no letter is unlocked twice. Together with
  the per-item check, no item ever needs a key not yet taught.

## Keymap file

Only used by the default input mode, `physical`. See design.md, *Keyboard
input*.

```yaml
schema_version: 1
id: qwerty-positions
halves:
  left:  {top: [24, 25, 26, 27, 28], home: [38, 39, 40, 41, 42], bottom: [52, 53, 54, 55, 56]}
  right: {top: [29, 30, 31, 32, 33], home: [43, 44, 45, 46, 47], bottom: [57, 58, 59, 60, 61]}
```

Each value is a GDK hardware keycode (Linux evdev code + 8) or `~` for a
position the board does not have. Rules: exactly two halves, three rows, and
five cells per row; integers 9-255 or `~`; no keycode used twice.
