# Corpus source

Copied verbatim on 2026-12-07 from `~/dev/typing-tutor/ai-artifacts/` (not a
git repository, so there is no commit to pin), so lesson generation is
reproducible from this repo alone:

| File here | Copied from |
|---|---|
| `common-words.txt` | `common-words.txt` |
| `two-char-combos.md` | `common-words/two-char-combos.md` |
| `three-char-combos.md` | `common-words/three-char-combos.md` |
| `four-char-combos.md` | `common-words/four-char-combos.md` |

`common-words.txt`: https://raw.githubusercontent.com/first20hours/google-10000-english/master/google-10000-english-no-swears.txt
(Google Trillion Word Corpus frequency list, no-swears variant). Non-alphabetic
entries dropped, duplicates removed, first 5000 kept, most common first. One
word per line; line number = frequency rank.

The three combo tables are markdown tables (`| combination | count |`) of
letter n-gram occurrence counts across those 5000 words, most common first.
`TypingTutor::Domain::Corpus` parses both formats.

To refresh: copy the new files over these, then run `bin/typing-tutor-lessons`
and commit the regenerated lessons with the data.
