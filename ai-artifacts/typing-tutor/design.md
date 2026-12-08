# Typing tutor: design

**Kind: design record** (dated 2026-12-07). It is the spec a sailor builds the
app from. Data formats are in `lesson-format.md` beside this file.

## What it is

A GTK4 + Ruby app at `apps/typing-tutor/`, beside bar, launcher, portland and
hypr-manager. It teaches one 3x5 split keyboard layout through a series of
lessons. Each lesson unlocks keys and drills combos and words that use only
the keys unlocked so far. Any lesson can be picked at any time; the list
marks each as passed, attempted or not yet taken. Ctrl+= and Ctrl+- (or the
A+ and A- buttons) change the text size. While you type:

- the **current item** (word or combo) is neon cyan, the **next two** are
  neon yellow, **errored characters** are neon red, and every other item is
  visible but muted;
- the **keyboard matrix** below the text shows both 3x5 halves with each
  key's letter, lights up every key while it is held down, and marks the
  lesson's new keys.

The lessons are YAML data generated from a layout file and the frequency
corpus by `bin/typing-tutor-lessons`. The layout is a swappable data file;
proposal 02 (*Alternation first*) is the default.

### Already built on this branch (by the architect)

The data path, so the lesson series could be generated and committed:

| File | Bucket | What |
|---|---|---|
| `apps/typing-tutor/domain/layout.rb` | Domain | `TypingTutor::Domain::Layout`: parses and validates a layout file |
| `apps/typing-tutor/domain/corpus.rb` | Domain | `Domain::Corpus`: parses the word list and combo tables |
| `apps/typing-tutor/domain/lesson.rb`, `exercise.rb` | Domain | the `Lesson` and `Exercise` structs the app uses |
| `apps/typing-tutor/domain/lesson_validator.rb` | Domain | `Domain::LessonValidator`: one lesson and series rules |
| `apps/typing-tutor/domain/lesson_generator.rb` | Domain | `Domain::LessonGenerator`: layout + corpus + plan to lessons |
| `apps/typing-tutor/adapters/yaml_files.rb` | Side Effects | reads YAML files into hashes |
| `apps/typing-tutor/adapters/corpus_files.rb` | Side Effects | reads `data/corpus/` |
| `apps/typing-tutor/adapters/lesson_files.rb` | Side Effects | reads and writes `lessons/<layout>/*.yaml` |
| `apps/typing-tutor/managers/lesson_builder.rb` | Managers | runs one generation |
| `apps/typing-tutor/tools/generate_lessons.rb`, `bin/typing-tutor-lessons` | Framework | the generator CLI (`--help`, `--layout`, `--check`) |
| `apps/typing-tutor/layouts/02-alternation.yaml` | data | the default layout |
| `apps/typing-tutor/keymaps/qwerty-positions.yaml` | data | default physical keymap |
| `apps/typing-tutor/data/lesson-plan.yaml` | data | the series recipe |
| `apps/typing-tutor/data/corpus/*` | data | copied corpus, with `SOURCE.md` |
| `apps/typing-tutor/lessons/02-alternation/*.yaml` | data | 23 generated lessons (lesson 15 added 2026-12-07) |
| `test/typing_tutor/**` | tests | 54 tests for all of the above |

The sailor builds everything else in this document: the session, scoring,
input, progress, the views and the app shell. The sailor reuses
`Layout`, `Lesson`, `LessonValidator`, `YamlFiles` and `LessonFiles` as they
are.

## How it plugs in beside the other apps

The typing tutor is its own app. Like hypr-manager, it is an ordinary tiled
window, not layer-shell. It shares only existing common code: `lib/gtk_kit`
(`GtkKit::Application`, `Stylesheet`, `Timers`) and the theme in
`assets/base.css`. It edits no other app.

- **Launcher:** `bin/typing-tutor`, a bash wrapper modelled on `bin/bar`:
  scrub `RUBYLIB`/`GEM_*`/`BUNDLE_*`, `cd` to the repo root, log to
  `logs/typing-tutor.log` (truncated per launch, with the start banner), then
  `exec /usr/bin/ruby -r bundler/setup apps/typing-tutor/main.rb "$@"`. No
  `LD_PRELOAD`, because it does not use layer-shell.
- **Zeitwerk:** `apps/typing-tutor/main.rb` defines `module TypingTutor; end`,
  pushes `lib/` (top level) and `apps/typing-tutor/` (namespace `TypingTutor`),
  inflects `ui => UI`, and **ignores `tools/` and `main.rb`** (the CLI
  scripts define no constant). It skips `GtkKit::LayerShell.load!`. It
  parses its own flags with `OptionParser` **before** GTK, then calls
  `Application.new(options).run([$PROGRAM_NAME])`. GApplication with
  `FLAGS_NONE` would reject `--layout` as an unknown option, which is why it
  must not see ARGV. The data directories (`data/`, `layouts/`, `lessons/`,
  `keymaps/`, `assets/`) hold no `.rb` file, so Zeitwerk ignores them.
- **Tests:** `test/typing_tutor/{domain,managers,adapters,ui}/*_test.rb`,
  Minitest. `test/test_helper.rb` already registers the app (done on this
  branch: `module TypingTutor; end`, `push_dir`, and ignoring `tools/` and
  `main.rb`). Shared fixtures are in `test/typing_tutor/support/fixtures.rb`.
  Run one file at a time: `ruby -Itest test/typing_tutor/domain/session_test.rb`.
- **Docs:** add a `typing-tutor` row to `README.md`'s app table and a bullet
  to `CLAUDE.md`'s *Project Overview*. No new system dependency.

Flags: `bin/typing-tutor [--layout ID] [--keymap ID] [--input physical|keysym]`.
Defaults: `02-alternation`, `qwerty-positions`, `physical`.

## Colours

The theme's own source of truth is `~/dev/custom/themes/base16-cyberpunk/scheme/base16-cyberpunk.yaml`,
and the widgets repo already carries the same values in
`assets/base.css` (its header palette and its rules). No widgets app defines
colour constants in Ruby: bar's colours exist only in CSS. So:

- the **keyboard matrix** is styled with CSS classes in
  `apps/typing-tutor/assets/typing-tutor.css`, layered over `assets/base.css`;
- the **text pane** needs colours inside Pango markup, which CSS cannot
  reach, so `apps/typing-tutor/ui/palette.rb` (`TypingTutor::UI::Palette`)
  holds the hex values. A test asserts every value appears in the CSS, so the
  two cannot drift. It moves to `lib/` only when a second app needs it (repo
  rule).

| Role | Hex | Theme name | Source files |
|---|---|---|---|
| Current word (neon teal) | `#00f3ff` | Neon Cyan, base0D | `assets/base.css` (*Neon Cyan, primary accent*); `themes/base16-cyberpunk/scheme/base16-cyberpunk.yaml` base0D; `hypr/themes/cyberpunk.yaml` `accent` |
| Next two words (neon yellow) | `#f1fa8c` | Neon Yellow, base08 | `assets/base.css` (*Yellow*); `base16-cyberpunk.yaml` base08 (*Neon Yellow*) |
| Errored characters (neon red) | `#ff0066` | Neon Red, base0F | `assets/base.css` (*Red: critical*); `base16-cyberpunk.yaml` base0F; `hypr/themes/cyberpunk.yaml` `bright.red` |
| Upcoming words (muted) | `#9b9dc7` | Muted purple, base04 | `base16-cyberpunk.yaml` base04; `hypr/themes/base16-cyberpunk.theme` `cached_mid` |
| Typed words (muted, dimmer) | `#5a5b7d` | Medium purple-gray, base03 | `base16-cyberpunk.yaml` base03; `base16-cyberpunk.theme` `inactive_fg` |
| Background | `#0a0e27` | Deep Dark, base00 | `assets/base.css`; `base16-cyberpunk.yaml` base00; `cyberpunk.yaml` `background` |
| Key cap fill / border | `#1a1b3d` / `#252847` | Dark Purple base01 / Lighter Purple base02 | `base16-cyberpunk.yaml`; `alacritty-cyberpunk.toml` |
| Key letter | `#e0e0ff` | Soft White, base05 | `assets/base.css` (*text*) |
| **Pressed key highlight** | `#ff00ff` | Neon Magenta, base09 | `assets/base.css` (*secondary accent*); `base16-cyberpunk.yaml` base09 |
| Lesson's new keys (outline) | `#599cff` | Electric Blue, base0B | `assets/base.css` (*highlights*) |

Notes on the theme files:

- **There is no "teal" in the theme.** Neon Cyan `#00f3ff` is the closest
  colour, and it is the accent everywhere (the cursor, titles, the active
  workspace). Default: cyan. (Question 4.)
- **The theme files disagree about the name "Neon Red".**
  `alacritty-cyberpunk.toml` and `hypr/themes/cyberpunk.yaml` put `#f1fa8c`
  in the ANSI *red* slot, and the Alacritty comment calls it "Neon Red". It
  is visibly yellow, and the base16 scheme calls it *Neon Yellow*. The real
  neon red is `#ff0066`, which is base0F and the bright red. This design
  follows the base16 scheme's names.
- Pressed keys use magenta rather than cyan, yellow or red, so a pressed key
  never reads as "current", "next" or "error".
- Muted is two shades: upcoming items in `#9b9dc7`, readable so you can read
  ahead, and already-typed items in the dimmer `#5a5b7d`. Errored characters
  stay red in typed words, so the run's mistakes stay visible until it ends.

## The five buckets, in Ruby, in this repo

Cody's 5-bucket architecture (`~/dev/custom/ai/docs/reference/architecture.md`)
maps onto this repo's existing four app directories plus the app shell. This
repo's `CLAUDE.md` names four buckets (`ui/ adapters/ domain/ managers/`). The
fifth, Framework, is the shell every app already has (`main.rb`,
`application.rb`, `window.rb`), named here so the dependency rules can be
checked.

| Bucket | Ruby home in `apps/typing-tutor/` | Constant prefix | Holds |
|---|---|---|---|
| **Framework** | `main.rb`, `application.rb`, `window.rb`, `tools/*.rb`, `bin/typing-tutor*` | `TypingTutor::Application`, `TypingTutor::Window` | GTK lifecycle, `Gtk::EventControllerKey` handlers, argv. Turns GTK events into plain `Domain::KeyEvent`s and calls the manager. |
| **UI Components** | `ui/` | `TypingTutor::UI::*` | GTK widgets. They render a snapshot a manager returned, and expose `on_*:` callbacks the Window binds. |
| **Side Effects** | `adapters/` | `TypingTutor::Adapters::*` | YAML and JSON files, the clock. Plain data in, plain data or domain objects out. |
| **Domain** | `domain/` | `TypingTutor::Domain::*` | Pure Ruby with no GTK, no IO and no `Time.now`. Time and randomness are arguments. |
| **Managers** | `managers/` | `TypingTutor::Managers::*` | Orchestrate adapters and domain for a use case; return domain snapshots. |

Dependency direction (an arrow means "may call"; nothing else is allowed):

```mermaid
flowchart LR
  F[Framework<br/>main.rb, Application, Window, tools/] --> M[Managers]
  F --> U[UI Components]
  F --> D[Domain]
  U --> U
  U --> D
  M --> S[Side Effects<br/>adapters/]
  M --> D
  S --> D
  D --> D
```

- UI never calls a manager or an adapter. A button or key event goes to the
  Window, which calls the manager. That is the repo's `on_click:` callback
  contract.
- Domain never sees GTK, a file, the clock or `Random` unless they are
  passed in. Every GTK value is turned into a plain struct at the Window.
- Every outer effect the manager uses (files, clock, randomness) is
  injected through its constructor, so tests pass fakes.

## Module plan

New files the sailor writes (`apps/typing-tutor/` prefix omitted). Each one is
one constant, so Zeitwerk loads it.

### Domain (pure)

| File / constant | Responsibility | Public API |
|---|---|---|
| `domain/key_event.rb` `KeyEvent` | One keyboard event in plain terms | `Struct(:keycode, :char, :special, :ctrl, :alt)`. `char`: the letter the OS produced (`"a"`..`"z"`) or nil. `special`: `:space`, `:escape`, `:return` or nil |
| `domain/keymap.rb` `Keymap` | Physical keymap file: keycode to grid position | `Keymap.errors(hash)`, `Keymap.build(hash)` (raises `Keymap::Invalid`), `#position_for(keycode)` returns `[half, row, column]` or nil |
| `domain/key_input.rb` `KeyInput` | Turn a `KeyEvent` into what the session should do | `KeyInput.translate(event, mode:, layout:, keymap:)` returns `Action(kind:, char:, position:)`, `kind` one of `:type`, `:abort`, `:confirm`, `:ignore` |
| `domain/keyboard_state.rb` `KeyboardState` | Which keys are held; key-repeat detection | `#press(keycode, position)` returns `:new` or `:repeat`; `#release(keycode)`; `#clear`; `#pressed_positions` |
| `domain/drill.rb` `Drill` | One run's items from a lesson | `Drill.build(lesson, rng:)` returns an `Array<String>` |
| `domain/session.rb` `Session` | The typing state machine (below) | `Session.new(items)`, `#type(char, at:)`, readers |
| `domain/scoring.rb` `Scoring` | WPM, accuracy, most-missed keys | `Scoring.wpm`, `Scoring.accuracy`, `Scoring.result(session, lesson)`, `Scoring.live(session, now:)` |
| `domain/text_spans.rb` `TextSpans` | What to colour: item roles and errored characters | `TextSpans.window(session, before: 8, after: 40)` returns `Array<WordSpan>` |
| `domain/keyboard_view.rb` `KeyboardView` | What each key cap shows | `KeyboardView.build(layout:, lesson:, pressed:)` returns rows of `KeyCap` |
| `domain/progress.rb` `Progress` | Each lesson's status (passed, attempted, untaken) and best scores | `Progress.empty`, `.from_h`, `#to_h`, `#record(layout_id, lesson_id, result)` returns a new Progress, `#statuses(layout_id, lessons)` |
| `domain/font_scale.rb` `FontScale` | The text size: a percent (default 100, step 10, 70 to 180), immutable | `FontScale.default`, `.from_h`, `#to_h`, `#zoom_in`, `#zoom_out`, `#reset`, `#px(base)`, `#at_max?`, `#at_min?` |
| `domain/snapshot.rb` `Snapshot` | Everything the window renders, as one value | `Struct(:screen, :lessons, :lesson, :spans, :keyboard, :stats, :result, :message, :font_scale)` |

Already present: `Layout`, `Corpus`, `Lesson`, `Exercise`, `LessonValidator`,
`LessonGenerator`. Nested structs (`Action`, `WordSpan`, `KeyCap`,
`Result`, `LessonStatus`) are defined inside their owner's file
(`KeyInput::Action`, ...), the same way `Layout::Key` is.

### Side Effects

| File / constant | Responsibility |
|---|---|
| `adapters/yaml_files.rb` (present) | `YamlFiles.read(path)`; a missing or invalid file raises `YamlFiles::Error` naming the path |
| `adapters/lesson_files.rb` (present) | `#read_all(layout_id)` returns hashes in lesson order |
| `adapters/progress_store.rb` `ProgressStore` | `ProgressStore.new(path)`. `#load` returns a hash, or nil when no file exists; raises `ProgressStore::Corrupt` on unreadable JSON. `#save(hash)` writes atomically (temp file in the same dir, then `File.rename`), mode 0600, dir created on first save. The Window passes the path: `${XDG_STATE_HOME:-~/.local/state}/typing-tutor/progress.json`. |
| `adapters/settings_store.rb` `SettingsStore` | a `ProgressStore` for `settings.json` (same atomic write, same `Corrupt`): `${XDG_STATE_HOME:-~/.local/state}/typing-tutor/settings.json`, `{"schema_version": 1, "font_percent": 120}` |
| `adapters/monotonic_clock.rb` `MonotonicClock` | `#now` returns `Process.clock_gettime(Process::CLOCK_MONOTONIC)` in seconds |

### Managers

`managers/tutor.rb` `Tutor`, the one use-case orchestrator:

```ruby
Tutor.new(layout_id:, keymap_id:, input_mode:, yaml:, lesson_files:, progress_store:,
          settings_store:, clock:, rng:, app_root:)
#start            -> Snapshot  # loads layout, keymap, lessons (validated), progress
#choose(lesson_id) -> Snapshot # new Drill + Session; any lesson may be chosen, an unknown id is refused
#key_down(event)  -> Snapshot  # KeyboardState, KeyInput, Session; on finish: score, record, save
#key_up(event)    -> Snapshot
#release_all      -> Snapshot  # window lost focus: clear held keys
#abort            -> Snapshot  # back to the lesson list, run discarded
#zoom_in / #zoom_out / #zoom_reset -> Snapshot  # text size; saved to settings.json on change
#retry / #next    -> Snapshot  # from the result screen
#snapshot         -> Snapshot  # live stats; reads clock.now
```

Load failures never look like "no lessons". A missing lesson directory, a
validator error or a bad layout or keymap file gives `screen: :error` and a
`message` that names the file and says what to run
(`no lessons for layout 01-balanced: run bin/typing-tutor-lessons --layout 01-balanced`).
A corrupt progress file gives an error banner on the lesson list. The run
continues with saving **disabled**, so the bad file is never overwritten
with empty progress.

`managers/lesson_builder.rb` (present) is the generator's manager.

### UI Components (`ui/`)

| Constant | Widget | Contract |
|---|---|---|
| `UI::Palette` | constants only | the hex values in the colour table |
| `UI::TextPane` | `Gtk::Label` (wrap, monospace, 28px) in a `Gtk::Box` | `#render(spans)` builds Pango markup from `WordSpan`s, escaping text with `GLib::Markup.escape_text` |
| `UI::KeyboardMatrix` | two `Gtk::Grid`s (3x5) of `UI::KeyCap` | `#render(keyboard_view)` |
| `UI::KeyCap` | `Gtk::Label` in a `Gtk::Box` | toggles CSS classes `pressed`, `locked`, `focus`, `spare` |
| `UI::StatsBar` | `Gtk::Box` of labels | `#render(stats)`: WPM, accuracy, errors, progress through the run |
| `UI::LessonList` | `Gtk::ListBox` | `#render(statuses)`, `#render(statuses, current_id:)`, `on_choose: ->(id) {}`; every row is choosable; each shows a mark, a word and a colour (`✓ passed`, `○ attempted`, `· not yet taken`) plus best WPM and accuracy once it has runs; the lesson just left stays highlighted |
| `UI::FontCss` | pure CSS builder | `FontCss.build(font_scale)`: every text size and the key-cap size, derived from the stylesheet's base sizes; the Window loads it over the static sheets |
| `UI::ZoomShortcuts` | pure keysym map | Ctrl+= / Ctrl++ / keypad + zoom in, Ctrl+- / keypad - zoom out, Ctrl+0 reset |
| `UI::ResultPanel` | `Gtk::Box` | `#render(result)`, `on_retry:`, `on_next:`, `on_lessons:` |

### Framework

- `application.rb`: `TypingTutor::Application < GtkKit::Application`,
  app id `com.example.TypingTutor` (matching the others), stylesheets
  `base.css` + `apps/typing-tutor/assets/typing-tutor.css`, re-activation
  presents the existing window (copy hypr-manager's `on_activate`).
- `window.rb`: `TypingTutor::Window < Gtk::Window`, `include GtkKit::Timers`.
  It builds the `Tutor` with the real adapters, a `Gtk::Stack` with pages
  `lessons`, `drill` (title, `StatsBar`, `TextPane`, `KeyboardMatrix`,
  `ResultPanel`) and `error`, and wires the key controller (next section).
  `every_ms(250) { render(@tutor.snapshot) }` runs only while a run is
  running. A render function maps a `Snapshot` onto the page.

## Keyboard input

### Decision: map physical positions (default), with a letter mode for later

Two ways to know which grid key was pressed:

1. **Letter (`keysym`) mode:** trust the OS. The OS layout (or the board's
   firmware) must already produce the proposal's letters. The app reads the
   letter and looks up its key in the layout.
2. **Physical mode:** ignore the letter. Read the key's hardware keycode,
   look its grid position up in a keymap file, and take the letter the
   *layout file* puts at that position.

**Default: physical.** Cody has not picked a layout yet. Physical mode lets
Cody practise any proposal on the keyboard they have today, with no firmware
flash, no XKB layout and no system change. Switching proposals is
`--layout 03-few-same-finger`. The matrix highlight is about positions
anyway, so this mode is the most direct. The hardware keycode is read before
any OS layout applies (the GDK keycode is the evdev code + 8, the same under
Wayland and X11), so it is stable whatever the desktop's layout is.

**Kept: `--input keysym`.** Once the chosen layout is flashed to the board,
physical mode would map the new firmware's codes to the wrong places.
Letter mode is the right one from then on. It is one small branch in
`KeyInput.translate`, so it costs almost nothing to keep.

The default keymap, `keymaps/qwerty-positions.yaml`, is the QWERTY letter
block (left `qwert/asdfg/zxcvb`, right `yuiop/hjkl;/nm,./`). That is what a
3x5 board sends with QWERTY firmware, and what a standard keyboard's alpha
block sends. Another board gets its own keymap file. (Question 1.)

### The event path under GTK4

```mermaid
sequenceDiagram
  participant G as GTK main loop
  participant W as Window (Framework)
  participant T as Managers::Tutor
  participant KS as Domain::KeyboardState
  participant KI as Domain::KeyInput
  participant S as Domain::Session
  participant SC as Domain::Scoring / Progress
  participant P as Adapters::ProgressStore
  participant C as Adapters::MonotonicClock
  participant V as Domain::TextSpans / KeyboardView
  participant U as UI::TextPane / KeyboardMatrix
  G->>W: key-pressed(keyval, keycode, state)
  W->>W: KeyEvent.new(keycode, char from Gdk.keyval_to_unicode, special from keyval, ctrl/alt from state)
  W->>T: key_down(event)
  T->>KS: press(keycode, keymap position)
  KS-->>T: :new or :repeat (repeat: return snapshot, nothing typed)
  T->>KI: translate(event, mode, layout, keymap)
  KI-->>T: Action(:type, char, position)
  T->>C: now
  T->>S: type(char, at: now)
  S-->>T: :correct / :error / :ignored
  alt session finished
    T->>SC: Scoring.result(session, lesson); progress.record(...)
    T->>P: save(progress.to_h) (skipped if saving disabled)
  end
  T->>V: TextSpans.window(session); KeyboardView.build(layout, lesson, pressed)
  T-->>W: Snapshot
  W->>U: render(snapshot parts)
  W-->>G: true (event handled, stops propagation)
```

Every arrow obeys the bucket rules: Framework calls the Manager and UI; the
Manager calls Domain and Side Effects; UI only receives domain values.

GTK details the sailor must get right (manual check only):

- One `Gtk::EventControllerKey` on the **window**, with
  `propagation_phase = :capture`. Otherwise a focused button eats Space or
  Return before the drill sees them. Handlers: `key-pressed |_, keyval, keycode, state|`
  returns `true` when the tutor used the event; `key-released` releases it.
- `special` comes from comparing `keyval` with `Gdk::Keyval::KEY_space`,
  `KEY_Escape`, `KEY_Return`/`KEY_KP_Enter`. `char` is
  `Gdk.keyval_to_unicode(keyval)`, kept only when it is `a`-`z` (`A`-`Z` is
  downcased). `ctrl`/`alt` come from `state` (`Gdk::ModifierType::CONTROL_MASK`, `ALT_MASK`).
- **Focus loss**: on the window's `notify::is-active` going false, call
  `tutor.release_all`. A key released while another window has focus never
  sends `key-released`, and the key would otherwise stay lit.
- **Key repeat**: GTK sends a repeated `key-pressed` for a held key.
  `KeyboardState#press` returns `:repeat` for a keycode already down, and
  the tutor drops it, so holding a key is one keystroke, not a burst of
  errors.

`KeyInput.translate` rules, in order:

1. `ctrl` or `alt` held: `:ignore` (leave shortcuts alone).
2. `special: :escape`: `:abort`. `special: :return`: `:confirm` (used on the
   result screen).
3. `special: :space`: `:type` with `" "`. Space is on a thumb key, not on the
   3x5 grid, so it is read from the keyval in both modes.
4. Physical mode: `keymap.position_for(keycode)`. If nil (a key off the
   grid, such as F-keys or arrows): `:ignore`. Otherwise
   `layout.key_at(*position)`, then `:type` with its letter. A **spare** key
   gives `:type` with `char: nil`, which the session counts as a wrong key.
5. Letter mode: `char` in `a`-`z` gives `:type` with that letter and its
   layout position. Anything else: `:ignore`.

## The session state machine

Algorithm (flowchart; no modules):

```mermaid
flowchart TD
  A[Lesson chosen: any lesson, any time] --> B[Build the run: per exercise, sample items, repeat each]
  B --> R[State READY: text shown, clock not started]
  R --> K[Key event]
  K --> I{Translate}
  I -- ignore or repeat --> R2[No change]
  I -- abort --> Q[Discard the run, back to the list]
  I -- type --> T{State READY?}
  T -- yes --> T1[Start the clock at this keystroke; state RUNNING]
  T -- no --> C
  T1 --> C{Typed char equals expected char?}
  C -- yes --> D[Advance one position; count keystroke]
  C -- no --> E[Count keystroke and error; mark this position errored; record the missed char; do NOT advance]
  E --> K
  D --> F{Past the last char?}
  F -- no --> K
  F -- yes --> G[State FINISHED: stop the clock; score]
  G --> H{accuracy >= min_accuracy AND wpm >= min_wpm?}
  H -- yes --> P[Record pass and best scores: the lesson shows as passed]
  H -- no --> N[Record the attempt and best scores: the lesson shows as attempted]
  P --> S[Save progress, unless saving is disabled]
  N --> S
  S --> O[Result panel: Retry / Next if passed / Lessons]
```

There is no protected operation in this app (see *Access control*), and no
gate in the algorithm: any lesson can be chosen at any time. Only an unknown
lesson id is refused, in the manager (`Tutor#choose`).

**The target** is the run's items joined by single spaces, with no trailing
space. A position is `[word_index, char_index]`, where `char_index ==
word.length` means the space after the word.

**What an error means for advancing: stop on error.** A wrong key is
counted, the expected character is marked errored (red), and the cursor
stays put until the right key is typed. There is no backspace. It has
nothing to fix, so Backspace is ignored. Why: this is motor training for a
new layout, so the right finger has to make the right motion before moving
on; it is the simplest state machine (no wrong-letter buffer, no
correction path); and accuracy has one clear meaning. A position that took
several wrong tries is still one red character, but each wrong try counts.
(Question 2 offers the monkeytype-style alternative.)

`Session` API:

```ruby
s = Domain::Session.new(%w[sit tin])   # ArgumentError on an empty list or a non-letter item
s.state            # :ready | :running | :finished
s.type("s", at: 10.0)   # -> :correct | :error | :ignored (ignored once finished)
s.type(nil, at: 10.1)   # a spare key: always :error
s.word_index; s.char_index; s.target
s.errored          # Set of [word_index, char_index]
s.keystrokes; s.errors
s.missed           # Hash expected_char => count (" " for a missed space)
s.started_at; s.finished_at
```

## Scoring

- **Accuracy** = (keystrokes - errors) / keystrokes, and 1.0 before any
  keystroke. Under stop-on-error, the correct keystrokes are exactly the
  target length.
- **WPM** = (correct characters / 5) / minutes, with spaces counted as
  characters (the usual definition). Minutes = (finished_at - started_at) / 60,
  timed from the first keystroke, not from when the text was shown.
  0 seconds gives 0.0 WPM, never a division by zero.
- **Live** (during a run): `Scoring.live(session, now:)` uses the characters
  typed so far and `now - started_at`.
- **Result**: `Result(wpm:, accuracy:, errors:, most_missed:, passed:)`.
  `most_missed` is the top 3 of `missed` by count, ties broken by the
  character. `passed` is `lesson.passed_by?(accuracy:, wpm:)` (present).

## Progress, lesson status and text size

- Every lesson can be chosen at any time, in any order; nothing is locked.
  The lesson list shows each lesson's status, as a mark and a word as well as
  a colour: **passed** (a run met the lesson's bar, set once and never
  unset), **attempted** (runs recorded, none passed) or **untaken** (no
  runs). The pass bar is the lesson's own `min_accuracy` and `min_wpm`.
- "Unlock" in the lesson plan and lesson format means *keys* a lesson adds to
  the keyboard, never a gate on choosing the lesson.
- Stored per layout, so a new layout starts fresh:

```json
{"schema_version": 1,
 "layouts": {"02-alternation": {"lessons": {
   "01-home-row": {"passed": true, "runs": 5, "best_wpm": 23.4, "best_accuracy": 0.97}}}}}
```

- Progress for a lesson id that no longer exists (after a plan edit renamed
  a slug) is kept in the file but ignored. A renamed slug therefore loses
  its pass. That is acceptable for a personal tool, and the slug is the
  stable name to keep.
- `Progress#record` keeps the best WPM and best accuracy separately, counts
  runs, and sets `passed` once (never unsets it).
- The text size is a separate setting, `FontScale` (a percent from 70 to 180,
  default 100, step 10), kept in `settings.json` beside `progress.json` and
  restored on start. Ctrl+= (also Ctrl++ and keypad +) enlarges, Ctrl+- (and
  keypad -) shrinks, Ctrl+0 resets, and A-, percent and A+ buttons in the
  title bar do the same. The shortcuts are taken before the lesson sees the
  key, so they are never typed input. One `UI::FontCss` provider scales the
  typing text, stats, key caps, lesson list and result panel together. A
  corrupt settings file gives the default size and a banner, and is never
  overwritten.

## What `TextSpans` returns

`WordSpan = Struct(:text, :role, :errored, :cursor)`:

- `role`: `:done` (already typed), `:current`, `:next` (the two items after
  the current one), `:upcoming` (everything later). After the run finishes,
  every span is `:done`.
- `errored`: the sorted char indices marked errored. Index `text.length`
  means the space after the item.
- `cursor`: the char index in the current item (nil for the others).
- `window(session, before: 8, after: 40)` returns only the spans from 8 items
  back to 40 items ahead, so a long run never renders hundreds of words.

`UI::TextPane` turns this into markup: `:done` in `#5a5b7d`, `:current` in
`#00f3ff` (the cursor character underlined, typed characters bold), `:next`
in `#f1fa8c`, `:upcoming` in `#9b9dc7`. Errored characters are `#ff0066` in
any role. An errored space is drawn as a red `·`.

## Access control

Established as **public: there is no protected operation**. This is a
single-user desktop app. It runs as the logged-in user, opens no socket,
and has no other principal. It reads only data in the repo and writes only
`$XDG_STATE_HOME/typing-tutor/progress.json` and `settings.json`, created with mode 0600 in the
user's own state directory. No authorization check exists or is needed.
Lessons are not gated: the status labels are feedback, not access control.

## Testing: what is automated and what is checked by hand

Automated, with no display, in TDD order. The order is the build order:

1. **Domain** (pure; no fakes needed): `KeyEvent`, `Keymap`, `KeyInput`,
   `KeyboardState`, `Drill`, `Session`, `Scoring`, `TextSpans`,
   `KeyboardView`, `Progress`. Time is an argument (`at:`, `now:`) and
   randomness is an injected `Random.new(seed)`.
2. **Managers**, with every adapter replaced by a fake: `Tutor` gets a fake
   `yaml` (a hash of path to data), a fake `lesson_files`, a fake
   `progress_store` that records saves and can raise `Corrupt`, a
   `FakeClock` whose `now` the test sets, and a seeded `Random`. No real
   file, clock or GTK.
3. **Adapters**, alone: `ProgressStore` against a temp directory (atomic
   write, mode 0600, `Corrupt` on bad JSON, nil when absent).
   `MonotonicClock` is too thin to test.
4. **UI**: `UI::Palette` values all appear in the CSS (a data check; it does
   not load GTK). Widgets are not unit-tested.

Rules (Cody's): no load or stress tests; no `sleep` or wall-clock waits
(the clock is a fake); no unmocked happy-path manager test (every manager
test fakes every adapter); no `ENV` mutation in tests (the store takes its
path as an argument).

**Checked by hand only** (needs a display and a keyboard): the colours on
screen; the matrix lighting and clearing as keys go down and up; focus loss
clearing held keys; key repeat not producing errors; Space and Return not
activating a focused button; the real keycodes of Cody's board matching the
keymap; long runs scrolling the text window; and the window on a
4K monitor and a laptop.

## Test matrix

Tests marked *(present)* exist on this branch and pass. The rest are the
sailor's, written before the code they prove.

## test/typing_tutor/domain/layout_test.rb *(present)*

### Layout.build/1, #key_for/1, #key_at/3, #letters_where/1, Layout.errors/1

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | keys carry half, row, column, finger, stretch | layout: proposal 02 | `u`: left, row 1, col 4, index, stretch; `r` finger `right-pinky` | Happy Path |
| 2 | rows numbered bottom 0, home 1, top 2 | letters: g, o, x | rows 0, 1, 2 | Happy Path |
| 3 | spare keys have a position and no letter | position: left, 2, 1 | `letter == nil`; 30 keys, 26 letters | Happy Path |
| 4 | selects letters by row, finger, stretch | rows: home; bottom+index+no stretch; stretch only | `oaeiuvtsnr`; `h d`; `u z v q` | Control Flow Decisioning |
| 5 | valid layout has no errors | hash: proposal 02 | `[]` | Validation |
| 6 | duplicated letter and the missing one both reported | top-left `x` replaced by `o` | "letter o appears more than once", "letters missing from the layout: x" | Validation |
| 7 | row of wrong width | right home: 4 cells | "halves.right.rows.home must have 5 entries" | Validation |
| 8 | unknown finger and non-letter cell | finger `thumb`; cell `;` | errors on `halves.left.fingers` and `rows.top[1] ";"` | Validation |
| 9 | missing half and wrong schema | `schema_version: 2`; halves: left only | both errors | Validation |
| 10 | build raises with the errors | id: `""` | `Layout::Invalid` matching "id must be a non-empty string" | Error Handling |

## test/typing_tutor/domain/corpus_test.rb *(present)*

### Corpus.parse_words/1, Corpus.parse_table/1, Corpus.parse/2, #entries/1

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | words keep their source rank; noise dropped | `the a rss Of co-op art` | `[the,1] [of,4] [art,6]` | Happy Path |
| 2 | table ranked by count, table order breaks ties | rows: on 5, in 9, at 5 | in 1, on 2, at 3 | Control Flow Decisioning |
| 3 | entries per source; unknown source raises | `words`, `four`, `five` | `the`; `tion`; ArgumentError | Error Handling |
| 4 | a missing or empty table is an error | table four absent; table two empty | `Corpus::Invalid` ("combo table two has no rows") | Error Handling |

## test/typing_tutor/domain/lesson_validator_test.rb *(present)*

### LessonValidator.lesson_errors/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | valid lesson | home-row lesson | `[]` | Happy Path |
| 2 | item with a locked key | items: `sit zap` | `01-home-row: exercises[0].items[1] "zap" uses locked keys: z p` | Validation |
| 3 | items must be lower-case letters | `Sit`, `it s`, `3` | 3 errors | Validation |
| 4 | bad kind, empty items, sample and repeat out of range | kind `phrase`; sample 2 of 1; repeat 0 | 4 named errors | Validation |
| 5 | sample and repeat default | no sample, no repeat | `[]` | Happy Path |
| 6 | header fields | schema 9, id `home`, order 0, layout `01-balanced`, blank goal | 5 named errors | Validation |
| 7 | key lists | unlocks `o 1`; available missing `z` | "unlocks must be a list of single letters"; "missing z" | Validation |
| 8 | focus | keys `z` (not available), finger `left-thumb` | 2 named errors | Validation |
| 9 | pass ranges | accuracy 1.5, wpm -1 | 2 named errors | Validation |

### LessonValidator.series_errors/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | valid two-lesson series | home, then bottom-index | `[]` | Happy Path |
| 2 | available must equal cumulative unlocks | lesson 2 available adds `z` | "available must be exactly the letters unlocked by lessons 1..2" | Validation |
| 3 | letter unlocked twice | lesson 2 unlocks `o` again | "unlocks letters an earlier lesson already unlocked: o" | Validation |
| 4 | order gaps and duplicate ids | order 3; id repeated | both errors | Validation |
| 5 | empty series | `[]` | "a lesson series must contain at least one lesson" | Validation |

## test/typing_tutor/domain/lesson_generator_test.rb *(present)*

### LessonGenerator.generate/3

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | first lesson unlocks the home row; only home keys | plan: home lesson | unlocks = available = home row; every item home-only | Happy Path |
| 2 | title and goal placeholders; finger order | `%{new_keys}`, `%{fingers}` | letters in layout order; fingers left pinky to right pinky | Happy Path |
| 3 | later unlock adds only new keys; each item uses one | home, then bottom index | unlocks `h d`; items all contain h or d | Control Flow Decisioning |
| 4 | **no item ever uses a key not yet unlocked** | home, then review | every item in every lesson is a subset of `available` | Validation |
| 5 | lesson without unlock draws from all keys | review lesson | empty unlocks and focus; items from all available | Happy Path |
| 6 | unlock that adds nothing is skipped and reported | home twice | 1 lesson; report line `skipped home-again` | Control Flow Decisioning |
| 7 | thin pool raises, naming lesson and exercise | min_items 50 | `Error` "01-home-row exercises[0] (Quads): only 6 items" | Error Handling |
| 8 | take caps items; sample capped at item count | take 3, sample 10 | 3 items, sample 3, repeat 1 | Happy Path |
| 9 | rank band and length filters | rank 3-7, length 2 | `in is on it` | Control Flow Decisioning |
| 10 | alternating and same-hand filters | pairs, triples | `in at`; `sts tnt`, `st` | Control Flow Decisioning |
| 11 | mixed sources interleave | four + words, take 2 | `tion to atio in` | Happy Path |
| 12 | new keys rotate so a rare one is not crowded out | unlock `j m`; words mostly `m` | `just me jan man` | Control Flow Decisioning |
| 13 | literal items checked against unlocked keys | `sit tin`; `sit zap` | kept; `Error` naming `zap` | Validation |
| 14 | plan typo is an error | filter `rank_too` | `Error` "unknown key \"rank_too\"" | Validation |
| 15 | plan shape errors | bad slug; two of source/items; source `five` | 3 named errors | Validation |
| 16 | deterministic and self-validating | same inputs twice | equal lessons; `series_errors == []` | Happy Path |

## test/typing_tutor/domain/committed_lessons_test.rb *(present)*

### LessonValidator.series_errors/2 over the committed files

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | committed series validates | `lessons/02-alternation/*.yaml` | `[]` | Validation |
| 2 | 15-25 lessons, all 26 letters taught | same | size in 15..25; last available = layout letters | Validation |
| 3 | Lesson 1 is Cody's spec | lesson 01 | 3-letter combos, 4-letter combos, then words; home keys only | Validation |
| 4 | file names match lesson ids | file names | equal to ids in order | Validation |

## test/typing_tutor/domain/lesson_test.rb *(present)*

### Lesson.from_h/1, #passed_by?/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | builds lesson and exercise defaults | exercise without sample and repeat | min_accuracy 0.92, min_wpm 10.0; sample 2, repeat 1 | Happy Path |
| 2 | pass needs both thresholds, inclusive | (0.92, 10); (0.91, 50); (1.0, 9.9) | true; false; false | Control Flow Decisioning |

## test/typing_tutor/managers/lesson_builder_test.rb *(present; all adapters fake)*

### LessonBuilder#build/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | builds and writes the series | fake yaml: layout + plan | paths `02-alternation/01-home-row.yaml`; report line | Happy Path |
| 2 | invalid layout writes nothing | layout id nil | `Layout::Invalid`; nothing written | Error Handling |
| 3 | generation error writes nothing | min_items 500 | `LessonGenerator::Error`; nothing written | Error Handling |
| 4 | missing file surfaces | no layout in fake yaml | `YamlFiles::Error` | Error Handling |

## test/typing_tutor/domain/keymap_test.rb

### Keymap.errors/1, Keymap.build/1, #position_for/1

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | maps a keycode to its grid position | qwerty-positions; keycode 38 | `["left", 1, 0]` | Happy Path |
| 2 | right half, top row | keycode 33 | `["right", 2, 4]` | Happy Path |
| 3 | unknown keycode | 9 (Escape) | `nil` | Control Flow Decisioning |
| 4 | `~` cell has no keycode | left top[0] = `~` | position nil for 24; no error | Happy Path |
| 5 | keycode used twice | 38 in two cells | "keycode 38 appears more than once" | Validation |
| 6 | wrong shape | 4 cells in a row; missing half | named errors | Validation |
| 7 | non-integer or out of range | `"a"`, `300` | "must be a keycode 9-255 or ~" | Validation |
| 8 | build raises | invalid hash | `Keymap::Invalid` listing every error | Error Handling |

## test/typing_tutor/domain/key_input_test.rb

### KeyInput.translate/4

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | physical: keycode maps to the layout's letter | mode: physical<br>event: keycode 38 (QWERTY `a` position) | `Action(:type, "o", ["left",1,0])` | Happy Path |
| 2 | physical: OS letter is ignored | physical; keycode 38, char `"a"` | char `"o"` | Control Flow Decisioning |
| 3 | physical: spare key is a wrong key | physical; keycode 25 (left top col 1, spare) | `Action(:type, nil, ["left",2,1])` | Control Flow Decisioning |
| 4 | physical: key off the grid | physical; keycode 67 (F1) | `Action(:ignore)` | Control Flow Decisioning |
| 5 | space from keyval in both modes | special: :space | `Action(:type, " ", nil)` | Happy Path |
| 6 | escape aborts; return confirms | special: :escape; :return | `:abort`; `:confirm` | Control Flow Decisioning |
| 7 | ctrl or alt is ignored | ctrl: true, keycode 38 | `:ignore` | Control Flow Decisioning |
| 8 | keysym: letter looked up in layout | mode: keysym; char `"t"` | `Action(:type, "t", ["right",1,1])` | Happy Path |
| 9 | keysym: non-letter ignored | keysym; char `"1"`; char nil | `:ignore` | Control Flow Decisioning |

## test/typing_tutor/domain/keyboard_state_test.rb

### #press/2, #release/1, #clear/0, #pressed_positions/0

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | first press is new | press(38, pos) | `:new`; position listed | Happy Path |
| 2 | second press without release is a repeat | press(38) twice | `:new`, then `:repeat` | Control Flow Decisioning |
| 3 | release removes it | press then release(38) | positions `[]`; next press `:new` | Happy Path |
| 4 | releasing an unknown key is harmless | release(99) | no error; state unchanged | Error Handling |
| 5 | several keys held at once | press 38, 44 | both positions | Happy Path |
| 6 | clear empties (focus loss) | 2 held; clear | `[]` | Happy Path |
| 7 | space (no position) is tracked for repeat but not lit | press(65, nil) twice | `:new`, `:repeat`; positions `[]` | Control Flow Decisioning |

## test/typing_tutor/domain/drill_test.rb

### Drill.build/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | samples per exercise, repeats in place | ex: items `a b c d`, sample 2, repeat 2<br>rng: Random.new(1) | 4 items: x, x, y, y, with x != y, both from the list | Happy Path |
| 2 | exercises in lesson order | two exercises | first exercise's items come first | Happy Path |
| 3 | same seed, same run | Random.new(1) twice | equal arrays | Control Flow Decisioning |
| 4 | sample equal to item count uses every item once | sample 4 of 4 | a permutation of the items | Happy Path |

## test/typing_tutor/domain/session_test.rb

### Session.new/1, #type/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | starts ready at the first char | items `sit tin` | state `:ready`; position [0,0]; target `"sit tin"` | Happy Path |
| 2 | first keystroke starts the clock | type("s", at: 10.0) | `:correct`; `:running`; `started_at == 10.0` | Happy Path |
| 3 | correct char advances | then "i" | position [0,2] | Happy Path |
| 4 | wrong char is an error and does not advance | at [0,1] type "x" | `:error`; position [0,1]; errors 1; `errored` has [0,1]; `missed["i"] == 1` | Control Flow Decisioning |
| 5 | wrong first key still starts the clock | ready; type("x", at: 5.0) | `:error`; `started_at == 5.0` | Control Flow Decisioning |
| 6 | space ends a word | after "sit", type " " | position [1,0] | Happy Path |
| 7 | letter where space expected is an error on the space | after "sit", type "t" | `:error`; errored [0,3]; `missed[" "] == 1` | Control Flow Decisioning |
| 8 | spare key (nil) is always an error | type(nil, at:) | `:error`; keystrokes +1 | Control Flow Decisioning |
| 9 | last char finishes | type every char of `"sit tin"` | `:finished`; `finished_at` = time of last keystroke | Happy Path |
| 10 | input after finish is ignored | finished; type "s" | `:ignored`; counts unchanged | Control Flow Decisioning |
| 11 | repeated errors at one position | "x" 3 times at [0,1] | errors 3; errored holds [0,1] once | Control Flow Decisioning |
| 12 | single-item run has no trailing space | items `[sit]` | target `"sit"`; finishes after "t" | Happy Path |
| 13 | rejects empty or bad items | `[]`; `["Sit"]` | ArgumentError | Validation |

## test/typing_tutor/domain/scoring_test.rb

### Scoring.wpm/2, Scoring.accuracy/2, Scoring.live/2, Scoring.result/2

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | wpm from chars and seconds | correct_chars: 50, seconds: 60 | 10.0 | Happy Path |
| 2 | zero elapsed time | correct_chars: 3, seconds: 0 | 0.0 | Error Handling |
| 3 | accuracy | keystrokes: 20, errors: 1 | 0.95 | Happy Path |
| 4 | accuracy before typing | keystrokes: 0 | 1.0 | Error Handling |
| 5 | result for a finished session | `"sit tin"`, started 0.0, finished 8.4, 1 error | wpm 10.0 (7 chars / 5 / 0.14 min); accuracy 7/8 | Happy Path |
| 6 | result says passed using the lesson bar | lesson min 0.9 / 10 vs accuracy 0.875 | `passed: false` | Control Flow Decisioning |
| 7 | most missed: top 3, ties by char | missed {"i"=>2,"t"=>2,"s"=>1,"n"=>1} | `[["i",2],["t",2],["n",1]]` | Control Flow Decisioning |
| 8 | live stats mid-run | 4 chars typed, started 0.0, now 6.0 | wpm 8.0 | Happy Path |
| 9 | live before the first key | ready session | wpm 0.0, accuracy 1.0 | Error Handling |

## test/typing_tutor/domain/text_spans_test.rb

### TextSpans.window/3

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | roles at the start | 6 items, nothing typed | current, next, next, upcoming x3 | Happy Path |
| 2 | roles mid-run | at item 3 of 6 | done x2, current, next x2, upcoming | Happy Path |
| 3 | fewer than two items left | at the last item | `next` count 0, no error | Control Flow Decisioning |
| 4 | cursor only on the current item | at [1,2] | current cursor 2; others nil | Happy Path |
| 5 | errored chars kept on done items | error at [0,1], now at item 2 | item 0 `errored == [1]` | Happy Path |
| 6 | errored space index = text length | error at [0,3] on `sit` | `errored == [3]` | Control Flow Decisioning |
| 7 | finished: all done | finished session | every role `:done` | Control Flow Decisioning |
| 8 | windowing | 100 items at 50, before 8, after 40 | spans 42..90; first is done, last is upcoming | Happy Path |

## test/typing_tutor/domain/keyboard_view_test.rb

### KeyboardView.build/3

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | caps in display order | proposal 02 | per half: rows top, home, bottom; cols 0-4; letter on each cap | Happy Path |
| 2 | spare caps flagged | left top col 1 | `spare: true`, letter nil | Happy Path |
| 3 | pressed positions lit | pressed: [[left,1,0]] | that cap `pressed: true`, others false | Happy Path |
| 4 | locked letters marked | lesson 03 (h d new) | `j` locked; `h` focus; `o` available | Control Flow Decisioning |
| 5 | no lesson (list screen) | lesson: nil | nothing locked, nothing in focus | Control Flow Decisioning |

## test/typing_tutor/domain/progress_test.rb

### Progress.empty/0, #record/3, #statuses/2, .from_h/1, #to_h/0

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | fresh progress: every lesson untaken | 3 lessons | untaken, untaken, untaken | Happy Path |
| 2 | passing marks only that lesson | record lesson 3 passed | untaken, untaken, passed | Control Flow Decisioning |
| 3 | a failed run is attempted | record lesson 1 failed | attempted, untaken, untaken; runs 1 | Control Flow Decisioning |
| 4 | best scores kept separately | (20 wpm, 0.99), then (25, 0.95) | best_wpm 25, best_accuracy 0.99 | Happy Path |
| 5 | passed is never unset | pass, then fail | still passed | Control Flow Decisioning |
| 6 | per-layout records | record on `02-alternation` | `01-balanced` statuses fresh | Control Flow Decisioning |
| 7 | unknown lesson ids kept, ignored | from_h with an old id | statuses skip it; to_h keeps it | Error Handling |
| 8 | round trip | to_h then from_h | equal | Happy Path |
| 9 | wrong schema version | `schema_version: 9` | `Progress::Invalid` | Validation |

## test/typing_tutor/adapters/progress_store_test.rb

### ProgressStore#load/0, #save/1 (real temp directory)

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | no file yet | empty tmpdir | `nil` | Happy Path |
| 2 | save then load | hash | same hash; file mode 0600; dir created | Happy Path |
| 3 | atomic write leaves no temp file | save | only `progress.json` in the dir | Happy Path |
| 4 | corrupt JSON | file `{nope` | raises `ProgressStore::Corrupt` naming the path | Error Handling |

## test/typing_tutor/managers/tutor_test.rb (every adapter fake)

### Tutor#start/0

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | lists lessons with statuses | fake lessons (2), no progress | `screen: :lessons`; untaken, untaken | Happy Path |
| 2 | missing lesson dir is an error, not an empty list | fake lesson_files returns `[]` | `screen: :error`; message names `bin/typing-tutor-lessons --layout 02-alternation` | Error Handling |
| 3 | invalid lessons are shown, not loaded | a lesson with a locked-key item | `screen: :error`; message has the validator line | Error Handling |
| 4 | bad keymap file | fake yaml keymap invalid | `screen: :error` naming the keymap | Error Handling |
| 5 | corrupt progress: banner, saving disabled | store raises Corrupt | `:lessons` with message; later finish triggers no `save` | Error Handling |

### Tutor#choose/1

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | lesson starts a run | lesson 1, Random.new(1) | `screen: :drill`; spans first role current; state ready | Happy Path |
| 2 | any lesson can be chosen out of order | lesson 2, no progress | `screen: :drill`; lesson 2 | Control Flow Decisioning |
| 3 | unknown id | `"99-nope"` | `:lessons` with message | Error Handling |

### Tutor#key_down/1, #key_up/1, #release_all/0, #abort/0

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | correct key advances and lights the key | physical keycode for the expected letter | cursor +1; that cap pressed | Happy Path |
| 2 | key_up unlights | key_up same keycode | cap not pressed | Happy Path |
| 3 | repeat press does not type | key_down twice, no key_up | one keystroke counted | Control Flow Decisioning |
| 4 | wrong key marks error | wrong keycode | errors 1; spans current errored | Control Flow Decisioning |
| 5 | finishing scores, records, saves once | type the whole run; FakeClock 0 then 60 | `screen: :drill` with result; store saved once with the run; passed per bar | Happy Path |
| 6 | failing run saves and marks the lesson attempted | many errors | `passed: false`; status attempted | Control Flow Decisioning |
| 7 | escape aborts without saving | :escape mid-run | `:lessons`; no save | Control Flow Decisioning |
| 8 | release_all clears lit keys | 2 held; release_all | no cap pressed | Happy Path |
| 9 | keysym mode uses the OS letter | input_mode :keysym, char "t" | types "t" | Control Flow Decisioning |
| 10 | live stats come from the fake clock | clock 0, 2 keys, clock 6 | snapshot stats wpm per Scoring.live | Happy Path |

## test/typing_tutor/ui/palette_test.rb

### UI::Palette constants (data check, no GTK loaded)

| # | Test Case | Inputs | Expected Output | Category |
|---|---|---|---|---|
| 1 | every colour exists in the theme CSS | each Palette constant | appears (case-insensitive) in `assets/base.css` or `apps/typing-tutor/assets/typing-tutor.css` | Validation |
| 2 | the request's roles map to the right values | CURRENT, NEXT, ERROR | `#00f3ff`, `#f1fa8c`, `#ff0066` | Validation |

`ui/palette.rb` must not reference `Gtk`, so the test loads it without GTK.

## Implementation order

1. Domain, test then code, file by file: `key_event`, `keymap`,
   `keyboard_state`, `key_input`, `drill`, `session`, `scoring`,
   `text_spans`, `keyboard_view`, `progress`, `snapshot`.
2. `adapters/progress_store` (+ test), `adapters/monotonic_clock`.
3. `managers/tutor` test with fakes, then the manager.
4. `ui/palette` (+ data test), `assets/typing-tutor.css`, then the widgets.
5. `application.rb`, `window.rb`, `main.rb`, `bin/typing-tutor`, README and
   CLAUDE.md rows. Then the manual checks above.

## The lesson series (proposal 02)

Generated by `bin/typing-tutor-lessons` from `data/lesson-plan.yaml`. Items
are counted after filtering. A run types `sample` of them, each `repeat`
times.

| # | id | Unlocks | Goal (short) | Items | Pass (acc / wpm) |
|---|---|---|---|---|---|
| 1 | 01-home-row | o a e i u v t s n r | home row 3- and 4-letter combos + home-row words | 40 + 40 + 326 | 0.92 / 10 |
| 2 | 02-home-row-rolls | | two-key rolls, longer home words | 74 + 80 | 0.94 / 12 |
| 3 | 03-bottom-index | h d | bottom row, index | 30 + 30 + 60 | 0.93 / 12 |
| 4 | 04-bottom-middle | y c | bottom row, middle | 120 | 0.93 / 13 |
| 5 | 05-bottom-ring | k p | bottom row, ring | 120 | 0.93 / 13 |
| 6 | 06-bottom-pinky | g l | bottom row, pinky | 120 | 0.93 / 14 |
| 7 | 07-home-bottom-review | | review: combos + top-1000 words | 60 + 150 | 0.94 / 16 |
| 8 | 08-top-index | j m | top row, index | 120 | 0.93 / 15 |
| 9 | 09-top-middle | f | top row, middle | 120 | 0.93 / 15 |
| 10 | 10-top-ring-pinky | x b w | top row, ring + pinky | 120 | 0.93 / 15 |
| 11 | 11-stretch-columns | z q | stretch columns, rare letters | 120 | 0.92 / 14 |
| 12 | 12-alternation | | every letter switches hands | 40 + 40 + 80 | 0.95 / 20 |
| 13 | 13-same-hand-rolls | | one-hand rolls | 40 + 40 + 30 | 0.95 / 18 |
| 14 | 14-top-four-letter-combos | | the 50 most common 4-letter combos | 50 | 0.95 / 22 |
| 15 | 15-words-with-top-four-combos | | the 20 most common words holding one of the 10 most common 4-letter combos | 20 | 0.95 / 22 |
| 16 | 16-top-three-letter-combos | | the 100 most common 3-letter combos | 100 | 0.95 / 22 |
| 17 | 17-words-top-200 | | words ranked 1-200 | 187 | 0.95 / 25 |
| 18 | 18-words-201-1000 | | words 201-1000 | 779 | 0.95 / 25 |
| 19 | 19-words-1001-2500 | | words 1001-2500 | 1459 | 0.95 / 25 |
| 20 | 20-words-2501-5000 | | words 2501-5000 | 2414 | 0.95 / 25 |
| 21 | 21-mixed-review | | combos and words interleaved | 294 | 0.96 / 28 |
| 22 | 22-speed-top-100 | | speed on the top 100 words | 93 | 0.96 / 35 |
| 23 | 23-speed-top-500 | | speed on the top 500 words | 472 | 0.97 / 45 |

Word counts in a band are below the band's width because words of one
letter and words with no vowel (abbreviations such as `rss`, `tv`) are
dropped.

**Pool sizes** for proposal 02: the home row alone allows 492 three-letter
combos, 1,092 four-letter combos and 351 words (326 after dropping single
letters and vowel-less abbreviations). Lesson 1 is not thin. Every
exercise in the series meets its `min_items`.

**Coverage of rare new letters.** Ranked by frequency alone, a common letter
crowded out a rare one unlocked in the same lesson (`j` was in 8 of 120
items in lesson 08, `x` in 8 of 120 in lesson 10). The generator now rotates
across a lesson's new keys: `j` 60/120, `x` 41/120.

## Findings about the request and the data

- **Lesson 1 is not thin.** See above.
- **The corpus has noise.** Abbreviations with a vowel survive the filter:
  `usa`, `nov`, `eur`, `usr`, `tue`, `ii`, `iii`. They are a small fraction
  of each pool. A denylist in the plan would remove them if wanted.
- **"Home row by hand and finger drills" do not fit proposal 02.** Its home
  row puts all five vowels on the left and only consonants (v t s n r) on
  the right. One-hand home drills would be strings like `vtsn`, which appear
  nowhere in the data. Lesson 2 drills the real two-key home-row combos
  instead. Proposal 02 also has no right-hand-only home combo at all, which
  is the alternation it was optimised for.
- **"Only the home row" includes u and v.** They sit on the home row's
  stretch column (left col 4, right col 0). They are home-row keys, so
  Lesson 1 includes them.
- **"Neon teal" and "neon red":** see *Colours*.

## Assumptions

- Lower-case letters only. Space separates items. No punctuation, capitals
  or digits (the layout has none).
- Space is on a thumb key that sends the normal space keycode in both
  modes.
- The default keymap matches Cody's board (QWERTY positions). If not, a new
  keymap file fixes it; no code changes.
- Pass thresholds and run sizes are first guesses meant to be tuned in the
  plan.

## Open questions for Cody (each has a default the build uses)

1. **Which keyboard and firmware?** Physical mode assumes the board sends
   QWERTY-position keycodes. *Default: `keymaps/qwerty-positions.yaml`;
   `--input keysym` once a layout is flashed.*
2. **Stop on error or advance on error?** *Default: stop. The cursor waits
   for the right key, and the missed character turns red.* The alternative
   (monkeytype style) advances, shows the wrong letter in red, and allows
   Backspace.
3. **Pass thresholds?** *Default: 92-97% accuracy, 10 WPM rising to 45.
   Lessons are not gated: Cody chose free choice, with passed, attempted and
   untaken shown.*
   All are numbers in `data/lesson-plan.yaml`.
4. **"Neon teal" = Neon Cyan `#00f3ff`?** The theme has no teal. *Default:
   cyan.*
