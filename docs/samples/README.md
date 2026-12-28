# Sample lessons

One file per section type, plus one per block that several types may carry, and
one for the end quiz. Each is a **complete, parseable lesson** rather than a
fragment, so every one of them can be run through the real harness:

```bash
fvm dart run tool/try_lesson.dart docs/samples/exercise.md           # list its sections
fvm dart run tool/try_lesson.dart docs/samples/exercise.md 0 --code 'print(42)'
fvm dart run tool/try_lesson.dart docs/samples/predict-output.md 0   # see the answer key
```

| File | `type` | What it shows |
| --- | --- | --- |
| [info.md](info.md) | `info` | Prose only, a worked example, a list with emoji for bullets, and `###` foldable subheadings including `{collapsed}` |
| [quick-exercise.md](quick-exercise.md) | `quick-exercise` | One-line answer: assignment and validator, stacked in one column |
| [exercise.md](exercise.md) | `exercise` | The two-column form, with a fuller validator |
| [match-pairs.md](match-pairs.md) | `match-pairs` | A `pairs` block — the board is the check |
| [predict-output.md](predict-output.md) | `predict-output` | A `<lang>-predict` block and its optional `explanation` |
| [order-lines.md](order-lines.md) | `order-lines` | A `<lang>-order` block, its `<lang>-distractors`, and a validator that runs what was built |
| [project.md](project.md) | `info`, `task` | A `layout: project` on `runtime: microbit`: tasks with `done-when` and `requires`, and the starter on the first task only |
| [tkinter-project.md](tkinter-project.md) | `info`, `task` | A `layout: project` on `runtime: tkinter`: a window, then a button in it, each task waiting for the program to show a window |
| [stdin.md](stdin.md) | `exercise`, `predict-output` | A `stdin` block on each: what the program reads when it calls `input()` |
| [file.md](file.md) | `exercise`, `predict-output` | A `file` block on each: a CSV beside the program, read with `csv`, and a step that writes one |
| [pytest.md](pytest.md) | `exercise` | `run: pytest` with `file:` and `file` blocks holding modules: the student writes tests that catch mutants, and code that passes given tests |
| [end-quiz.md](end-quiz.md) | `info`, `quiz-choice`, `quiz-answer` | An end quiz under the lesson's second `#` heading: `choices` with the right one marked, an `answer` with two spellings, an `explanation` and `about` |

**These are documentation, not content.** They live here rather than under
`assets/lessons/`, which is the only directory the app discovers, so nothing here
ever reaches a student. `test/services/lesson_test.dart` parses them all, so a
sample cannot rot into something the format no longer accepts.

Three things every section carries, whatever its type, and which are therefore
not demonstrated separately:

- **`id`** — required, stable, unique within its lesson. Saved progress keys on
  it.
- **`emoji`** — one, shown beside the step's title.
- **`optional: true`** — any type may be a "Verdieping": badged, skippable, and
  skipping it records nothing.

The full specification is in [../lesson-format.md](../lesson-format.md).
