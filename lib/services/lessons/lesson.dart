import 'package:i_can_code/services/lessons/answer_match.dart';
import 'package:i_can_code/services/lessons/course_icon.dart';
import 'package:yaml/yaml.dart';

/// What a section asks of the student.
enum SectionKind {

  /// Prose only. Nothing to write, nothing to run.
  info('info'),

  /// A short exercise. Prose and editor stack in a single column.
  quickExercise('quick-exercise'),

  /// A full exercise, in the design's two-column layout: prose on the left,
  /// editor and output on the right.
  exercise('exercise'),

  /// Match the pairs: prose, then a board of tiles the student pairs up. Asks
  /// for work but not for code, so there is no editor and nothing to run — the
  /// board itself is the check.
  matchPairs('match-pairs'),

  /// Predict the output: the lesson's own program, and a box to write what the
  /// student thinks it prints before it is run.
  ///
  /// Code runs here, but the student writes none of it, so this is not an
  /// assignment: there is no editor and no validator. **The answer key is the
  /// interpreter** — the program is run and its output compared to the
  /// prediction — so a lesson cannot state one that drifts from the code beside
  /// it.
  predictOutput('predict-output'),

  /// Put the lines in order: the program's own lines, shuffled, for the student
  /// to arrange into a working one.
  ///
  /// The rung between reading a worked example and writing code from nothing —
  /// the syntax is given, so what is being practised is the shape of the
  /// program. Checked by **running what was assembled** through the section's
  /// ordinary validator, never by comparing it against the order in the file,
  /// so an arrangement that is different but correct still passes.
  orderLines('order-lines'),

  /// One task of a project: prose, what the program does once the task is done,
  /// and a button the student presses when theirs does it.
  ///
  /// Nothing is checked here. The program runs on a board the app cannot
  /// watch, or shows windows the app does not judge, so the student's own
  /// say-so is the verdict. Only a [LessonLayout.project] has these, and it has
  /// no other kind but [info].
  task('task');

  /// What a lesson file calls it, in a section's `type`.
  final String type;

  const SectionKind(this.type);

  /// Whether the student writes and runs code here.
  ///
  /// Stated as the two kinds it is true of rather than as "not [info]":
  /// [matchPairs] is not prose either, and reading it as an assignment would
  /// have the parser demand an editor for a step that has none.
  bool get isAssignment => this == SectionKind.quickExercise || this == SectionKind.exercise;

  /// Whether the step carries hidden checks.
  ///
  /// Wider than [isAssignment] by exactly one: [orderLines] runs a program and
  /// is checked like an exercise, but the student assembles it rather than
  /// typing it, so it has no editor and no starter block.
  bool get usesValidator => isAssignment || this == SectionKind.orderLines;

  /// Whether the step hands a program to the interpreter at all.
  ///
  /// Wider than [usesValidator] by one: [predictOutput] runs its program to find
  /// out what it prints and checks nothing. This is the set that may script what
  /// that program reads on standard input.
  bool get runsCode => usesValidator || this == SectionKind.predictOutput;

  static SectionKind parse(String value) => values.firstWhere(
    (kind) => kind.type == value,
    orElse: () => throw FormatException('Unknown section type "$value".'),
  );

}

/// What a step's code runs on, from a `runtime` in the lesson's or the
/// section's `metadata`. The default is [python].
enum LessonRuntime {

  /// CPython built for wasm, in the page.
  python('python'),

  /// Python with Tk on the machine behind the Tkinter page. A project runs
  /// here, and a step of any other lesson cannot yet: see [readyIn].
  tkinter('tkinter'),

  /// MicroPython on a BBC micro:bit, written to the board over USB. Only a
  /// [LessonLayout.project] runs here.
  microbit('microbit');

  /// What a lesson file calls it, in `runtime`.
  final String runtime;

  const LessonRuntime(this.runtime);

  /// Whether a step on this runtime can be shown today in a lesson laid out as
  /// [layout].
  ///
  /// False for [tkinter] outside a project. A project shows the program's
  /// windows and leaves the verdict to the student, but a lesson step has to
  /// check them, and the harness that would check a window program a step at a
  /// time is a design and not code yet. A step that asks for it is **left out**
  /// by [Lesson.parse] rather than refused, so a course may carry one before
  /// the app can run it.
  bool readyIn(LessonLayout layout) => this != LessonRuntime.tkinter || layout == LessonLayout.project;

  static LessonRuntime parse(String value) => values.firstWhere(
    (runtime) => runtime.runtime == value,
    orElse: () => throw FormatException('Unknown runtime "$value".'),
  );

}

/// How an assignment's code is run, from `run` in the section's `metadata`.
enum SectionRun {

  /// As a program. Every step that does not say otherwise.
  script('script'),

  /// Under pytest: the editor holds one file, the section's `file` blocks the
  /// others, and pytest runs the tests among them. See `docs/lesson-format.md`.
  pytest('pytest');

  /// What a lesson file calls it, in `run`.
  final String run;

  const SectionRun(this.run);

  static SectionRun parse(String value) => values.firstWhere(
    (run) => run.run == value,
    orElse: () => throw FormatException('Unknown run "$value".'),
  );

}

/// How a lesson is walked through, from `layout` in its document-level
/// `metadata`.
enum LessonLayout {

  /// One step on screen at a time, each finished on its own. Every lesson that
  /// does not say otherwise.
  steps('steps'),

  /// One program, built up over a run of [SectionKind.task]s. Each task appears
  /// under the one before it once that one works, and all of them share one
  /// editor. It runs on [LessonRuntime.microbit] or [LessonRuntime.tkinter],
  /// whichever the lesson's own `runtime` names. See `docs/lesson-format.md`.
  project('project');

  /// What a lesson file calls it, in `layout`.
  final String layout;

  const LessonLayout(this.layout);

  static LessonLayout parse(String value) => values.firstWhere(
    (layout) => layout.layout == value,
    orElse: () => throw FormatException('Unknown layout "$value".'),
  );

}

/// What a question of a lesson's end quiz asks for, from the question's `type`.
///
/// Kept apart from [SectionKind] because a question is no step: a type of one
/// is refused where the other belongs, so a question cannot end up among the
/// steps or a step in the quiz.
enum QuizKind {

  /// Pick the one right answer out of the question's `choices`.
  choice('quiz-choice'),

  /// Type a short answer, held against the question's `answer` block.
  answer('quiz-answer');

  /// What a lesson file calls it, in a question's `type`.
  final String type;

  const QuizKind(this.type);

  /// The kind [value] names, or null where it names none.
  static QuizKind? tryParse(String value) => values.where((kind) => kind.type == value).firstOrNull;

}

/// One tile of a [SectionKind.matchPairs] board: which pair it belongs to, and
/// which of that pair's two halves it is.
///
/// A board holds two of these per [LessonPair] and deals them into one pool, so
/// picking two tiles of the same [pair] is what makes a match. A record, for the
/// value equality — a tile has to be findable in a set of picks.
typedef PairHalf = ({int pair, bool cue});

/// Two halves of one item on a [SectionKind.matchPairs] board.
///
/// The board deals both into **one pool**, so which of the two is written first
/// changes nothing the student sees. The names say how a pair is written rather
/// than how it is drawn: the thing, and then what is said about it.
///
/// Both are inline markdown, rendered the way a section's prose is, so a tile
/// may name a function in `code` spans.
class LessonPair {

  /// The half written first — what the pair is about.
  final String cue;

  /// The half written second. Not "the right one": either half is found by
  /// picking the other.
  final String answer;

  const LessonPair({required this.cue, required this.answer});

}

/// One step of a lesson — one `##` section of the markdown file.
class LessonSection {

  /// Stable across edits, unlike the section's position. Saved progress keys on
  /// this so a tick survives the author reordering a lesson.
  final String id;

  final String title;
  final SectionKind kind;

  /// The step's own emoji, from the section's `metadata`. Shown beside the
  /// title and nowhere else — a breadcrumb stays text.
  ///
  /// Nullable so a lesson missing one still opens; `test/services/lesson_test.dart`
  /// is what holds every lesson that ships to having one.
  final String? emoji;

  /// A "Verdieping": worth reading, but not required. The step carries a badge
  /// and a way past it, and skipping it stores nothing — see
  /// `docs/lesson-format.md`.
  final bool optional;

  /// The section's prose, as markdown source, with every block that has a role
  /// of its own removed: `metadata`, `<lang>-assignment`, `<lang>-validator`,
  /// `<lang>-predict`, `<lang>-order`, `<lang>-distractors`, `pairs`,
  /// `explanation`, `stdin`, `file` and `done-when`. Plain fenced blocks stay
  /// in: those are worked examples the student reads.
  final String prose;

  /// What the editor opens with. Empty for a blank start; null on an [info]
  /// section, which has no editor.
  final String? starter;

  /// The hidden checks. See `docs/lesson-format.md` for the contract.
  final String? validator;

  /// What the student matches up, from the section's `pairs` block. Empty on
  /// every kind but [SectionKind.matchPairs], which the parser holds to at
  /// least two.
  final List<LessonPair> pairs;

  /// The program whose output the student predicts, from the section's
  /// `<lang>-predict` block. Null on every kind but
  /// [SectionKind.predictOutput], which the parser holds to a non-empty one.
  ///
  /// Read, never edited: it is the question, and running it is what answers it.
  final String? program;

  /// Why the output is what it is, from the section's `explanation` block, shown
  /// **after** the answer. Inline markdown, rendered the way prose is. Null when
  /// the author wrote none, which is allowed.
  ///
  /// Optional on [SectionKind.predictOutput] and refused everywhere else: it is
  /// the feedback half of a prediction, and feedback is what turns a wrong guess
  /// from a dead end into the point of the step.
  final String? explanation;

  /// The lines a [SectionKind.orderLines] step is assembled from, **in the
  /// order the author wrote them** — which is the one order the board never
  /// deals. Empty on every other kind.
  ///
  /// Each keeps its own leading whitespace: the indentation belongs to the line
  /// and travels with it, so the student arranges a program rather than also
  /// having to indent it.
  final List<String> lines;

  /// Lines that belong to no correct program — they are on the board to be left
  /// there. Optional, and empty on every kind but [SectionKind.orderLines].
  ///
  /// They need nothing of the board: a distractor that is used makes the
  /// assembled program wrong, and the validator says so the way it would about
  /// any other mistake.
  final List<String> distractors;

  /// What the program reads on standard input, from the section's `stdin`
  /// block. Null when the section scripts none, which is every section that
  /// does not ask for one.
  ///
  /// Kept verbatim — leading whitespace, trailing spaces and interior blank
  /// lines all survive, because an empty line is a real empty answer to
  /// `input()`. It ends in a newline so the last line is a complete one.
  ///
  /// A program that reads past the end of it stops with `EOFError`, which the
  /// student sees as their own traceback.
  final String? stdin;

  /// Files beside the program, by name, from the section's `file` blocks. Empty
  /// when it declares none, and on every kind that runs nothing.
  ///
  /// Each is written into the working directory before every run, so a program
  /// may change one and the next run still starts from what the lesson wrote.
  /// The text ends in a newline unless the file is empty.
  final Map<String, String> files;

  /// What the program does once a [SectionKind.task] is done, from the
  /// section's `done-when` block. Inline markdown. Null on every other kind,
  /// and never null on a task.
  ///
  /// Shown right above the button the student presses to say it works, so the
  /// last thing read before claiming a task is what claiming it means.
  final String? doneWhen;

  /// The lessons a [SectionKind.task] leans on, by [Lesson.id], from the
  /// section's `requires`. Empty when it names none, and on every other kind.
  ///
  /// Advice, not a gate: the task opens whether or not they are finished.
  final List<String> requires;

  /// How the student's code is run. [SectionRun.script] on every kind but an
  /// assignment that declares otherwise.
  final SectionRun run;

  /// What the editor's file is called. `main.py` unless a [SectionRun.pytest]
  /// step names it, which it MUST.
  final String fileName;

  /// How many lines a [SectionKind.quickExercise] answer may run. The editor is
  /// sized to it and holds the student to it. Null on every other kind.
  ///
  /// The section's `lines` when it declares one, and otherwise one line past
  /// the starter.
  final int? maxLines;

  const LessonSection({
    required this.id,
    required this.title,
    required this.kind,
    required this.prose,
    this.emoji,
    this.optional = false,
    this.starter,
    this.validator,
    this.pairs = const [],
    this.program,
    this.explanation,
    this.lines = const [],
    this.distractors = const [],
    this.stdin,
    this.files = const {},
    this.doneWhen,
    this.requires = const [],
    this.run = SectionRun.script,
    this.fileName = 'main.py',
    this.maxLines,
  });

}

/// One question of a lesson's end quiz: one `##` section under the lesson's
/// second `#` heading.
///
/// Not a [LessonSection]. It is no step, so it counts towards no
/// [Lesson.stepCount], keeps no progress and has no address of its own.
class QuizQuestion {

  /// Shared by every translation of the lesson, like [LessonSection.id].
  final String id;

  /// The `##` heading, which is the question itself.
  final String title;

  final QuizKind kind;

  /// What stands under the question, as markdown source. Plain fenced blocks
  /// stay in, so a question can show code to read.
  final String prose;

  /// The options of a [QuizKind.choice] question, as the author wrote them and
  /// in that order. Inline markdown. Empty on a [QuizKind.answer] question.
  final List<String> choices;

  /// Which of [choices] is right. Null on a [QuizKind.answer] question.
  final int? rightChoice;

  /// Every answer a [QuizKind.answer] question takes, one per line of its
  /// `answer` block. Empty on a [QuizKind.choice] question.
  final List<String> accepted;

  /// Why the right answer is right, shown with the results. Inline markdown.
  /// Null when the author wrote none.
  final String? explanation;

  /// The step this question is about, by [LessonSection.id], which the results
  /// link to. Null when the question names none, or names a step this version
  /// leaves out (see [LessonRuntime.readyIn]).
  final String? about;

  const QuizQuestion({
    required this.id,
    required this.title,
    required this.kind,
    required this.prose,
    this.choices = const [],
    this.rightChoice,
    this.accepted = const [],
    this.explanation,
    this.about,
  });

  /// Whether [typed] is one of the [accepted] answers, held the way a
  /// prediction is (see [matchesAnswer]). Always false on a [QuizKind.choice]
  /// question.
  bool accepts(String typed) => accepted.any((answer) => matchesAnswer(typed, answer));

}

/// One lesson: a single markdown file, in one locale. Metadata, prose, starter
/// code and hidden validators all live in that file. See
/// `docs/lesson-format.md`.
class Lesson {

  /// From the document-level `metadata` block. Shared by every locale.
  final String id;

  /// The `#` heading.
  final String title;

  /// The paragraph under the heading, before the first `metadata` block. Null
  /// when the lesson does not have one.
  final String? subtitle;

  /// The lesson's own picture, from the document-level `metadata`. It stands
  /// for the lesson on its catalog tile, on its end page and wherever another
  /// screen names it.
  ///
  /// Nullable for the same reason [LessonSection.emoji] is: a lesson missing one
  /// still opens, and its tile falls back to the number.
  final CourseIcon? icon;

  /// A "Verdieping": a whole lesson that is worth reading and that nothing else
  /// depends on. The catalog lists these under a heading of their own instead of
  /// in the numbered run, so the main sequence still reads as one path.
  ///
  /// The same word as [LessonSection.optional] and the same promise: it changes
  /// what is *asked*, never what is recorded. A student who works through one
  /// earns its ticks the normal way.
  final bool optional;

  /// What this lesson's steps run on unless a step says otherwise.
  final LessonRuntime runtime;

  /// How the lesson is walked through.
  final LessonLayout layout;

  /// The feature toggle that has to be on for the lesson to be listed, or null
  /// for a lesson that is always listed. See `FeatureToggles`.
  final String? feature;

  /// The lessons worth doing before this one, by [Lesson.id], from the lesson's
  /// own `requires`. Empty when it names none, and always on a project, whose
  /// tasks name their own.
  ///
  /// Advice, not a gate: the lesson opens whether or not they are finished.
  final List<String> requires;

  /// The steps the app can show. A step for a runtime that is not ready in this
  /// [layout] is not among them: see [LessonRuntime.readyIn]. So this may be
  /// empty, which is a whole lesson written for a runtime this version cannot
  /// run, and [Course.load] leaves such a lesson out.
  final List<LessonSection> sections;

  /// The questions of the lesson's end quiz, from the `##` sections under its
  /// second `#` heading. Empty when the lesson has none, and always on a
  /// project.
  final List<QuizQuestion> quiz;

  const Lesson({
    required this.id,
    required this.title,
    this.subtitle,
    this.icon,
    this.optional = false,
    this.runtime = LessonRuntime.python,
    this.layout = LessonLayout.steps,
    this.feature,
    this.requires = const [],
    required this.sections,
    this.quiz = const [],
  });

  /// How many steps the student walks through.
  int get stepCount => sections.length;

  bool get isProject => layout == LessonLayout.project;

  bool get hasQuiz => quiz.isNotEmpty;

  /// Parses [source], one lesson file.
  ///
  /// Line-based rather than through the `markdown` package: the prose has to
  /// come back out as **source** for `flutter_markdown_plus`, which takes a
  /// string and offers no way to hand it a tree.
  ///
  /// Throws a [FormatException] naming what is wrong rather than returning a
  /// half-built lesson.
  factory Lesson.parse(String source) {
    String? id;
    String? title;
    String? subtitle;
    CourseIcon? icon;
    var optional = false;
    var runtime = LessonRuntime.python;
    var layout = LessonLayout.steps;
    String? feature;
    // Named apart from the section's `requires` below, which a task fills.
    List<String>? lessonRequires;
    final sections = <LessonSection>[];
    // Steps left out for a runtime that is not ready, so that a lesson made
    // only of those is empty rather than malformed.
    var notReady = 0;

    String? sectionTitle;
    String? sectionId;
    String? sectionEmoji;
    SectionKind? sectionKind;
    LessonRuntime? sectionRuntime;
    var sectionOptional = false;
    var prose = <String>[];
    String? starter;
    String? validator;
    // Nullable, unlike `LessonSection.pairs`: "no `pairs` block" and "a `pairs`
    // block with nothing in it" are different mistakes.
    List<LessonPair>? pairs;
    String? program;
    String? explanation;
    List<String>? ordered;
    List<String>? distractors;
    // Nullable for the same reason `explanation` is: no block and an empty one
    // are different mistakes.
    String? stdin;
    // Name and body as written. The names are checked in `flush`, past the
    // runtime check, because nothing about a step that is left out is read.
    var files = <(String, List<String>)>[];
    String? doneWhen;
    List<String>? requires;
    SectionRun? sectionRun;
    String? sectionFile;
    int? sectionMaxLines;

    // The end quiz: every `##` under the lesson's second `#` heading. The steps
    // are all read by then, so a question's `about` is checked as it is read.
    var inQuiz = false;
    final quiz = <QuizQuestion>[];
    // The ids of steps left out for their runtime, which a question may still
    // be about.
    final leftOut = <String>{};
    String? questionTitle;
    String? questionId;
    QuizKind? questionKind;
    String? questionAbout;
    var questionProse = <String>[];
    (List<String>, int)? choices;
    List<String>? accepted;
    String? questionExplanation;

    void flushQuestion() {
      final heading = questionTitle;
      if (heading == null) return;
      if (questionKind == null) {
        throw FormatException('Question "$heading" has no `metadata` block declaring its type.');
      }
      if (questionId == null) throw FormatException('Question "$heading" declares no `id`.');
      if (quiz.any((question) => question.id == questionId)) {
        throw FormatException('The end quiz has two questions with the id "$questionId".');
      }
      switch (questionKind!) {
        case QuizKind.choice:
          if (choices == null) {
            throw FormatException('Question "$heading" is a quiz-choice but has no `choices` block.');
          }
          if (accepted != null) {
            throw FormatException('Question "$heading" is a quiz-choice but carries an `answer` block.');
          }
        case QuizKind.answer:
          if (accepted == null) {
            throw FormatException('Question "$heading" is a quiz-answer but has no `answer` block.');
          }
          if (choices != null) {
            throw FormatException('Question "$heading" is a quiz-answer but carries a `choices` block.');
          }
      }
      quiz.add(
        QuizQuestion(
          id: questionId!,
          title: heading,
          kind: questionKind!,
          prose: questionProse.join('\n').trim(),
          choices: choices?.$1 ?? const [],
          rightChoice: choices?.$2,
          accepted: accepted ?? const [],
          explanation: questionExplanation,
          about: questionAbout,
        ),
      );
      questionTitle = null;
      questionId = null;
      questionKind = null;
      questionAbout = null;
      questionProse = <String>[];
      choices = null;
      accepted = null;
      questionExplanation = null;
    }

    void readQuestionMeta(YamlMap meta, String question) {
      for (final key in meta.keys) {
        if (key != 'type' && key != 'id' && key != 'about') {
          throw FormatException(
            'Question "$question" declares `$key`; a question takes a `type`, an `id` and an `about`.',
          );
        }
      }
      final type = meta['type'];
      if (type is! String) throw FormatException('Question "$question" declares no `type`.');
      questionKind = QuizKind.tryParse(type.trim()) ??
          (throw FormatException(
            'Question "$question" declares the type "$type"; a question of the end quiz is quiz-choice or quiz-answer.',
          ));
      final questionKey = meta['id'];
      if (questionKey is! String || questionKey.trim().isEmpty) {
        throw FormatException('Question "$question" declares no `id`.');
      }
      questionId = questionKey.trim();
      final about = meta['about'];
      if (about == null) return;
      if (about is! String || about.trim().isEmpty) {
        throw FormatException('Question "$question" declares an `about` that is not the id of a step.');
      }
      final step = about.trim();
      if (sections.any((section) => section.id == step)) {
        questionAbout = step;
      } else if (!leftOut.contains(step)) {
        throw FormatException('Question "$question" is `about` "$step", which is the id of no step in the lesson.');
      }
    }

    void readQuizBlock(_Fence fence, List<String> body, String line) {
      final question = questionTitle;
      if (question == null) {
        throw FormatException('The end quiz has a ${line.trim()} block before its first `##` question.');
      }
      switch (fence.role) {
        case _BlockRole.metadata:
          final meta = loadYaml(body.join('\n'));
          if (meta is! YamlMap) {
            throw FormatException('Question "$question" has a `metadata` block that is not a mapping.');
          }
          readQuestionMeta(meta, question);
        case _BlockRole.choices:
          if (choices != null) throw FormatException('Question "$question" has two `choices` blocks.');
          choices = _parseChoices(body, question);
        case _BlockRole.answer:
          if (accepted != null) throw FormatException('Question "$question" has two `answer` blocks.');
          accepted = _codeLines(body);
          if (accepted!.isEmpty) throw FormatException('Question "$question" declares an empty `answer` block.');
        case _BlockRole.explanation:
          final text = body.join('\n').trim();
          if (text.isEmpty) throw FormatException('Question "$question" declares an empty `explanation` block.');
          questionExplanation = text;
        case _BlockRole.sample:
          questionProse
            ..add(line)
            ..addAll(body)
            ..add(fence.marker);
        default:
          throw FormatException(
            'Question "$question" carries a ${line.trim()} block. A question holds prose, code to read, `choices` or '
            'an `answer`, and an `explanation`.',
          );
      }
    }

    void clearSection() {
      sectionKind = null;
      sectionId = null;
      sectionEmoji = null;
      sectionRuntime = null;
      sectionOptional = false;
      prose = <String>[];
      starter = null;
      validator = null;
      pairs = null;
      program = null;
      explanation = null;
      ordered = null;
      distractors = null;
      stdin = null;
      files = [];
      doneWhen = null;
      requires = null;
      sectionRun = null;
      sectionFile = null;
      sectionMaxLines = null;
    }

    void flush() {
      if (sectionTitle == null) return;
      final stepRuntime = sectionRuntime ?? runtime;
      // A step for a runtime that is not ready is left out, and nothing about
      // it is read: it may declare a type and carry blocks that only the
      // harness for that runtime will know.
      if (!stepRuntime.readyIn(layout)) {
        notReady++;
        clearSection();
        return;
      }
      if (sectionKind == null) {
        throw FormatException('Section "$sectionTitle" has no `metadata` block declaring its type.');
      }
      if (sectionId == null) {
        throw FormatException('Section "$sectionTitle" declares no `id`. Saved progress keys on it.');
      }
      // The project screen is the only one with a board. It runs a program on
      // a board or on the machine; a program for CPython belongs on a lesson
      // step, where it is checked.
      if (stepRuntime == LessonRuntime.microbit && layout != LessonLayout.project) {
        throw FormatException('Section "$sectionTitle" runs on microbit, but only a project runs on a micro:bit.');
      }
      if (layout == LessonLayout.project && stepRuntime == LessonRuntime.python) {
        throw FormatException(
          'Section "$sectionTitle" runs on python, but a project runs on microbit or tkinter, named by the `runtime` '
          'in the lesson\'s document-level `metadata`.',
        );
      }
      if (layout == LessonLayout.project &&
          sectionKind != SectionKind.task &&
          sectionKind != SectionKind.info) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name}; a project holds tasks and info.');
      }
      if (layout != LessonLayout.project && sectionKind == SectionKind.task) {
        throw FormatException('Section "$sectionTitle" is a task, which only a project may hold.');
      }
      if (sectionKind!.isAssignment && starter == null) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name} but has no assignment block.');
      }
      // A task may carry the project's starter. Which task may is the
      // project's question, answered once every section is read.
      if (!sectionKind!.isAssignment && sectionKind != SectionKind.task && starter != null) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name} step but carries an assignment block.');
      }
      // Wider than the editor: an order-lines step runs a program and is
      // checked like an exercise, but has nothing to type in.
      // Under pytest the tests are a check of their own, so one written to
      // pass needs nothing more.
      if (sectionKind!.usesValidator && validator == null && sectionRun != SectionRun.pytest) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name} but has no validator block.');
      }
      if (!sectionKind!.usesValidator && validator != null) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name} step but carries a validator block.');
      }
      if (sectionKind == SectionKind.matchPairs) {
        if (pairs == null) {
          throw FormatException('Section "$sectionTitle" is a match-pairs step but has no `pairs` block.');
        }
        // One pair is not a game: its two tiles are the only two on the board.
        if (pairs!.length < 2) {
          throw FormatException('Section "$sectionTitle" declares ${pairs!.length} pair(s); a board needs at least 2.');
        }
      } else if (pairs != null) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name} step but carries a `pairs` block.');
      }
      if (sectionKind == SectionKind.predictOutput) {
        if (program == null) {
          throw FormatException('Section "$sectionTitle" is a predict-output step but has no predict block.');
        }
        // A program that prints nothing has no output to predict, and the step
        // would pass on an empty answer.
        if (program!.trim().isEmpty) {
          throw FormatException('Section "$sectionTitle" declares an empty predict block; there is nothing to run.');
        }
      } else if (program != null) {
        throw FormatException('Section "$sectionTitle" is a ${sectionKind!.name} step but carries a predict block.');
      }
      if (sectionKind == SectionKind.orderLines) {
        if (ordered == null) {
          throw FormatException('Section "$sectionTitle" is an order-lines step but has no order block.');
        }
        // One line is already in order, so there is nothing to arrange.
        if (ordered!.length < 2) {
          throw FormatException(
            'Section "$sectionTitle" has ${ordered!.length} line(s) to order; arranging needs at least 2.',
          );
        }
      } else if (ordered != null || distractors != null) {
        throw FormatException(
          'Section "$sectionTitle" is a ${sectionKind!.name} step but carries an order or distractors block.',
        );
      }
      // Refused on the kinds that hand nothing to the interpreter, where a
      // scripted answer would sit in the file with nothing to read it.
      if (!sectionKind!.runsCode && stdin != null) {
        throw FormatException(
          'Section "$sectionTitle" is a ${sectionKind!.name} step but carries a `stdin` block; nothing here runs.',
        );
      }
      if (!sectionKind!.runsCode && files.isNotEmpty) {
        throw FormatException(
          'Section "$sectionTitle" is a ${sectionKind!.name} step but carries a `file` block; nothing here runs.',
        );
      }
      final seeded = _readFiles(files, sectionTitle, modules: sectionRun == SectionRun.pytest);
      _checkRun(sectionTitle, sectionKind!, sectionRun, sectionFile, seeded, stdin);
      // Optional where it belongs, refused everywhere else: it is shown with the
      // answer to a prediction, and no other kind has an answer to show it with.
      if (sectionKind != SectionKind.predictOutput && explanation != null) {
        throw FormatException(
          'Section "$sectionTitle" is a ${sectionKind!.name} step but carries an `explanation` block.',
        );
      }
      if (sectionKind == SectionKind.task) {
        // The button says "it works", so the task has to say what working is.
        if (doneWhen == null) {
          throw FormatException('Section "$sectionTitle" is a task but has no `done-when` block.');
        }
      } else if (doneWhen != null || requires != null) {
        throw FormatException(
          'Section "$sectionTitle" is a ${sectionKind!.name} step but carries a `done-when` or `requires`.',
        );
      }
      int? maxLines;
      if (sectionKind == SectionKind.quickExercise) {
        // Counted the way the editor counts: an empty starter is one empty line,
        // so an answer gets at least two. Storing something and then showing it
        // is the smallest exercise worth setting, and it does not fit in one.
        final starterLines = starter!.split('\n').length;
        maxLines = sectionMaxLines ?? starterLines + 1;
        // The editor would join the starter's last lines into one.
        if (maxLines < starterLines) {
          throw FormatException(
            'Section "$sectionTitle" declares `lines: $maxLines`, but its assignment block is $starterLines lines.',
          );
        }
      } else if (sectionMaxLines != null) {
        throw FormatException(
          'Section "$sectionTitle" is a ${sectionKind!.name} step but declares `lines`; only a quick-exercise has a '
          'line limit.',
        );
      }
      sections.add(
        LessonSection(
          id: sectionId!,
          title: sectionTitle,
          kind: sectionKind!,
          emoji: sectionEmoji,
          optional: sectionOptional,
          prose: prose.join('\n').trim(),
          starter: starter,
          validator: validator,
          pairs: pairs ?? const [],
          program: program,
          explanation: explanation,
          lines: ordered ?? const [],
          distractors: distractors ?? const [],
          stdin: stdin,
          files: seeded,
          doneWhen: doneWhen,
          requires: requires ?? const [],
          run: sectionRun ?? SectionRun.script,
          fileName: sectionFile ?? 'main.py',
          maxLines: maxLines,
        ),
      );
      clearSection();
    }

    final lines = source.replaceAll('\r\n', '\n').split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fence = _Fence.opening(line);

      if (fence != null) {
        final body = <String>[];
        var closed = false;
        for (i++; i < lines.length; i++) {
          if (fence.closes(lines[i])) {
            closed = true;
            break;
          }
          body.add(lines[i]);
        }
        if (!closed) throw FormatException('Unclosed ``` block starting at line ${i + 1}.');

        if (inQuiz) {
          readQuizBlock(fence, body, line);
          continue;
        }

        switch (fence.role) {
          case _BlockRole.metadata:
            final meta = loadYaml(body.join('\n'));
            if (meta is! YamlMap) throw const FormatException('A `metadata` block is not a YAML mapping.');
            if (sectionTitle == null) {
              id = meta['id'] as String? ?? id;
              // A lesson carried an emoji once. Left in, it would be read by
              // nothing while its author waits for it to show.
              if (meta.containsKey('emoji')) {
                throw const FormatException(
                  'The lesson declares an `emoji`. A lesson names an `icon` now; only its steps carry an emoji.',
                );
              }
              icon = _readIcon(meta) ?? icon;
              final lessonOptional = meta['optional'];
              if (lessonOptional != null && lessonOptional is! bool) {
                throw const FormatException('The lesson declares an `optional` that is not true or false.');
              }
              optional = lessonOptional as bool? ?? optional;
              // A lesson said this about itself once. Left in, it would be
              // read by nothing and the lesson would stand under no heading.
              if (meta.containsKey('group')) {
                throw const FormatException(
                  'The lesson declares a `group`. A group is a heading in the contents file of its subject now.',
                );
              }
              runtime = _readRuntime(meta, 'The lesson') ?? runtime;
              layout = _readLayout(meta) ?? layout;
              feature = _readFeature(meta) ?? feature;
              lessonRequires = _readRequires(meta, 'The lesson') ?? lessonRequires;
            } else {
              // Read by nothing, it would leave the step showing while its
              // author thinks it is hidden.
              if (meta.containsKey('feature')) {
                throw FormatException(
                  'Section "$sectionTitle" declares a `feature`. Only a lesson or the group it is listed under can.',
                );
              }
              if (meta.containsKey('icon')) {
                throw FormatException(
                  'Section "$sectionTitle" declares an `icon`. Only a lesson has one; a step carries an `emoji`.',
                );
              }
              // Every task shares one program, so a project runs on one runtime.
              if (layout == LessonLayout.project && meta.containsKey('runtime')) {
                throw FormatException(
                  'Section "$sectionTitle" declares a `runtime`. A project\'s sections run on the project\'s own, '
                  'which its document-level `metadata` names.',
                );
              }
              // Before the type, which a step for another runtime may name in
              // words this version does not know yet.
              sectionRuntime = _readRuntime(meta, 'Section "$sectionTitle"') ?? runtime;
              if (!sectionRuntime!.readyIn(layout)) {
                final leftOutId = meta['id'];
                if (leftOutId is String) leftOut.add(leftOutId.trim());
                continue;
              }

              final type = meta['type'] as String?;
              if (type == null) throw FormatException('Section "$sectionTitle" declares no `type`.');
              if (QuizKind.tryParse(type) != null) {
                throw FormatException(
                  'Section "$sectionTitle" is a $type, which only a question of the end quiz is. The quiz starts at '
                  'the lesson\'s second `#` heading.',
                );
              }
              sectionKind = SectionKind.parse(type);
              sectionId = meta['id'] as String?;
              final emoji = meta['emoji'];
              if (emoji != null && emoji is! String) {
                throw FormatException('Section "$sectionTitle" declares an `emoji` that is not text.');
              }
              sectionEmoji = (emoji as String?)?.trim();
              if (sectionEmoji != null && sectionEmoji!.isEmpty) {
                throw FormatException('Section "$sectionTitle" declares an empty `emoji`.');
              }
              final optional = meta['optional'];
              if (optional != null && optional is! bool) {
                throw FormatException('Section "$sectionTitle" declares an `optional` that is not true or false.');
              }
              sectionOptional = optional as bool? ?? false;
              requires = _readRequires(meta, 'Section "$sectionTitle"');
              sectionRun = _readRun(meta, sectionTitle);
              final file = meta['file'];
              if (file != null && file is! String) {
                throw FormatException('Section "$sectionTitle" declares a `file` that is not text.');
              }
              sectionFile = (file as String?)?.trim();
              final maxLines = meta['lines'];
              if (maxLines != null && (maxLines is! int || maxLines < 1)) {
                throw FormatException('Section "$sectionTitle" declares `lines` that is not a whole number above 0.');
              }
              sectionMaxLines = maxLines as int?;
            }
          case _BlockRole.assignment:
            starter = body.join('\n');
          case _BlockRole.validator:
            validator = body.join('\n');
          case _BlockRole.predict:
            program = body.join('\n');
          case _BlockRole.order:
            ordered = _codeLines(body);
          case _BlockRole.distractors:
            distractors = _codeLines(body);
          case _BlockRole.explanation:
            if (sectionTitle == null) {
              throw const FormatException('An `explanation` block belongs to a section, not to the lesson.');
            }
            final text = body.join('\n').trim();
            if (text.isEmpty) {
              throw FormatException('Section "$sectionTitle" declares an empty `explanation` block.');
            }
            explanation = text;
          case _BlockRole.stdin:
            if (sectionTitle == null) {
              throw const FormatException('A `stdin` block belongs to a section, not to the lesson.');
            }
            if (body.isEmpty) {
              throw FormatException('Section "$sectionTitle" declares an empty `stdin` block.');
            }
            // Deliberately not `_codeLines`: that drops blank lines and trims,
            // and a blank line here is one empty answer to `input()`. The
            // terminating newline is what makes the last line a whole line.
            stdin = '${body.join('\n')}\n';
          case _BlockRole.file:
            if (sectionTitle == null) {
              throw const FormatException('A `file` block belongs to a section, not to the lesson.');
            }
            files.add((fence.argument, body));
          case _BlockRole.doneWhen:
            if (sectionTitle == null) {
              throw const FormatException('A `done-when` block belongs to a section, not to the lesson.');
            }
            final text = body.join('\n').trim();
            if (text.isEmpty) {
              throw FormatException('Section "$sectionTitle" declares an empty `done-when` block.');
            }
            doneWhen = text;
          case _BlockRole.pairs:
            if (sectionTitle == null) {
              throw const FormatException('A `pairs` block belongs to a section, not to the lesson.');
            }
            pairs = _parsePairs(body, sectionTitle);
          case _BlockRole.choices || _BlockRole.answer:
            throw FormatException(
              '${sectionTitle == null ? 'The lesson' : 'Section "$sectionTitle"'} carries a ${line.trim()} block, '
              'which only a question of the end quiz has. The quiz starts at the lesson\'s second `#` heading.',
            );
          case _BlockRole.sample:
            // A worked example. Put the fence back so the renderer still sees
            // a code block.
            prose
              ..add(line)
              ..addAll(body)
              ..add(fence.marker);
        }
        continue;
      }

      if (line.startsWith('# ')) {
        if (title == null) {
          title = line.substring(2).trim();
          continue;
        }
        if (inQuiz) {
          throw FormatException(
            'The lesson has a third `#` heading, "${line.substring(2).trim()}". The first is its title, and the '
            'second starts its end quiz.',
          );
        }
        flush();
        sectionTitle = null;
        inQuiz = true;
        continue;
      }
      if (line.startsWith('## ')) {
        if (inQuiz) {
          flushQuestion();
          questionTitle = line.substring(3).trim();
          continue;
        }
        flush();
        sectionTitle = line.substring(3).trim();
        continue;
      }

      if (inQuiz) {
        if (questionTitle != null) {
          questionProse.add(line);
        } else if (line.trim().isNotEmpty) {
          throw FormatException('The end quiz has text before its first `##` question: "${line.trim()}".');
        }
        continue;
      }
      if (sectionTitle == null) {
        // Between the title and the first section: the lesson's subtitle.
        if (title != null && subtitle == null && line.trim().isNotEmpty) subtitle = line.trim();
      } else {
        prose.add(line);
      }
    }
    flush();
    flushQuestion();

    if (id == null) throw const FormatException('The lesson has no document-level `metadata` block with an `id`.');
    if (title == null) throw const FormatException('The lesson has no `#` title.');
    // A lesson whose every step was left out is empty on purpose, not broken.
    if (sections.isEmpty && notReady == 0) throw const FormatException('The lesson has no `##` sections.');
    if (layout == LessonLayout.project && sections.isNotEmpty) _checkProject(sections);
    // A project has no first step to show it on; each task names its own.
    if (layout == LessonLayout.project && lessonRequires != null) {
      throw const FormatException('The lesson is a project and declares a `requires`; a project puts it on a task.');
    }
    if (layout == LessonLayout.project && inQuiz) {
      throw const FormatException('The lesson is a project and has an end quiz; a project has none.');
    }
    if (inQuiz && quiz.isEmpty) throw const FormatException('The lesson\'s end quiz has no `##` questions.');

    return Lesson(
      id: id,
      title: title,
      subtitle: subtitle,
      icon: icon,
      optional: optional,
      runtime: runtime,
      layout: layout,
      feature: feature,
      requires: lessonRequires ?? const [],
      sections: sections,
      quiz: quiz,
    );
  }

  /// What only holds of a project as a whole.
  static void _checkProject(List<LessonSection> sections) {
    // Every task shares one editor, so there is one starter, and it is what
    // the editor opens with.
    final carriers = sections.where((section) => section.starter != null).toList();
    if (carriers.length > 1 || (carriers.isNotEmpty && carriers.single != sections.where(_isTask).firstOrNull)) {
      throw const FormatException('Only the first task of a project may carry an assignment block.');
    }
  }

  static bool _isTask(LessonSection section) => section.kind == SectionKind.task;

  /// A module name Python can import, which is what a Python file in a pytest
  /// step is.
  static final RegExp _moduleFile = RegExp(r'^[A-Za-z_]\w*\.py$');

  /// pytest and what it imports, from the stdlib zip. A file by one of these
  /// names would be imported in their place and break the run before any test.
  static const Set<String> _reservedModules = {'pytest', '_pytest', 'py', 'pluggy', 'iniconfig', 'packaging', 'pygments'};

  /// The rules for `run`, `file` and the Python files beside it, which only
  /// make sense together.
  static void _checkRun(
    String section,
    SectionKind kind,
    SectionRun? run,
    String? fileName,
    Map<String, String> files,
    String? stdin,
  ) {
    if (run != null && !kind.isAssignment) {
      throw FormatException('Section "$section" is a ${kind.type} step but declares a `run`; only an exercise has one.');
    }
    if (run != SectionRun.pytest) {
      if (fileName != null) {
        throw FormatException('Section "$section" names a `file` for the editor, which only a step with `run: pytest` has.');
      }
      return;
    }
    if (fileName == null) {
      throw FormatException('Section "$section" runs pytest but declares no `file` for the editor.');
    }
    final modules = [fileName, ...files.keys.where((name) => name.endsWith('.py'))];
    for (final name in modules) {
      if (!_moduleFile.hasMatch(name)) {
        throw FormatException('Section "$section" names the file "$name"; a Python file is a module name ending in .py.');
      }
      if (_reservedModules.contains(name.substring(0, name.length - 3))) {
        throw FormatException('Section "$section" names the file $name, which would hide what pytest imports.');
      }
    }
    if (files.keys.any((name) => name.toLowerCase() == fileName.toLowerCase())) {
      throw FormatException('Section "$section" gives the file $fileName, which is the editor\'s.');
    }
    if (!modules.any((name) => name.startsWith('test_') || name.endsWith('_test.py'))) {
      throw FormatException('Section "$section" runs pytest but has no test_*.py or *_test.py file to collect.');
    }
    // pytest's capture makes input() raise, so a scripted answer is never read.
    if (stdin != null) {
      throw FormatException('Section "$section" runs pytest, which reads no `stdin`.');
    }
  }

  /// The `run` [meta] declares, or null where it declares none.
  static SectionRun? _readRun(YamlMap meta, String section) {
    final run = meta['run'];
    if (run == null) return null;
    if (run is! String) throw FormatException('Section "$section" declares a `run` that is not text.');

    try {
      return SectionRun.parse(run.trim());
    } on FormatException catch (error) {
      throw FormatException('Section "$section" ${error.message[0].toLowerCase()}${error.message.substring(1)}');
    }
  }

  /// Reads a `pairs` block: one pair per paragraph, two lines each.
  ///
  /// Line-based rather than YAML because a tile is arbitrary text — `print("a:
  /// b")` is a plain scalar YAML would refuse — and because a separator
  /// character would sooner or later appear inside a tile. A blank line is the
  /// one thing that cannot.
  static List<LessonPair> _parsePairs(List<String> body, String section) {
    final pairs = <LessonPair>[];
    var block = <String>[];

    void flush() {
      if (block.isEmpty) return;
      if (block.length != 2) {
        throw FormatException(
          'Section "$section" has a pair of ${block.length} lines; a pair is two, separated from the next by a '
          'blank line.',
        );
      }
      pairs.add(LessonPair(cue: block[0].trim(), answer: block[1].trim()));
      block = <String>[];
    }

    for (final line in body) {
      if (line.trim().isEmpty) {
        flush();
        continue;
      }
      block.add(line);
    }
    flush();

    return pairs;
  }

  /// Reads a `choices` block: one choice per line, after `- ` when it is wrong
  /// and `* ` when it is the right one, the two ways markdown writes a list item.
  /// Returns the choices and which of them is right.
  static (List<String>, int) _parseChoices(List<String> body, String question) {
    final choices = <String>[];
    int? right;

    for (final line in body) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final marker = trimmed.length > 1 && trimmed[1] == ' ' ? trimmed[0] : null;
      if (marker != '-' && marker != '*') {
        throw FormatException(
          'Question "$question" has the choice "$trimmed", which starts with neither `- ` for a wrong one nor `* ` '
          'for the right one.',
        );
      }
      final text = trimmed.substring(2).trim();
      if (text.isEmpty) throw FormatException('Question "$question" has an empty choice.');
      // Two tiles saying the same thing, one right and one wrong, cannot be told apart.
      if (choices.contains(text)) throw FormatException('Question "$question" has the choice "$text" twice.');
      if (marker == '*') {
        if (right != null) throw FormatException('Question "$question" marks more than one choice right.');
        right = choices.length;
      }
      choices.add(text);
    }

    if (choices.length < 2) {
      throw FormatException('Question "$question" has ${choices.length} choice(s); a question needs at least 2.');
    }
    if (right == null) throw FormatException('Question "$question" marks no choice right; put `* ` before it.');

    return (choices, right);
  }

  static final RegExp _fileName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

  /// Reads a section's `file` blocks into the files written beside its program.
  ///
  /// [modules] allows Python files, which only a [SectionRun.pytest] step has.
  static Map<String, String> _readFiles(
    List<(String, List<String>)> blocks,
    String section, {
    bool modules = false,
  }) {
    final files = <String, String>{};
    final seen = <String>{};

    for (final (name, body) in blocks) {
      if (name.isEmpty) {
        throw FormatException('Section "$section" declares a `file` block with no name, as in ```file data.csv.');
      }
      // No folder: the browser and the machine `try_lesson` runs on would
      // otherwise have to agree on how one is made.
      if (!_fileName.hasMatch(name)) {
        throw FormatException(
          'Section "$section" declares a file named "$name"; a name is letters, digits, dots, dashes and '
          'underscores, with no folder.',
        );
      }
      // The harness writes the student's code to `main.py`, and in the browser
      // `tmp` is a folder already.
      if (name == 'main.py' || name == 'tmp') {
        throw FormatException('Section "$section" declares a file named "$name", which the app uses itself.');
      }
      // The working directory is first on `sys.path`, so a module here would
      // be imported in place of the standard library's, by the checks as well.
      // A pytest step gives modules on purpose; `_checkRun` holds their names.
      if (name.endsWith('.py') && !modules) {
        throw FormatException('Section "$section" declares a Python file "$name"; only data files may be given.');
      }
      // A Mac's filesystem cannot tell the two apart, and the browser's can.
      if (!seen.add(name.toLowerCase())) {
        throw FormatException('Section "$section" declares the file "$name" twice, ignoring case.');
      }
      // Excel writes one, and `csv` would read it as part of the first heading.
      if (body.isNotEmpty && body.first.startsWith('﻿')) {
        throw FormatException('Section "$section" declares a file "$name" that starts with a byte order mark.');
      }
      files[name] = body.isEmpty ? '' : '${body.join('\n')}\n';
    }

    return files;
  }

  /// One tile per line of an order or distractors block.
  ///
  /// Blank lines are dropped — a blank line is a gap in the source, not a tile —
  /// and trailing whitespace with them. **Leading whitespace is kept**: the
  /// indentation belongs to the line and travels with it, so a student arranges
  /// a program rather than also having to indent it.
  static List<String> _codeLines(List<String> body) =>
      body.map((line) => line.trimRight()).where((line) => line.isNotEmpty).toList();

  /// The [CourseIcon] [meta] names, or null where it names none.
  static CourseIcon? _readIcon(YamlMap meta) {
    final icon = meta['icon'];
    if (icon == null) return null;
    if (icon is! String) throw const FormatException('The lesson declares an `icon` that is not text.');

    return CourseIcon.parse(icon.trim());
  }

  /// The `layout` [meta] declares, or null where it declares none.
  /// The `feature` toggle [meta] names, or null where it names none. Spelled
  /// like a group id, which is what a group's toggle is held to as well.
  static String? _readFeature(YamlMap meta) {
    final feature = meta['feature'];
    if (feature == null) return null;
    if (feature is! String || !RegExp(r'^[a-z0-9-]+$').hasMatch(feature)) {
      throw const FormatException(
        'The lesson declares a `feature` that is not a name of lower-case letters, digits and dashes.',
      );
    }

    return feature;
  }

  /// The lesson ids `requires` in [meta] lists, or null where it lists none.
  /// [owner] is how the error names what declared it.
  static List<String>? _readRequires(YamlMap meta, String owner) {
    final required = meta['requires'];
    if (required == null) return null;
    if (required is! YamlList || required.any((id) => id is! String || id.trim().isEmpty)) {
      throw FormatException('$owner declares a `requires` that is not a list of lesson ids.');
    }

    return required.map((id) => (id as String).trim()).toList();
  }

  static LessonLayout? _readLayout(YamlMap meta) {
    final layout = meta['layout'];
    if (layout == null) return null;
    if (layout is! String) throw const FormatException('The lesson declares a `layout` that is not text.');

    try {
      return LessonLayout.parse(layout.trim());
    } on FormatException catch (error) {
      throw FormatException('The lesson ${error.message[0].toLowerCase()}${error.message.substring(1)}');
    }
  }

  /// The `runtime` [meta] declares, or null where it declares none. A name no
  /// runtime has is an author's mistake and throws; a runtime this version
  /// cannot run yet is not.
  static LessonRuntime? _readRuntime(YamlMap meta, String owner) {
    final runtime = meta['runtime'];
    if (runtime == null) return null;
    if (runtime is! String) throw FormatException('$owner declares a `runtime` that is not text.');

    try {
      return LessonRuntime.parse(runtime.trim());
    } on FormatException catch (error) {
      throw FormatException('$owner ${error.message[0].toLowerCase()}${error.message.substring(1)}');
    }
  }

}

enum _BlockRole {
  metadata,
  assignment,
  validator,
  predict,
  order,
  distractors,
  explanation,
  stdin,
  file,
  pairs,
  doneWhen,
  choices,
  answer,
  sample,
}

/// An opening code fence, with its role read off the language it declares:
/// ```` ```python-assignment ````. Stripping the `-assignment` / `-validator`
/// suffix leaves the plain language for a syntax highlighter.
class _Fence {

  static final RegExp _pattern = RegExp(r'^(\s*)(`{3,}|~{3,})\s*([^\s`]*)');

  final String marker;
  final _BlockRole role;

  /// The programming language, with any role suffix removed.
  final String? language;

  /// What follows the first word of the info string, trimmed. Only a `file`
  /// block reads it, as the file's name.
  final String argument;

  const _Fence({required this.marker, required this.role, required this.language, this.argument = ''});

  /// Reads [line] as an opening fence, or returns null if it is not one.
  static _Fence? opening(String line) {
    final match = _pattern.firstMatch(line);
    if (match == null) return null;

    final marker = match.group(2)!;
    final declared = match.group(3)!;

    if (declared == 'metadata') {
      return _Fence(marker: marker, role: _BlockRole.metadata, language: null);
    }
    // Reserved the way `metadata` is, and for the same reason: what a
    // match-pairs board holds is not a programming language.
    if (declared == 'pairs') {
      return _Fence(marker: marker, role: _BlockRole.pairs, language: null);
    }
    // Reserved for the same reason again — it is prose about the code, not code.
    if (declared == 'explanation') {
      return _Fence(marker: marker, role: _BlockRole.explanation, language: null);
    }
    // And again: what the student types at a prompt is not code in any language,
    // so there is no suffix to strip and nothing to hand a highlighter. Colouring
    // a name as an identifier is exactly the wrong reading of it.
    if (declared == 'stdin') {
      return _Fence(marker: marker, role: _BlockRole.stdin, language: null);
    }
    // Data the program reads, not code, so nothing to highlight either.
    if (declared == 'file') {
      return _Fence(
        marker: marker,
        role: _BlockRole.file,
        language: null,
        argument: line.substring(match.end).trim(),
      );
    }
    // Prose about the program again, like `explanation`.
    if (declared == 'done-when') {
      return _Fence(marker: marker, role: _BlockRole.doneWhen, language: null);
    }
    // What a quiz question offers and what it takes: words, not code.
    if (declared == 'choices') {
      return _Fence(marker: marker, role: _BlockRole.choices, language: null);
    }
    if (declared == 'answer') {
      return _Fence(marker: marker, role: _BlockRole.answer, language: null);
    }
    for (final (suffix, role) in const [
      ('-assignment', _BlockRole.assignment),
      ('-validator', _BlockRole.validator),
      ('-predict', _BlockRole.predict),
      ('-order', _BlockRole.order),
      ('-distractors', _BlockRole.distractors),
    ]) {
      if (declared.endsWith(suffix)) {
        return _Fence(
          marker: marker,
          role: role,
          language: declared.substring(0, declared.length - suffix.length),
        );
      }
    }
    return _Fence(marker: marker, role: _BlockRole.sample, language: declared.isEmpty ? null : declared);
  }

  /// A closing fence is the same character, at least as long, and carries no
  /// info string — the CommonMark rule.
  bool closes(String line) {
    final trimmed = line.trim();
    return trimmed.startsWith(marker[0]) &&
        trimmed.length >= marker.length &&
        trimmed.split('').every((char) => char == marker[0]);
  }

}
