# Lesson format

A course is plain files: a **contents file** per subject that says which lessons
there are, and **one markdown file per lesson per locale**. A lesson's metadata,
its prose, the code the editor opens with and the hidden checks all live in that
one file — there is no sidecar YAML.

```text
assets/lessons/
  python/
    contents.nl.md
    contents.en.md
    week-1/
      01-uitvoer.nl.md
      01-uitvoer.en.md
```

## The contents file

```text
assets/lessons/<subject>/contents.<locale>.md
```

**`<subject>`** is what the lessons teach, as a directory. Python is the first; a
second subject is a second directory, not a rewrite. A subject has one contents
file per locale it is offered in, and that file is the whole structure of the
subject: which lessons, in what order, under which headings.

```markdown
- [Introductie](00-introductie.nl.md)

# Week 1 · De basis {#week-1}

- [Uitvoer](week-1/00-uitvoer.nl.md)
- [Waarden bewaren](week-1/01-waarden-bewaren.nl.md)

---

- [Kommagetallen zijn benaderingen](verdieping/00-kommagetallen.nl.md)

# Projecten · micro:bit {#microbit}

- [Dobbelsteen](microbit/00-dobbelsteen.nl.md)
```

The form is mdBook's [`SUMMARY.md`](https://rust-lang.github.io/mdBook/format/summary.html),
kept to what a course needs.

| Line | Meaning |
| --- | --- |
| `- [Title](path)` | A lesson. `*` works as well as `-`. |
| `# Title {#id}` | A **group**: a heading over the lessons that follow it. |
| `---` | Ends the group. What follows stands under no heading, until the next one. |
| Lessons before the first heading | Stand under no heading. |
| Anything else | A `FormatException` naming the line. |

- **The order of the list is the order of the course**, and nothing else is.
  Where a lesson's file sits and what it is called mean nothing to the app.
  Numbering the files is still worth doing, for the directory listing.
- **A path is relative to the contents file** and stays inside the subject's
  directory. A lesson is listed once.
- **The link's text is the lesson's own title.** The app shows the `#` heading
  of the lesson file, and `test/content/lessons_test.dart` fails when the
  contents file calls the lesson something else. That keeps the file readable
  as the course it describes.
- **Strict on purpose.** A deeper heading, a nested list, a link with no file
  and a loose line of text are each refused rather than skipped, because a
  skipped line is a lesson that quietly left the course.

### A group and its id

The catalog sets a small heading over the lessons of a group.

- **The words are the course's, not the app's.** A course that follows a
  schedule names its weeks; one that does not names its chapters, or lists its
  lessons under no heading at all.
- **The id is required.** It is written `{#id}` at the end of the heading, in
  lower case, digits and dashes, and is unique within the file. The heading is
  translated and may be reworded; the id is neither, so it is what names the
  group wherever a name has to last. One such place is an address:
  `/learn-python?group=week-1` opens the catalog at that group. Changing an id
  breaks every link to it that is already out there.
- **It is shown outside the catalog too.** A lesson's bar names its group
  between the subject and the lesson, and the end page of the lesson before it
  names it in front of the lesson that comes next. Keep it short: in the bar the
  widest name is cut to an ellipsis first when the window is narrow.
- A lesson that is `optional: true` is listed under *Verdieping* whatever
  heading the contents file puts it under.
- **A group may be hidden behind a feature toggle**, named beside its id:
  `# Week 5 · Bestanden {#week-5 feature=bestanden}`. See
  [`feature:`](#feature--hidden-until-it-is-switched-on).

### One contents file per locale

Every contents file of a subject describes the same course: as many lessons, the
same group ids in the same places, and in each place the same lesson, by its
`id`. Translations are paired by where they are listed, so `Course.load` refuses
a subject whose files disagree.

- The headings and the link texts are translated. The ids are not, and
  neither is a group's `feature`: every contents file names the same one.
- **A lesson with no translation is linked to in the language it has.**
  `contents.en.md` lists `week-1/00-uitvoer.nl.md`, and an English reader gets
  the Dutch lesson.
- A subject offered in one language has one contents file, and a reader in any
  other language gets that one.

### Every file is listed

This format had no index once, because a lesson could be added to the app and
then forgotten in the old `index.yaml`. The contents file is an index again, and
two things keep that failure out:

- `test/content/lessons_test.dart` fails on a markdown file under a subject that
  no contents file lists and no listed file includes. A `README.md` is exempt.
- A subject with markdown files and no contents file fails the load, rather than
  opening on an empty catalog.

The build puts every `.md` file under `assets/lessons/`, at any depth, into one
asset (`assets/course.json`, written by `bin/bundle_lessons.dart`). A new subject
directory, or a new folder inside one, needs no entry in `pubspec.yaml`.

## `{{#include}}` — a part in a file of its own

````markdown
```python-validator
{{#include checks/zelf-printen.py}}
```

{{#include stappen/samenvatting.nl.md}}
````

A line that is `{{#include path}}` and nothing else is replaced by the text of
that file. It is mdBook's
[include](https://rust-lang.github.io/mdBook/format/mdbook.html#including-files),
for whole files only.

- **Use it where a file of its own helps**: a validator long enough to want an
  editor that knows Python, a step long enough to want a file to itself. And a
  starter, which is not translated: one `.py` included by every locale cannot
  drift, where two copies can.
- **The path is relative to the file the line is in**, not to the lesson that
  started the chain. It may not leave `assets/lessons/`.
- **It is text, put in before anything is parsed.** So it works inside a fenced
  block and outside one, in a lesson and in a contents file, and an included
  file may include another. A link in an included part of a contents file is
  still relative to the contents file.
- **The text goes in as it is.** It is not indented to match the line it
  replaces, and it is not checked for what it does to the file around it: an
  included file holding a closing fence ends the block it is included in. The
  file's own last newline is dropped, so a block gains no empty line.
- `\{{#include …}}` writes the line out as it stands, for a lesson that has to
  show one.
- A missing file, a file that includes itself through any number of others, and
  an include that shares its line with other text are each a `FormatException`.
  So are `path:2:10` and `path:anchor`, mdBook's partial includes, which are
  kept free for later.

**The app never sees one.** `bin/bundle_lessons.dart` resolves them while it
bundles, and the build fails there on one it cannot resolve.
`tool/try_lesson.dart` and `test/content/lessons_test.dart` resolve them the
same way. A line number in a parser's message therefore counts lines *after*
including.

## Worked examples of every type

`docs/samples/` holds one complete, parseable lesson per section type, plus one
per block that several types may carry — see
[samples/README.md](samples/README.md). Each can be run through the real harness
with `tool/try_lesson.dart`, and `test/services/lesson_test.dart` parses them all
so they cannot drift from this document.

## The shape of a file

````markdown
# Uitvoer

Laat je programma iets op het scherm zetten.

```metadata
id: uitvoer
icon: output
```

## Introductie

```metadata
type: info
```

Welkom bij de eerste les over Python!

```python
print("Hello, world")
```

## Zelf "printen"

```metadata
type: quick-exercise
id: print-yourself
emoji: "✍️"
```

Schrijf nu zelf een regel code om een stukje tekst te "printen".

```python-assignment
```

```python-validator
if "print(" not in code:
    raise Exception("Gebruik de `print`-functie om tekst uit te voeren.")
```
````

| Piece | Meaning |
| --- | --- |
| `#` heading | The lesson title, shown on its catalog card. |
| The paragraph under it | The lesson subtitle. Optional. |
| First `metadata` block | Document level. Carries `id` and `icon`, both shared by every locale, and optionally `optional`, `runtime`, `layout`, `feature` and `requires`. |
| `##` heading | Starts a **section** — one step, one progress dot. |
| `metadata` under a `##` | That section's `type` and `id`. Both required. Plus its `emoji`. |
| `<lang>-assignment` | What the editor opens with. May be empty. |
| `<lang>-validator` | The hidden checks. Never shown. |
| `<lang>-predict` | The program a `predict-output` step asks about. See below. |
| `<lang>-order` | The lines an `order-lines` step is assembled from, in the right order. |
| `<lang>-distractors` | Lines that belong to no correct program. Optional. |
| `explanation` | Why that program's output is what it is. Shown after the answer. |
| `stdin` | What the program reads on standard input. Shown to the student. See below. |
| `file <name>` | A file beside the program, by that name. Shown to the student. See below. |
| `done-when` | What a project's task looks like once it works. See *`layout: project`*. |
| `pairs` | What a `match-pairs` step's board holds. See below. |
| A second `#` heading | Starts the lesson's **end quiz**, where every `##` is a question. Optional. See *A second `#` — the end quiz*. |
| `choices` | The options of a `quiz-choice` question, the right one marked. |
| `answer` | The answers a `quiz-answer` question takes, one per line. |
| Any other fenced block | A worked example, rendered as part of the prose. |

### Every section needs an `id`

Saved progress keys on it, so it has to be stable: a student's tick must survive
the section being reordered, retitled or having another inserted before it, and
a position survives none of that.

- **Unique within its lesson**, and the same in every translation — a tick earned
  in Dutch counts in English.
- **Never reused for different content.** Changing what a section asks means a
  new id, or students will see work they have not done marked as finished.
- Removing a section simply stops it counting. There is no migration.

`test/content/lessons_test.dart` holds all three rules for the lessons that ship.

### Section types

| `type` | Layout |
| --- | --- |
| `info` | Prose only. No editor, nothing to run. |
| `quick-exercise` | Prose and editor stacked in **one column** — a sentence or two, answered in a line or two. See `lines:` below. |
| `exercise` | The design's **two columns**: prose left, editor and output right. |
| `match-pairs` | Prose, then a board of tiles to pair up. No editor, nothing to run — see below. |
| `predict-output` | Prose, a program, and a box to say what it prints before it runs. No editor — see below. |
| `order-lines` | Prose, then the program's own lines shuffled, to be put in order. No editor — see below. |
| `task` | One task of a project. Prose, a `done-when` card and the button that says it works. Only in a project — see below. |

Which blocks a section may carry follows from its type:

| `type` | Assignment | Validator | `pairs` | `<lang>-predict` | `explanation` | `<lang>-order` | `stdin` | `file` |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `info` | Must not | Must not | Must not | Must not | Must not | Must not | Must not | Must not |
| `quick-exercise`, `exercise` | Must carry one | Must carry one | Must not | Must not | Must not | Must not | May carry one | May carry any |
| `match-pairs` | Must not | Must not | Must carry one | Must not | Must not | Must not | Must not | Must not |
| `predict-output` | Must not | Must not | Must not | Must carry one | May carry one | Must not | May carry one | May carry any |
| `order-lines` | Must not | **Must carry one** | Must not | Must not | Must not | Must carry one | May carry one | May carry any |
| `task` | The first task may | Must not | Must not | Must not | Must not | Must not | Must not | Must not |

No type ever *has* to carry a `stdin` or a `file` block: the four that may are
the four that hand a program to the interpreter, and a program that reads nothing
is the ordinary case. That set is `SectionKind.runsCode`, the third of the three
predicates beside `isAssignment` (has an editor) and `usesValidator` (is
checked).

`order-lines` is the one type that is checked without being typed: it runs a
program, so it needs a validator, but the student assembles that program rather
than writing it, so it has no editor and no assignment block. That split is
`SectionKind.isAssignment` (has an editor) against `SectionKind.usesValidator`
(is checked).

`Lesson.parse` throws a `FormatException` naming the section when any of those
is broken.

An exercise with `run: pytest` changes two cells of its row: the validator
becomes optional and `stdin` is refused. See *`run: pytest` — unit tests* below.

### `lines:` — how long a quick exercise's answer may run

A quick exercise's editor is as tall as the answer may be long, and Enter stops
working on its last line. By default that is **one line past the starter**,
counting an empty starter as one line. So a blank start or a one-line starter
gets two lines, and a two-line `def` gets a third for the call below it.

When the answer needs more, the step says how many lines the whole editor holds:

```metadata
type: quick-exercise
id: module-met-as
lines: 3
```

`lines` MUST be a whole number above 0, and at least as long as the assignment
block, or the editor would join the starter's last lines into one. Any other
type that declares it is a `FormatException`: an `exercise` is not held to a
length.

### `optional: true` — a "Verdieping"

Any type may add `optional: true`. The step then carries a **Verdieping** badge
above its title and an **Overslaan** link beside it.

```metadata
type: info
id: how-print-got-its-name
optional: true
```

Skipping stores **nothing**. The step's progress segment stays grey and the step
is offered again on the next visit — it is skipped for this reading, not marked
done and not marked refused. A student who does the work still earns the tick the
normal way, so the badge changes what is *asked*, never what is *recorded*.

`optional` MUST be `true` or `false`; anything else is a `FormatException`.
Omitted, it is `false`.

**A whole lesson may say it too**, in its document-level `metadata`. The catalog
then lists it under a **Verdieping** heading of its own instead of in the numbered
run, so the main sequence still reads as one path and a student who skips every
one of them has still finished the course. Inside, it is an ordinary lesson: its
steps are checked and its ticks are recorded the normal way.

```metadata
id: kommagetallen
icon: magnifier
optional: true
```

Its place in the contents file still decides where it sits, now among the other
*Verdieping* lessons, and which lesson "Volgende les" leads to from the one
before it.

### `feature:` — hidden until it is switched on

A lesson that names a feature toggle in its document-level `metadata` is not
listed until that toggle is on. It is how a lesson is written, merged and
shipped before students see it.

```metadata
id: bestanden-lezen
icon: table
feature: bestanden
```

A group can name one too, beside its id in the contents file, and then hides
itself and every lesson under it:

```markdown
# Week 5 · Bestanden {#week-5 feature=bestanden}
```

- **The toggles are switched in the debug menu** (Alt+B, Option+B on a Mac),
  which lists every name the course uses. There is no list to add a name to: a
  name is a toggle as soon as a file uses it. A typo is a second toggle, so
  check the menu after adding one.
- **A lesson in a hidden group needs both** its group's toggle and its own.
- **The app can declare toggles of its own**, for parts of it that are not
  ready yet, and they share these names. A lesson about such a part names the
  app's toggle and is hidden with it.
- **Hidden means not listed, and nothing more.** The catalog, the count on the
  subject's card and "Volgende les" pass it by. Its address still opens it, and
  the file is in the build like any other, so this keeps nothing secret.
- **Spelled like a group id**: lower case, digits and dashes. Anything else is a
  `FormatException`.
- **Every translation names the same one**, for a lesson as for a group. A lesson
  listed in one language and not in the other is refused at load.
- **Only a lesson or a group.** A `feature` on a step is a `FormatException`
  rather than a line nothing reads.

### `requires:` — lessons worth doing first

A lesson that builds on another may say so, by lesson id, as a YAML list:

```metadata
id: mocking
icon: function
optional: true
requires: [je-code-testen]
```

Its first step then shows **Handig om eerst te doen:** under its title, with
the same row a project task shows: each lesson with a mark for whether the
student finished it, started it or has not opened it, and a tap that opens it
over this one, so Back returns here.

- **Advice, never a gate.** The lesson opens either way, and the row is on the
  first step only.
- **Ids in the same subject.** `test/content/lessons_test.dart` holds every id to
  a lesson there, and refuses a lesson that names itself. An id the course does
  not have is left out of the row rather than shown broken.
- **Every translation names the same lessons**: they are ids, not words.
- **Not on a project.** A project names them per task, below; one on the whole
  project is a `FormatException`.

### `runtime:` — what the step's code runs on

Every step runs on `python`, CPython in the page, unless it says otherwise. A
lesson may set the default for all of its steps in its document-level
`metadata`, and a step may set its own, except in a project:

```metadata
id: een-venster
runtime: tkinter
```

`microbit` is MicroPython on a BBC micro:bit, and only a project runs there; see
*`layout: project`*.

`tkinter` is Python with Tk on the machine behind the Tkinter page, and a
project runs there too. Nothing in a project is checked. A step of any other
lesson is, and the app has no harness yet that checks a window program, so
**outside a project a step that asks for `tkinter` is left out**: it does not
appear in the lesson, it counts towards no step count, and nothing else in its
`metadata` is read — its `type` and its blocks may be ones this version has
never heard of. A lesson whose every step is left out that way is dropped from
the catalog rather than listed as a card that opens on nothing.

So a course may carry window lessons before the app can run them, and they cost
a student nothing in the meantime. A `runtime` no version knows is still an
author's mistake and a `FormatException`.

**A `turtle` drawing of more than a few lines turns the animation off**, with
`screen.tracer(0)` before it and `screen.update()` after it. In the VM a
100-line drawing takes seconds otherwise, even at `speed(0)`. `docs/vm-build.md`,
*Turtle*, has the numbers.

### `emoji:` — the step's own mark

Every step carries one emoji, shown before its title and nowhere else. A
breadcrumb and the progress bar stay text. A lesson has an [`icon`](#icon--the-lessons-own-picture)
instead, and an `emoji` in its document-level `metadata` is a `FormatException`.

```metadata
type: info
id: coding
emoji: "💡"
```

- **The same in every translation.** It marks the step, not the language the
  step is written in, so `test/content/lessons_test.dart` holds the two locales
  to the same emoji the way it holds them to the same ids.
- **One emoji, not a sentence.** Nothing enforces the count — the field is text
  and a long one simply looks wrong — but a title is not the place for a row of
  them.
- **Quoting it is optional.** YAML reads a bare emoji as a plain string. The
  quotes above are a courtesy to editors that would otherwise mangle it.
- An `emoji` that is empty, or that YAML reads as something other than text
  (`emoji: 3`), is a `FormatException`.

It is **optional in the parser** — a step missing one still opens, with a plain
title — but **required of every step that ships**, which is a rule the test
holds rather than the format.

It renders in **Noto Color Emoji**, bundled under `assets/fonts/`. That is what
makes a step look the same on every platform instead of borrowing Apple's emoji
on a Mac and Google's on the web; see *Theming* in `CLAUDE.md`.

### `icon:` — the lesson's own picture

The lesson names one picture from the app's own set, in its document-level
`metadata`. It fills the lesson's tile in the catalog, the tile on its end page,
and stands in front of its title on a project page and in the "Hierna:" line of
the lesson before it.

```metadata
id: herhalen-met-for
icon: loop
```

| Icon | Drawn as |
| --- | --- |
| `arrow-pad` | four arrows in a cross, one lit |
| `bar-chart` | three bars on a baseline |
| `branch` | a decision diamond with two ways out |
| `click` | a pointer clicking a button |
| `cube` | a box in three faces |
| `dice` | a die showing five |
| `form` | a form with two fields and a button |
| `format` | braces around a placeholder |
| `function` | a box with an arrow in and an arrow out |
| `gear` | a cog |
| `hierarchy` | one box over two that share its band |
| `hourglass` | an hourglass running |
| `index` | three boxes counted from 0 |
| `keyboard` | a keyboard on its cable |
| `kiosk` | a screen on a pillar |
| `label` | a tag |
| `led-scanner` | a row of lights, one lit with a trail |
| `lifebuoy` | a lifebuoy |
| `lightbulb` | a lit bulb |
| `list` | a card of bulleted rows |
| `lock` | a padlock |
| `loop` | two arrows chasing each other round |
| `magnifier` | a magnifying glass over a decimal |
| `marble` | a marble on a tilted plank, rolling to a flag |
| `microbit` | a micro:bit with a smile on its lights |
| `mirror` | a hand mirror |
| `music` | two quavers on a beam |
| `operators` | plus, minus, times and divide |
| `output` | a screen with a prompt |
| `package` | a taped box |
| `scale` | a balance |
| `snake` | a snake |
| `sparkles` | three sparkles |
| `table` | a grid with a header row |
| `tabs` | a window with three tabs, the first one open |
| `text` | an A and an a |
| `true-false` | a tick beside a cross |
| `window` | a window with its title bar |

- **Any icon may stand on more than one lesson.** Two lessons on lists can share
  `list`.
- **The same in every translation**, which `test/content/lessons_test.dart`
  holds, as it holds the ids.
- **A name the app does not have is a `FormatException`**, and so is an `icon`
  on a step. The set belongs to the app: a picture a course needs and the set
  lacks is a change to the app.
- Like a step's emoji, it is **optional in the parser** — a lesson without one
  still opens, with its order number on its tile — and **required of every
  lesson that ships**.

A **subject**'s contents files say nothing about the subject itself, so its
icon is a case in `subjectIcon()` in `lib/services/lessons/course.dart`. A
subject the table does not name falls back to the initial on its card, so adding
a subject directory does not require touching it.

## `layout: project` — one program, built up over tasks

A lesson that says `layout: project` in its document-level `metadata` is not
walked through a step at a time. It is **one program** the student builds up:
each task appears under the one before it once the student says that one works,
and every task shares one editor. The program runs on a micro:bit, as in the
example below, or with its windows on the machine behind the Tkinter page, as in
`docs/samples/tkinter-project.md`.

````markdown
# Dobbelsteen

Schud de micro:bit en gooi een getal van 1 tot en met 6.

```metadata
id: dobbelsteen
icon: dice
layout: project
runtime: microbit
```

## Eén worp

```metadata
type: task
id: een-worp
emoji: "🎲"
requires: [modules-gebruiken]
```

Schrijf een programma dat bij het opstarten één willekeurig getal laat zien.

```done-when
Er verschijnt na het opstarten een getal van 1 tot en met 6.
```

### 💡 Hint {collapsed}

Willekeurige getallen zitten in de module `random`.

```python-assignment
from microbit import *
```
````

**Nothing in a project is checked.** The app writes the program to a board it
cannot watch, or shows its windows without judging them, so the student's own
"it works" is the verdict. What keeps that honest is the task saying exactly
what working looks like, right above the button, and the button waiting until
the program was tried while that task was open: put on the board at least once,
or run until it showed a window.

### The rules

- **A project runs on `microbit` or `tkinter`**, whichever the `runtime` in its
  document-level `metadata` names. A project that names none is on `python`, the
  default, and that is a `FormatException`; so is `runtime: microbit` outside a
  project. A section of a project MUST NOT declare a `runtime` of its own: every
  task shares one program, so the whole project runs on one.
- **A project holds `task` and `info` sections, nothing else**, and a `task`
  belongs to a project only. An `info` section is a step of its own: the
  student finishes it by saying they read it.
- **A task MUST carry a `done-when` block.** Inline markdown, one or two
  sentences about what the program does once the task is done. It is drawn in a
  card of its own directly above the button, wherever it sits in the file.
- **A task MAY say `requires`**: the ids of the lessons it leans on, as a YAML
  list. The task shows them in a row, each with a mark for whether the student
  finished it, started it or has not opened it, and each opens that lesson. It
  is advice and never a gate. `test/content/lessons_test.dart` holds every id to
  a lesson in the same subject. An ordinary lesson says the same for itself as a
  whole; see `requires:` above.
- **Only the first task MAY carry a `<lang>-assignment` block.** All tasks share
  one editor, and that block is what it opens with. After that the student's
  own program comes back on every visit.
- **No validator, no `stdin`, and none of the other kinds' blocks.** Nothing
  checks the program, and nothing feeds it input.
- **`optional: true` works as it does everywhere**: the task carries the
  *Verdieping* badge and an **Overslaan** link, and skipping records nothing.

Write a hint as a folded subheading, `### 💡 Hint {collapsed}`, and a
question to think about as ordinary prose. Neither needs a block of its own.

### What the student gets

Every section is a block with its number and title, and only one block is
open at a time.

- The section after the last finished one is open. An `info` section ends in a
  **Gelezen** button, a task in its `done-when` card and **Het werkt!**. Either
  one folds the block and opens the next.
- Finished blocks can be opened again to reread them. A finished task keeps a
  **snapshot**: the program as it stood when the student said it worked, which
  they can look at and put back.
- Blocks further on show their title and do not open, so the student sees how
  far there is to go without reading ahead.

Beside the blocks is the editor, and what sits under it depends on the runtime:

- On `microbit`, **Draai code** writes the program to the board, after asking
  for one if none is connected, and the board's output is shown under it.
  **Het werkt!** waits until the program has been written to the board since
  its task opened.
- On `tkinter`, **Uitvoeren** runs the program, and its windows open in a
  dialog over the whole page until it ends. Under the button are the machine's
  download, which starts when the project opens, and what the last run printed.
  **Het werkt!** waits until the program has shown a window since its task
  opened. A build of the app without the machine says so in place of the
  download, as the Tkinter page does.

## A second `#` — the end quiz

A lesson MAY end in a quiz about what it taught. Everything under the lesson's
second `#` heading is its end quiz, and every `##` under that heading is one
question. `docs/samples/end-quiz.md` has one of each type.

````markdown
# Eindquiz

## Hoe vaak print deze code `hoi`?

```metadata
type: quiz-choice
id: range-stap
about: range
```

```python
for i in range(2, 8, 2):
    print("hoi")
```

```choices
- 2 keer
* 3 keer
- 4 keer
- 6 keer
```

```explanation
`range(2, 8, 2)` geeft 2, 4 en 6. Bij 8 stopt hij al.
```

## Wat geeft `len("hoi")`?

```metadata
type: quiz-answer
id: lengte
```

```answer
3
```
````

### What a question holds

- **Nothing stands between the quiz heading and its first question**, and a
  lesson has one quiz at most: a third `#` heading is a `FormatException`. The
  heading's text is for whoever reads the file. The app names the quiz in the
  reader's own language.
- **A question is not a step.** It adds no progress dot, keeps no tick and has
  no address of its own. Its `metadata` takes a `type`, an `id` and an `about`,
  and nothing else.
- **`type` is `quiz-choice` or `quiz-answer`.** A quiz type among the steps is
  refused, and so is a step type in the quiz.
- **`id` is required**, unique within the quiz and the same in every
  translation.
- **`about` MAY name the step the question is about**, by its section `id`. The
  results link a wrong answer to that step. A step this version leaves out for
  its `runtime` links nowhere.
- **The `##` heading is the question.** Prose and worked examples under it are
  shown with it, so a question can show code to read.
- **A `quiz-choice` MUST carry a `choices` block**: one choice per line, after
  `-` and a space when it is wrong and after `*` and a space when it is the
  right one. Exactly one is right, there are at least two, and no two are the
  same. Each is inline markdown. They are shown in an order dealt from the
  question's `id`, the same on every visit.
- **A `quiz-answer` MUST carry an `answer` block**, and every line of it is an
  answer that counts. A typed answer is held to them the way a prediction is
  held to the output: spaces at the end are forgiven and nothing else is, so
  case, quotes and spaces inside all count. List every spelling you accept.
- **Either MAY carry an `explanation`**: inline markdown on why the right answer
  is right, shown with the results.
- **No other block.** A question has no editor, nothing runs and no validator
  checks it.
- **A project has no quiz.**

Every translation asks the same questions: the same ids in the same order, of
the same types and about the same steps, with as many choices and the right one
in the same place. A score is kept per lesson and not per language.
`test/content/lessons_test.dart` holds that for the lessons that ship.

## `###` inside a section — foldable subheadings

Within a section's prose, every `###` heading becomes a block the student can
fold away by pressing it. The prose before the first `###` stays put, and a
section with no `###` renders exactly as it always did.

End a heading with **`{collapsed}`** to have that one arrive folded:

```markdown
### Sorted by paradigm

Always open, because it is the point of the section.

### The full list of languages {collapsed}

Folded on arrival — reference material, not something to read straight through.
```

The marker is stripped from the title and only counts at the very end of the
line, so a heading may still mention `{collapsed}` in its own text.

Three things to know:

- **Folding is not remembered.** Leave the step and come back and every group is
  back in the state its heading asked for. It is a reading convenience, not
  progress — see *Progress* in `CLAUDE.md`.
- **A `###` inside a fenced block is code**, not a heading, so a Python sample
  containing one will not cut the prose in half.
- **`####` and deeper are left alone.** They render as ordinary headings inside
  whichever group they fall in.

## A list of emoji — each item its own bullet

A list whose items all open with an emoji is drawn with that emoji in place of
the bullet. The text starts after it, so a line that wraps stays clear of the
emoji the way it stays clear of a bullet.

```markdown
- ❓ `input` asks a question and waits for Enter.
- 🏷️ What was typed comes back, so keep it in a variable.
- 🔤 It is always text, even when only digits were typed.
```

Four things to know:

- **Every item, or none.** One item without an emoji and the whole list keeps
  its bullets, emoji and all, so a list is never drawn half each way.
- **An emoji, a space, then text.** `- ❓` on its own and `- ❓text` are ordinary
  items. So is `- © text`: a character that needs a variation selector to be an
  emoji is text without one.
- **Only a list at the left margin.** A list nested under another item is left
  to the renderer, and so is one inside a fenced block.
- **A line that continues an item MUST be indented.** Markdown lets a paragraph
  run on unindented under its item; here that line ends the list and becomes a
  paragraph below it.

Anywhere else that reads the file, a preview on GitHub included, it is still an
ordinary list with an emoji at the start of each item.

## A table — scrolls sideways when it does not fit

A GitHub table is drawn in a frame with its header row shaded, in text a little
smaller than the prose around it.

```markdown
| | Lijst | Set |
| --- | --- | --- |
| Leeg | `[]` | `set()` |
| Volgorde | ja | nee |
```

Four things to know:

- **A column narrows down to its longest word and no further.** When the
  columns still do not fit, the table keeps those widths and scrolls sideways.
  On a phone a table of four or five columns usually does, so keep cells short.
- **The row of dashes under the header needs a `|`.** Without one, `---`
  underlines a heading instead.
- **A table ends at the first blank line**, as it does for the renderer.
- **Only a table at the left margin.** One indented under a list item is left to
  the renderer, which draws it in the same style but cannot scroll it, and one
  inside a fenced block is code.

## Why the role rides in the fence language

Eight words are reserved outright rather than read as a language: `metadata`,
`pairs`, `explanation`, `stdin`, `file`, `done-when`, `choices` and `answer`.
None of them is code, so there is no suffix
to strip and nothing to hand a highlighter — colouring a student's typed name as
an identifier is exactly the wrong reading of it. `file` is the one that takes a
word after it, the file's name; every other fence ignores what follows its first
word.

` ```python-assignment ` parses with the stock `markdown` package —
the language becomes `class="language-python-assignment"` on the `code` element,
so no custom block syntax and no fork is needed. The loader strips the
`-assignment` / `-validator` suffix before handing `python` to the syntax
highlighter, which would not recognise the full name.

`Lesson.parse` reads the file line by line and escapes nothing, so a block
reaches CPython as it was written. A parser that HTML-escaped block text would
hand it `print(&quot;hi&quot;)`, which fails at runtime rather than here.
`test/services/lesson_test.dart` asserts no `&quot;` survives into any block.

## `<lang>-predict` — predict the output

A `predict-output` section carries one `<lang>-predict` block in place of an
assignment and a validator. The student reads the program, writes what they
think it prints, and only then is it run.

````markdown
## Wat komt eruit?

```metadata
type: predict-output
id: predict-print
emoji: "🔮"
```

Denk eerst zelf na over wat er op het scherm verschijnt.

```python-predict
print("Hallo")
print(42)
print("Hallo", 42)
```

```explanation
De derde regel is de verrassing: geef je `print` méér dan één ding, dan zet
Python er zelf een **spatie** tussen.
```
````

### The interpreter is the answer key

**A lesson file states no expected output**, and there is nowhere to put one.
The program is run and what it printed is what the prediction is held against,
so the answer cannot drift from the code beside it the way a hand-written one
can. `tool/try_lesson.dart <lesson.md> <n>` runs the block and prints what a
student will be measured against — check a new step with it.

Two rules follow, and neither is enforced by the parser:

- **The program MUST be deterministic.** No `random` and no clock. Input is
  allowed when the section scripts it in a `stdin` block or gives it a `file`
  block, because a scripted read is the same read for every student; without one
  there is nothing to read and `input()` stops the program with `EOFError`. The same program has to print the
  same thing for every student, on every visit.
- **It MUST print something.** A program with no output has nothing to predict.
  The parser refuses an *empty block*, but it cannot see that `x = 1` prints
  nothing — that is the author's to catch, and `try_lesson.dart` will show it.

### How a prediction is compared

Line by line, with trailing whitespace and surrounding blank lines removed from
both sides — `print` ends every line with a newline that no student can type on
purpose, and a keyboard leaves trailing spaces nobody can see.

**Everything else counts**: case, quotes, and the spaces `print` puts between
arguments. `Hallo42` is not `Hallo 42`, and `42` is not `"42"`. That is the
whole exercise — write a step whose surprise is one of those differences.

### A wrong prediction still completes the step

The output is shown either way, the prediction is read back beside it, and the
step is ticked. Getting it wrong is not a failure state: the surprise is the
lesson, and hiding the answer to make the student guess again turns it into a
lock. What decides the tick is that the program ran.

### `explanation` — the feedback half

Optional, and only on this type. Inline markdown, rendered the way prose is,
shown **under** the answer and to everyone — the student who guessed right has
learned no more about *why* than the one who did not.

It is refused on every other type: it is shown with the answer to a prediction,
and no other kind has an answer to show it with. An empty one is a
`FormatException`, the same as an empty program.

## `<lang>-order` — put the lines in order

An `order-lines` section carries the program's own lines, which the student
arranges into a working one. The rung between reading a worked example and
writing code from nothing: the syntax is given, so what is being practised is the
shape of the program.

````markdown
## Zet het programma in elkaar

```metadata
type: order-lines
id: order-answer
emoji: "🔀"
```

Zet de regels in de goede volgorde.

```python-order
print("Het antwoord is:")
print(42)
print("Klaar!")
```

```python-distractors
print("42")
```

```python-validator
program.allow_only("call")

if program.calls("print").with_any_args("42"):
    raise Exception("Getallen schrijf je zonder aanhalingstekens.")
if output != "Het antwoord is:\n42\nKlaar!":
    raise Exception("Eerst `Het antwoord is:`, dan `42`, dan `Klaar!`.")
```
````

### What is checked is the program, never the order

The assembled lines are run through the section's ordinary validator, exactly the
way a typed answer is. **The arrangement is never compared against the block.**
An order that is different but correct passes, which is the whole reason it is
checked this way — and the validator you would write for the same task as an
`exercise` works here unchanged.

Write the block **in the right order**. That order is the one the board never
deals: the shuffle is derived from the section's `id`, and a deal that came back
sorted is rotated, so a student cannot read the answer off the board.

The student drags a line into any gap, taps an available one to append it, or
uses the move-up and move-down semantics actions a screen reader offers. None of
that changes what you write here.

- **At least two lines.** One line is already in order.
- **Blank lines are dropped** — a blank line is a gap in the source, not a tile.
- **Leading whitespace is kept.** The indentation belongs to the line and travels
  with it, so the student arranges a program rather than also having to indent
  it. Write the block exactly as the finished program looks.

### `<lang>-distractors` — lines that belong to no answer

Optional, and only on this type. They sit among the available lines to be left
there, and they need nothing of the board: a distractor that is used makes the
assembled program wrong, and the validator says so the way it would about any
other mistake.

The best distractor is one the **output cannot catch**. `print("42")` beside
`print(42)` prints the same characters, so only a check on the tree —
`program.calls("print").with_any_args("42")` — can tell them apart. That is the
kind of distinction a lesson is trying to teach, and `docs/samples/order-lines.md`
plus the step shipped in lesson 01 are both built this way.

### Checking a step you have written

`tool/try_lesson.dart` runs an `order-lines` step with **the author's own order**
when given no `--code`, which is what proves the intended answer actually passes
the validator beside it:

```bash
fvm dart run tool/try_lesson.dart <lesson.md> <n>
fvm dart run tool/try_lesson.dart <lesson.md> <n> --code 'print(2)\nprint(1)'
```

## `stdin` — scripted standard input

A section that hands a program to the interpreter may say what that program reads
on standard input. That is what lets an exercise use `input()`, which the course
material this app was built for leans on heavily.

````markdown
## Vraag een naam

```metadata
type: exercise
id: ask-a-name
emoji: "🙋"
```

Vraag om een naam en groet die daarna.

```stdin
Sanne
```

```python-assignment
naam = input(...)
```

```python-validator
if not output.endswith("Hallo Sanne"):
    raise Exception("Groet de naam die is ingevoerd, met `Hallo` ervoor.")
```
````

One line per line, **kept verbatim**: leading whitespace, trailing spaces and
interior blank lines all survive, because every one of them is something a
student could type at a prompt. A terminating newline is added so the last line
is a whole line. An empty block is a `FormatException`; a block that is a single
empty line is one empty answer and is allowed.

It is a plain `stdin` fence, not `<lang>-stdin`. What is typed at a prompt is not
code in any language, so there is no suffix to strip and nothing to hand a syntax
highlighter.

### The student is always shown it

The text appears in a card labelled **Invoer**, beside the editor or under the
program. That is not a courtesy: a validator that feeds 7 and 3 while the prose
says nothing makes a step that cannot be passed by reading it, and restating the
input in prose is one more thing that can drift from the block it is written in.

### The output reads like a terminal

The harness writes every line the program reads back into its output, straight
after the prompt, the way a terminal shows what is typed and moves to a new line
on Enter. A program that prompts and then greets produces what a student would
see in PyCharm:

```text
Naam? Sanne
Hallo Sanne
```

Without that, the prompt and the next `print` ran together on one line —
`Naam? Hallo Sanne` — which is a picture of `input` no student meets anywhere
else.

Two things follow for a validator. **`output` includes the prompts and the typed
answers**, so `output == "Hallo Sanne"` will not pass; compare the whole thing or
use `endswith`. And a `predict-output` step asks the student to predict the
typed lines too, which is right: that is what the screen shows.

Only reading is echoed — `input()`, `sys.stdin.readline()`, iterating over
`sys.stdin`. It wraps `sys.stdin` rather than `input` itself, so a read past the
end is still CPython's own `EOFError`, with nothing of the harness in the
traceback.

### Reading past the end is the student's own crash

A program that calls `input()` more times than there are lines stops with
`EOFError: EOF when reading a line`. It reaches the screen as their own
traceback, not as a failed check, because the program did not finish.

**Script at least as many lines as any correct answer reads.** That is the
author's rule, and nothing enforces it. `tool/try_lesson.dart` prints the input
and its line count above the code for exactly this reason:

```text
stdin (2 lines):
    7
    3
```

## `file` — a file beside the program

A section that hands a program to the interpreter may give it files to read.
Each `file` block is one file, named by the word after `file`, and before every
run it sits in the program's working directory with exactly that text. That is
what lets a step read a CSV with Python's own `csv` module.

````markdown
## Het gemiddelde cijfer

```metadata
type: exercise
id: read-a-csv
emoji: "📊"
```

Naast je programma staat `cijfers.csv`. Toon het gemiddelde cijfer.

```file cijfers.csv
naam,cijfer
Sanne,7.5
Tim,4.5
```

```python-assignment
import csv

with open("cijfers.csv") as bestand:
    regels = list(csv.reader(bestand))
```

```python-validator
...
```
````

The program opens it by that plain name, `open("cijfers.csv")`, in the browser
and under `tool/try_lesson.dart` alike. `docs/samples/file.md` has a step that
reads one, a step that writes one and a prediction about one.

- **The text is kept verbatim** and ends in a newline, like `stdin`. An empty
  block is an empty file. A file that holds a fence of its own is opened with a
  longer fence, as anywhere in markdown.
- **A name is one word**: letters, digits, dots, dashes and underscores, no
  folder. Two files in one section may not share a name, whatever their case.
- **`main.py` and `tmp` are refused**, because the app uses both, and so is any
  `.py` file. The working directory is first on `sys.path`, so a module there
  would be imported in place of the standard library's, by the checks as well.
- **No byte order mark.** Excel writes one, and `csv` would read it as part of
  the first heading. Save the file as UTF-8 without one.
- **Every section carries its own.** Steps that read the same file each carry
  the block, or each include the same file with `{{#include}}`, which keeps a
  long CSV out of the lesson:

  ````markdown
  ```file cijfers.csv
  {{#include cijfers.csv}}
  ```
  ````

- **Keep it under 32 KB.** It travels in the course bundle once per locale and
  in every run. `test/content/lessons_test.dart` holds that.
- **Every translation names the same files** in the same sections. The text in
  them may be translated, so only the names are compared.

### The student opens it with a button

Each file is a button with its name, in a card labelled **Bestanden** beside the
editor or under the program, the way `stdin` is shown under **Invoer**. The
button opens the file in a dialog, so a long file costs the step one button and
does not push Run off the screen.

### The program may change it

A file is not read-only. A program can overwrite it, add to it or delete it, and
**the next run starts from the lesson's text again**. So a step can ask for a row
to be added to `cijfers.csv` and check that it was.

### What the program wrote is shown too

After a run, every file the program created or changed in its working directory
is a button under the output, in a card labelled **Geschreven bestanden**. A file
the lesson gave and the program changed says *gewijzigd*. The dialog offers the
text to copy and, in the browser, to download. A file that is not text says so
and shows nothing, and a large one shows its start.

`/tmp` is not shown: it is somewhere to put a file nobody needs to see. A step
whose point is the file it writes has the program write it under a plain name.

## `pairs` — a match-the-pairs board

A `match-pairs` section carries one `pairs` block in place of an assignment and
a validator. The board **is** the check: the step passes the moment its last
pair lands, and there is nothing to run.

````markdown
## Wat hoort bij elkaar?

```metadata
type: match-pairs
id: printing-pairs
emoji: "🧩"
```

Zet de stukjes bij elkaar die samen één kloppende zin vormen.

```pairs
`print("Hallo")`
… toont de tekst Hallo.

`print(42)`
… toont het getal 42, zonder aanhalingstekens eromheen.
```
````

**One pair per paragraph, two lines each.** The two lines are the pair's two
halves and a blank line ends the pair. Which of them is written first changes
nothing the student sees — the board deals both halves of every pair into one
pool — so write them in the order the pair reads.

That shape rather than YAML or a `left | right` separator, because a tile is
arbitrary text: `print("a: b")` is not a plain YAML scalar, and any separator
character turns up inside a tile sooner or later. A blank line cannot.

- **Every tile is dealt into one pool**, by a shuffle derived from the section's
  `id` — so the board comes back the same way after a step away and stands the
  same in both translations, and the order the file lists pairs in is never the
  order the student sees. One pool, and not a block of first halves over a block
  of second ones: split, the board says which half of a pair a tile is before
  the student has read a word of it, which is half of every pair narrowed down
  for them.
- **At least two pairs.** One pair is not a game.
- **Both halves are inline markdown**, rendered the way prose is, so a tile may
  name a function in `code` spans.
- **A tile is a square**, so keep a half short enough to sit in one. Longer text
  is not lost — the tile scrolls rather than overflowing — but a tile that has to
  be scrolled cannot be read at a glance, which is all the time a matching game
  gives it.
- A paragraph of anything but two lines is a `FormatException`, and so is a
  `pairs` block on a section of another type, or a `match-pairs` section
  without one.

### The `…` is the lesson's, not the format's

The second halves above open with an ellipsis because those particular pairs are
sentences cut in two, and it tells the reader which end of one they are holding.
**Nothing parses it**, and nothing needs it: a pair may just as well be a
function and what it does, or a word and its translation, where neither half has
to announce itself.

It is worth knowing that the board is where the ellipsis earns its keep, though.
Every tile is dealt into one pool, so the words on a tile are the **only** thing
that can say which end of a pair it is. A pair whose halves need telling apart
has to say so in its own text, the way the ellipsis does.

Progress works as it does everywhere else: solving the board records the
section's `id`, and a `match-pairs` step marked `optional: true` can be skipped
without recording anything.

## `run: pytest` — unit tests

An `exercise` or `quick-exercise` may say `run: pytest`. The Run button then runs
pytest on the student's file instead of running it as a program. `file:` names the
editor's file. A `file` block may then hold a Python module, which no other step
allows, and it is shown as code above the editor instead of as a button in the
files card. A data file beside it stays a button, as on any step.

````markdown
## Tests die de fout vinden

```metadata
type: exercise
id: tests-voor-deel
run: pytest
file: test_rekenmachine.py
```

Schrijf tests voor `deel`.

```file rekenmachine.py
def deel(a, b):
    if b == 0:
        raise ValueError("delen door nul")
    return a / b
```

```python-assignment
from rekenmachine import deel
```

```python-validator
program.require_aaa()
if run_tests(replace={"rekenmachine.py": ("if b == 0", "if b == 1")}).passed:
    raise Exception("Test ook wat er gebeurt als je door 0 deelt.")
```
````

Either half can be the student's. Above, they write the tests for a given module.
With `file: korting.py` and a given `test_korting.py`, they write the code until
the given tests pass. `docs/samples/pytest.md` has one of each.

### The rules

- `file:` is required, and names a module: letters, digits and `_`, ending in
  `.py`. So does every `file` block whose name ends in `.py`, and none of them
  has the editor's name. The other rules of `file` blocks hold as on any step.
- At least one module is `test_*.py` or `*_test.py`, which is what pytest collects.
- Do not name a module after one in the standard library, such as `random.py`.
  The working directory comes first on `sys.path`, so it would be imported in
  its place, by pytest as well. Nothing checks this for you.
- No file may be called after what pytest imports: `pytest`, `_pytest`, `py`,
  `pluggy`, `iniconfig`, `packaging` or `pygments`. It would be imported instead.
- No `stdin` block. pytest makes `input()` raise inside a test, so a test that
  reads input has to patch `input` instead, which is what a mocking lesson wants.
- The validator block is optional.

### What decides the verdict

The tests run first, and decide on their own until they all pass:

| pytest found | The student sees |
| --- | --- |
| A `SyntaxError`, or a file it cannot import | The crash banner, with pytest's reason |
| No tests | "pytest vond geen tests", in the app's language |
| A test that failed or errored | "Nog niet elke test slaagt", and which one |
| Every test passed | The validator runs, or the step passes when there is none |

A failing test is never a crash: in either kind of step it means the student's
half is wrong. Below the verdict, a list shows each test with its outcome and
pytest's one-line reason, above pytest's own report.

### What the validator gets

Besides `code`, `output` and `program`, a pytest step's validator gets:

| Name | Meaning |
| --- | --- |
| `results` | The run the student just saw, as a `TestRun` |
| `run_tests(replace=None, files=None)` | Runs pytest again on the student's files, changed first, and returns a `TestRun` |

`output` is pytest's report. **Do not compare it letter for letter**: the host
python of `tool/try_lesson.dart` and the browser word it differently.

`run_tests` is how a step checks that the student's tests catch a bug. Give it a
mutant: the given file with one change, which good tests fail on.

```python
for old, new, hint in [
    ("if b == 0", "if b == 1", "Test ook wat er gebeurt als je door 0 deelt."),
    ("return a / b", "return a // b", "Test een deling die niet precies uitkomt."),
]:
    if run_tests(replace={"rekenmachine.py": (old, new)}).passed:
        raise Exception(hint)
```

- `replace` maps a file to one `(old, new)` pair or a list of them. Every
  occurrence of `old` is replaced, and an `old` that does not occur raises
  `ValueError`, so a typo in a mutant cannot pass for a mutant that is caught.
- `files` adds or replaces whole files.
- Each call takes about 20 ms in the browser. A handful of mutants per step is
  fine.

A `TestRun` has:

| Name | Meaning |
| --- | --- |
| `.passed` | At least one test ran, and none failed or errored |
| `.failed` | The names of the tests that failed or errored |
| `.tests` | Each test, as a `TestResult` with `.name`, `.outcome` (`passed`, `failed`, `error`, `skipped`), `.passed` and `.message` |
| `run["test_deel"]` | One test by name; `KeyError` when there is none |
| `.errors` | What pytest could not collect |

A `TestRun` is not true or false. `if run_tests():` raises a `TypeError` that
says to ask for `.passed`, because "ran" and "passed" are both natural readings.

### Arrange, Act, Assert

`program.require_aaa()` raises unless every test marks its three parts with a
comment, once each and in this order:

```python
def test_deel():
    # Arrange
    a, b = 7, 2
    # Act
    uitkomst = deel(a, b)
    # Assert
    assert uitkomst == 3.5
```

A test is a function whose name starts with `test`, at module level or in a
class whose name starts with `Test`. Case does not matter, and text may follow
the word: `# Act: deel 7 door 2`. One comment may mark two parts, as
`# Act / Assert` does around `pytest.raises`, where the call and its check are the
same `with` block. `&`, `+`, `,`, `and` and `en` work in place of `/`. Whether a
part holds any code is not checked.

Like `allow_only`, it takes a `message`. Without one the app names the test in
the reader's language (`lessonScreen_checkAaa`).

### Checking a pytest step

`tool/try_lesson.dart` and the tests run on the machine's own `python3`, which
needs the same pytest the app ships:

```bash
pip install pytest==9.1.1 pluggy==1.7.0 iniconfig==2.3.1 packaging==26.3 pygments==2.21.0
```

Without it, `try_lesson.dart` says so and the pytest tests skip.

## `<lang>-validator` — the hidden checks

The validator is a **script**, not a function. It runs in the same in-browser
CPython as the student's own code, after their program has finished, with two
names already bound:

| Name | Type | Meaning |
| --- | --- | --- |
| `code` | `str` | Exactly what the student typed |
| `output` | `str` | Their program's standard output, **with trailing whitespace stripped**. Includes any prompt the program wrote — see `stdin` below |
| `program` | `Program` | The same source, read as a tree. See *Reading the code* below |
| `results`, `run_tests` | | Only in a `run: pytest` step. See *What the validator gets* above |

It reports a failure by raising, and the exception message is what the student
sees:

```python
if "print(" not in code:
    raise Exception("Gebruik de `print`-functie om tekst uit te voeren.")
if output != "42\n3.14":
    raise Exception("`print` eerst 42, daarna 3.14.")
```

Falling off the end without raising means the step passed.

**`output` is stripped on purpose.** `print(42)` emits a trailing newline, so a
check written as `output == "42"` would otherwise never pass — the trap every
author would hit on their first validator. Interior newlines are untouched, so
`"42\n3.14"` still tests two lines.

### Reading the code, not just the output

`code` is a string, so the obvious check is `"print(" in code` — and that check
passes for `s = "print(42)"`, fails for `print ( 42 )`, and cannot tell `print(42)`
from `print("42")`. `program` reads the same source as a **tree**, so it answers
about the code the student actually wrote.

```python
if not program.calls("print"):
    raise Exception("Gebruik de `print`-functie.")
if not program.calls("print").with_args(42):
    raise Exception("Print het getal 42, zonder aanhalingstekens.")
if not program.calls("print").times(2):
    raise Exception("Gebruik twee losse `print`-regels.")
if not program.uses("for"):
    raise Exception("Gebruik een `for`-lus.")
```

Nothing here runs the student's code — the run already happened, and `output` is
what it produced. So the tree **sees a branch that never executed** and **never
sees a value that was computed**: in `x = 40 + 2` then `print(x)`, `program` sees
a call to `print` with a variable, not with `42`. Check the value in `output`;
check the shape in `program`.

### Checking a file the program wrote

The student's code and the validator are one program in one interpreter, so a
file written by the first is still there for the second:

```python
import csv, io

if not program.calls(".writerow"):
    raise Exception("Schrijf de regels weg met `writerow`.")
try:
    rows = list(csv.reader(io.StringIO(open("cijfers.csv").read())))
except FileNotFoundError:
    raise Exception("Sla het bestand op als `cijfers.csv`.")
if rows[0] != ["naam", "cijfer"]:
    raise Exception("Begin met een regel met de kopjes `naam` en `cijfer`.")
```

**Write under a plain name, like `geslaagd.csv`, and say so in the prose.** The
program's working directory is a fresh one in the browser and under
`tool/try_lesson.dart` alike, so a relative name works in both. An absolute
`/cijfers.csv` does not: `try_lesson` runs on the machine's own `python3`, where
`/` is a real filesystem that refuses it, so the step would pass in the browser
and fail for the author checking it. A file in the working directory is also the
one the student is shown under the output; one under `/tmp` is not.

**The checks see the files as the program left them.** A file the program opened
and never closed has been flushed by then, as it would be when `python main.py`
exits. A program that changed directory has been moved back, so a relative path
in a validator means the same thing it does in the prose.

The filesystem is in memory and starts empty but for the standard library, the
student's own source at `main.py`, the section's `file` blocks, an empty `/tmp`
and `/dev/null`. A `run: pytest` step runs its tests in a fresh directory under
`/tmp` instead, so nothing they write is listed under the output. **Nothing persists between runs**, so a step cannot leave a file for the
next one, and a validator that reads a file has to be written against the same
run that wrote it. The standard library archive is read-only; everything else is
fair game, up to a quota past which writes fail with `ENOSPC`.

#### What you can ask

| Question | Answers |
| --- | --- |
| `program.calls(name)` | Every call to `name`, anywhere — inside a loop or a function body included |
| `program.assigns(name)` | Every assignment with `=`, or with `name` omitted, every assignment at all |
| `program.uses(construct)` | `True`/`False` for one construct, or one group, of the table below |
| `program.allow_only(*constructs)` | Raises when anything **else** was written. See *Fencing off what a step has not taught* |
| `program.disallow(*constructs)` | Raises when any of these **was** written |
| `program.require_aaa()` | Raises unless every test marks `# Arrange`, `# Act` and `# Assert`. See *Arrange, Act, Assert* |

A name is matched **whole**. `calls("math.sqrt")` finds `math.sqrt(x)` and
`calls("sqrt")` finds the bare `sqrt(x)` that `from math import sqrt` leaves —
neither finds the other. A **leading dot** is the method on any receiver, so
`calls(".upper")` finds `naam.upper()` and `"hallo".upper()` alike.

All three **raise** on a construct they do not know rather than answering
`False`, so a typo is a loud failure in `try_lesson.dart` instead of a step no
student can pass.

#### Narrowing what came back

`calls()` and `assigns()` return a **query**, which is truthy while anything still
matches and can be narrowed further:

| Narrowed by | Means |
| --- | --- |
| `.with_args(*args, **keywords)` | **Exactly** these positional arguments, and at least these keywords |
| `.with_any_args(*args)` | These arguments, in this order, among however many others |
| `.to(value)` | *(assignments)* Assigned this value |
| `.times(n)`, `.at_least(n)`, `.at_most(n)` | How many are left. These answer `True`/`False`, so they end a chain |

`with_args` is exact on purpose: `with_args(anything)` reads as "called with one
thing", not "called with that among others" — which is `with_any_args(anything)`.
That distinction is the one every pattern language gets wrong, and getting it
wrong makes `print("Hallo", naam)` count as a call with one argument.

#### Fencing off what a step has not taught

A step one page into `print` wants calls and nothing else — no `if`, no `def`, no
loop. `allow_only` says exactly that, and keeps saying it as Python grows:

```python
program.allow_only("call")
```

That is the whole check. It raises on the first thing the student wrote that is
not a call, and falls through when there is nothing.

Widen it by naming more:

```python
program.allow_only("call", "assignment")           # calls, and storing a result
program.allow_only("call", "assignment", "if")     # ... and a branch
```

`disallow` is the other direction, for a step that has taught most things and is
banning one:

```python
program.disallow("loops")
program.disallow("import", "class")
```

**Prefer `allow_only` in an early lesson.** A ban has to name everything a student
might reach for, and misses whatever the language grows next; an allowlist is a
sentence about what the step has taught, and stays true.

##### What may be named

| Construct | Written as |
| --- | --- |
| `call` | A line that is a call — `print(42)`. A call *inside* something else is part of that thing, not this |
| `assignment` | `x = 1`, `x: int = 1`, `x += 1` |
| `if` | `if`, `elif`, and the `a if b else c` form |
| `for`, `while`, `comprehension` | The three ways to repeat |
| `break`, `continue`, `return`, `pass` | |
| `def`, `lambda`, `class`, `yield` | |
| `import` | `import x` and `from x import y` |
| `try`, `raise`, `assert` | |
| `with`, `global`, `nonlocal`, `del`, `await`, `match` | |
| `f-string` | `f"Hallo {naam}"` |
| `type-alias` | `type Punt = tuple[int, int]` |

And these **groups**, each standing for the constructs under it:

| Group | Stands for |
| --- | --- |
| `loops` | `for`, `while`, `comprehension` |
| `branches` | `if`, `match` |
| `jumps` | `break`, `continue`, `return` |
| `functions` | `def`, `lambda`, `return` |
| `control-flow` | `branches` + `loops` + `jumps` without `return`, plus `try` |

A **bare expression** — a stray `42`, a module docstring — is always allowed and
can never be named. It is not something a lesson teaches, and tripping over a
docstring would read to a student as the checker being broken.

**Depth is not a hiding place.** The whole tree is read, so a banned construct is
found however deep it sits — inside a function that is never called, in a branch
that never runs, at the bottom of a stack of `with` blocks. Nothing here recurses
either, so there is no depth at which the check itself gives out: CPython's own
parser refuses first, at 100 levels of indentation and around 200 nested
parentheses, and that arrives as a program error before any check runs.

##### The message the student reads

Both take a `message`, and it is used exactly as written — it is authored in the
lesson's own language, alongside the prose:

```python
program.allow_only("call", message="Gebruik in deze opdracht alleen `print`.")
program.disallow("loops", message="Los dit nog even zonder lus op.")
```

**Leave it out and the app says it instead**, in the reader's language rather than
the file's:

> In deze opdracht mag je geen `if` gebruiken.
>
> You may not use `if` in this exercise.

That works because the refusal travels to Dart as the construct's **name** and
not as a sentence. A Python keyword is the same word in every language, so it is
set as code; the handful of constructs with no keyword to quote — a call, an
assignment, a comprehension, an f-string, a bare expression, a type alias — have
a string per locale. The strings are `lessonScreen_checkNotAllowed` and
`lessonScreen_construct*` in `lib/l10n/`, and
`test/services/python_check_library_test.dart` holds them against the library's
own list so a new construct cannot reach a student as a bare English word.

A fallback is not a translation, though: it says *that* something is not allowed
and never *why*, or what to do instead. **Write the message on any step a student
is likely to trip over** — the fallback is there so a step is never wordless, not
so a step can go unwritten.

When several things are wrong, the student reads about the **first one they
wrote**, not whichever the checker happened to reach first.

#### Matchers

An argument is compared as a literal unless it is one of these:

| Matcher | Matches |
| --- | --- |
| `anything` | Any argument at all |
| `a_string` | Text, f-string or not — `"hoi"` and `f"Hallo {naam}"` both |
| `a_number` | A whole number or a decimal. `True` is not a number |
| `a_variable` / `a_variable("naam")` | Any name being read, or that one |
| `a_call("round")` | A call used as an argument — the `round(...)` in `print(round(x, 2))` |

A literal is compared by **type as well as value**, so `with_args(42)` rejects
`print("42")` and `print(42.0)`. A negative literal reads as the number:
`with_args(-1)` matches `print(-1)`.

```python
if not program.calls("input").with_args(a_string):
    raise Exception("Geef `input` een vraag mee, zodat de gebruiker weet wat te doen.")
if not program.calls("print").with_args(a_string, a_variable("naam")):
    raise Exception("Print een groet met daarachter de naam.")
if not program.assigns("naam").to(a_call("input")):
    raise Exception("Bewaar het antwoord van `input` in `naam`.")
```

#### It is the standard library and nothing more

`program` is built on Python's own `ast`, which ships inside
`assets/python/python315.zip`. There is no third-party package behind it and
nothing to add to `pubspec.yaml`. The source is `kCheckLibrary` in
`lib/services/python/python_check_library.dart`; the names it binds are the ones
in its `__all__`, and `ast` itself is **not** among them.

### "Hidden" means hidden from the UI, not secret

Every asset ships to the browser, so a determined student can read a validator in
devtools. That is fine for coursework — it is a teaching aid, not an exam gate.
If lessons ever need to be tamper-proof, validation has to move server-side, and
that is a different feature. **Don't write anything in a validator you would not
want a student to read.**

## Adding a lesson

1. Write it as a `.md` file anywhere under `assets/lessons/<subject>/`.
2. List it in that subject's `contents.<locale>.md`, where it belongs in the
   order.
3. Add translations as further files, each listed in the contents file of its
   own locale. Until one exists, that locale's contents file lists the lesson in
   the language it has.

No code change and no regeneration: the next build, or the next start of
`flutter run`, bundles it. `test/content/lessons_test.dart` checks
every file that ships, so an authoring mistake fails the test run rather than the
initialization screen.

The course is kept apart from the app, so point the check at wherever it lives:

```bash
LESSONS_DIR=path/to/lessons fvm flutter test test/content/
```

That directory is laid out the way `assets/lessons/` is, one folder per
subject. With no lesson files in it the check skips and says so.
