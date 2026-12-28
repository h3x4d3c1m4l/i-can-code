import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/routing/app_router.dart';
import 'package:i_can_code/routing/app_router.gr.dart';
import 'package:i_can_code/routing/catalog_anchor.dart';
import 'package:i_can_code/services/feature_toggles.dart';
import 'package:i_can_code/services/lessons/answer_match.dart';
import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/progress/code_draft_store.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:i_can_code/services/python/python_attempt_runner.dart';
import 'package:i_can_code/services/python/python_runtime.dart';
import 'package:i_can_code/services/python/section_attempt.dart';
import 'package:i_can_code/services/quiz/quiz_store.dart';
import 'package:i_can_code/views/base/screen_controller_base.dart';
import 'package:i_can_code/views/components/lesson/requirements_row.dart';
import 'package:i_can_code/views/lesson_screen/lesson_screen_view_model.dart';

class LessonScreenController extends ScreenControllerBase<LessonScreenViewModel> {

  final PythonAttemptRunner _runner = GetIt.I<PythonAttemptRunner>();
  final PythonRuntime _runtime = GetIt.I<PythonRuntime>();
  final ProgressStore _progress = GetIt.I<ProgressStore>();
  final CodeDraftStore _drafts = GetIt.I<CodeDraftStore>();
  final QuizStore _quiz = GetIt.I<QuizStore>();

  bool _disposed = false;

  /// Identifies the run in flight, so an answer that arrives after it was
  /// abandoned belongs to nobody.
  ///
  /// A stopped run still resolves — the runtime completes it rather than leaving
  /// it hanging — and by then the student may be two steps further on. Without
  /// this, that answer would land on whatever step is showing.
  int _runToken = 0;

  /// Writes the drafts out when the app is hidden. On the web that is also a
  /// tab being closed or reloaded, which takes the store's pending write with it.
  late final AppLifecycleListener _lifecycle;

  LessonScreenController({required super.viewModel, required super.contextAccessor}) {
    _lifecycle = AppLifecycleListener(onHide: () => unawaited(_drafts.flush()));
    // `/resume` and stale ids are resolved by the view model, so the address
    // still needs rewriting. After the first frame, because the accessor's
    // context does not exist before the screen has built.
    if (viewModel.addressNeedsRewrite) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(goTo(viewModel.step)));
    }
    _warmRuntime();
  }

  /// Starts the interpreter as soon as a step that runs code is in front of the
  /// student, and not before.
  ///
  /// It used to be compiled during the bootstrap, which made every student wait
  /// for 7 MB of CPython before the catalog, the one who only reads a lesson
  /// included. The VM behind the Tkinter page has always waited for a reason to
  /// start; this is the same rule for the runtime in the page. `run` awaits
  /// readiness itself, so a press that beats the compile still runs; warming it
  /// here is what keeps that press from being the first to wait.
  void _warmRuntime() {
    if (!_currentSection.kind.runsCode) return;
    unawaited(_runtime.ready().catchError((_) {}));
  }

  /// Runs the student's code for the current step and checks it.
  ///
  /// [section] is passed in because the view already resolved it for the current
  /// locale; re-resolving here could pick a different translation mid-run.
  Future<void> run(LessonSection section, String code) async {
    if (viewModel.running) return;

    unawaited(_drafts.flush());
    final token = ++_runToken;
    viewModel.startRun();
    final result = await _runner.attempt(
      code: code,
      validator: section.validator,
      stdin: section.stdin,
      files: section.files,
      mode: section.runMode,
      fileName: section.fileName,
    );
    if (_disposed || token != _runToken) return;
    viewModel.finishRun(result);
    if (!result.passed) return;

    viewModel.notePassBurst();
    await _remember(section);
  }

  /// Runs a predict-output step's own program and shows what it printed.
  ///
  /// No validator: the program is the lesson's, not the student's, so there is
  /// nothing to check about it. **The interpreter is the answer key** — what
  /// [prediction] is held against is what this run produced, which is why a
  /// lesson file states no expected output and cannot drift from the code in it.
  ///
  /// The step is recorded on a clean run whether the prediction was right or
  /// not. Seeing the difference is the step; a wrong guess with feedback on it
  /// is not a failure, and there is nothing here being graded. Only a right one
  /// gets the small burst.
  Future<void> predict(LessonSection section, String prediction) async {
    if (viewModel.running) return;

    final token = ++_runToken;
    viewModel.startRun(prediction: prediction);
    final result = await _runner.attempt(code: section.program ?? '', stdin: section.stdin, files: section.files);
    if (_disposed || token != _runToken) return;
    viewModel.finishRun(result);
    if (!result.passed) return;

    if (matchesAnswer(prediction, result.output)) viewModel.notePassBurst();
    await _remember(section);
  }

  /// Ends the run in flight — at the student's asking, or on their way out of
  /// the step it belongs to.
  ///
  /// The interpreter is terminated rather than asked to stop: `while True:`, or
  /// the `sleep(3000)` a student meant as milliseconds, never gets round to
  /// answering. Its verdict is dropped rather than shown, so stopping reads as
  /// the button going back to Run and not as a program that failed.
  Future<void> stop() async {
    if (!viewModel.running) return;

    _runToken++;
    viewModel.stopRun();
    await _runtime.cancel();
  }

  /// Picks one tile of a match-pairs board, and records the step the moment its
  /// last pair lands.
  ///
  /// [section] comes from the view for the reason [run]'s does: it is already
  /// resolved for the locale on screen.
  Future<void> pick(LessonSection section, PairHalf tile) async {
    final before = viewModel.matched.length;
    viewModel.pick(tile);

    // Only the pick that lands the last pair solves the board.
    if (viewModel.matched.length == before || viewModel.matched.length < section.pairs.length) return;

    viewModel.notePassBurst();
    // A board solved a second time has nothing left to record.
    if (viewModel.passed.contains(viewModel.step)) return;

    viewModel.markPassed();
    await _remember(section);
  }

  /// What the student last typed into [step], or null when they never changed
  /// its starter block.
  String? savedCode(int step) => _drafts.codeFor(viewModel.lesson, _sectionAt(step).id);

  /// Keeps [code] for the next visit, or forgets it when it is a starter block
  /// again.
  ///
  /// The view calls this on every change to an editor rather than on Run, so a
  /// reload also finds what was typed after the last run.
  void keepCode(int step, String code) {
    // Every locale's starter, because an editor keeps its text across a change
    // of language, and a reset after one restores the new language's starter.
    final starters = {
      for (final lesson in viewModel.lesson.translations.values) lesson.sections[step].starter ?? '',
    };
    final sectionId = _sectionAt(step).id;

    if (starters.contains(code)) {
      _drafts.forget(viewModel.lesson, sectionId);
    } else {
      _drafts.keep(viewModel.lesson, sectionId, code);
    }
  }

  /// What the student's code will run on, in the interpreter's own words.
  ///
  /// Read at build time rather than stored: the runtime is started by the
  /// initialization screen, so by the time a lesson is on screen it has already
  /// answered and the label cannot change under this screen. Null where there is
  /// no runtime to ask.
  String? get runtimeVersion => _runtime.version;

  /// The kind of the step being shown. Read off any translation —
  /// `lesson_test.dart` holds that every locale has the same sections.
  SectionKind get _currentKind =>
      viewModel.lesson.translations.values.first.sections[viewModel.step].kind;

  /// Moves to the next step, or to the lesson's end page after the last one.
  Future<void> next(int stepCount) async {
    // An info step is never run, so leaving it completes it. Marked on the way
    // out: the progress bar draws a completed step ahead of the current one, so
    // marking on arrival would lose the "you are here".
    //
    // Named rather than `!isAssignment`: a match-pairs step is not read either,
    // and it is [pick] that completes it — leaving it must not.
    if (_currentKind == SectionKind.info) {
      viewModel.markPassed();
      await _remember(_currentSection);
    }

    await _advance(stepCount);
  }

  /// Leaves an optional step without completing it.
  Future<void> skip(int stepCount) => _advance(stepCount);

  /// Back one step — off the end page onto the last step, and off the **first**
  /// step out of the lesson altogether, to its catalog.
  ///
  /// Records nothing on the way: moving backwards is reading, not progress.
  ///
  /// There is always somewhere behind the reader, which is why this no longer
  /// has a case that does nothing. The first step used to be the one place with
  /// no way back at all — and in zen mode, where the trail is put away, that
  /// left the catalog unreachable without the browser's own Back button.
  Future<void> previous(int stepCount) async {
    if (viewModel.completed) return goTo(stepCount - 1);
    if (viewModel.step == 0) return openSubject(viewModel.lesson.entry.subject);

    await goTo(viewModel.step - 1);
  }

  /// Moves one step on, or shows the lesson's end page after the last one.
  Future<void> _advance(int stepCount) async {
    if (viewModel.step + 1 < stepCount) {
      await goTo(viewModel.step + 1);
      return;
    }

    // The end page rather than the catalog: it is where the way on to the next
    // lesson lives, and where a finished lesson is actually acknowledged.
    await stop();
    viewModel.complete();
  }

  /// Moves to [step] and names it in the address, so a reload lands back here.
  ///
  /// `replace` rather than `push`, so Back leaves the lesson instead of walking
  /// it backwards a step at a time.
  Future<void> goTo(int step) async {
    // Before the move, not after: `LessonScreenViewModel.goTo` clears `running`
    // itself, and [stop] would then find nothing left to stop.
    await stop();
    unawaited(_drafts.flush());
    viewModel.goTo(step);
    _warmRuntime();
    if (_disposed || !contextAccessor.buildContext.mounted) return;

    final lesson = viewModel.lesson.translations.values.first;
    await contextAccessor.buildContext.router.replace(
      lessonRoute(
        subjectSlug: subjectSlug(viewModel.lesson.entry.subject),
        lessonId: lesson.id,
        sectionId: lesson.sections[step].id,
      ),
    );
  }

  LessonSection get _currentSection => _sectionAt(viewModel.step);

  LessonSection _sectionAt(int step) => viewModel.lesson.translations.values.first.sections[step];

  /// Records [section] as done, and notes it when that tick is what finished
  /// the lesson.
  ///
  /// Asked around the write rather than on the last step, because the last step
  /// is not always the one that completes a lesson: a student who left a gap
  /// and came back to fill it finishes it in the middle.
  Future<void> _remember(LessonSection section) async {
    final wasFinished = _progress.isFinished(viewModel.lesson);
    await _progress.markFinished(viewModel.lesson, section.id);

    if (wasFinished || !_progress.isFinished(viewModel.lesson)) return;
    viewModel.noteLessonFinished();
    await _quiz.noteLessonFinished(viewModel.lesson);
  }

  /// The lessons [lesson] recommends doing first, in [locale]. See
  /// [requirementsFor].
  List<Requirement> requirementsOf(Lesson lesson, String locale) => requirementsFor(
    lesson.requires,
    subject: viewModel.lesson.entry.subject,
    locale: locale,
    course: GetIt.I<Course>(),
    progress: _progress,
  );

  /// Opens a lesson this one recommends, over this screen, so Back returns here.
  Future<void> openRequirement(CourseLesson lesson) async {
    await stop();
    unawaited(_drafts.flush());
    if (_disposed || !contextAccessor.buildContext.mounted) return;
    await contextAccessor.buildContext.router.push(openingRoute(lesson, _progress));
  }

  /// One more burst over the end page, for the fun of it.
  void moreConfetti() => viewModel.addExtraBurst();

  /// Opens the next lesson in this subject, or the catalog when this was the
  /// last one.
  ///
  /// Lands where opening it from the catalog would: its first unfinished step,
  /// or a project's own screen. The catalog is left under it, so Back still goes there.
  Future<void> openNextLesson() async {
    final next = visibleLessonAfter(viewModel.lesson);
    if (next == null) {
      await openSubject(viewModel.lesson.entry.subject);
      return;
    }
    if (_disposed || !contextAccessor.buildContext.mounted) return;

    await contextAccessor.buildContext.router.replaceAll([
      const SubjectsRoute(),
      CatalogRoute(subjectSlug: subjectSlug(next.entry.subject)),
      openingRoute(next, _progress),
    ]);
  }

  /// Opens this lesson's catalog at [group]: scrolled to its heading, which
  /// lights up.
  Future<void> openGroup(LessonGroup group) async {
    if (_disposed || !contextAccessor.buildContext.mounted) return;
    await contextAccessor.buildContext.router.replaceAll([
      const SubjectsRoute(),
      catalogRoute(
        subjectSlug: subjectSlug(viewModel.lesson.entry.subject),
        anchor: (kind: CatalogAnchorKind.group, id: group.id),
      ),
    ]);
  }

  /// Opens the catalog for [subject].
  Future<void> openSubject(String subject) async {
    if (_disposed || !contextAccessor.buildContext.mounted) return;
    await contextAccessor.buildContext.router.replaceAll([
      const SubjectsRoute(),
      CatalogRoute(subjectSlug: subjectSlug(subject)),
    ]);
  }

  /// Returns to the app's home. Guarded on [_disposed]: the accessor is only
  /// assigned once the screen has built, so it MUST NOT be touched before.
  Future<void> leave() async {
    if (_disposed || !contextAccessor.buildContext.mounted) return;
    await contextAccessor.buildContext.router.replaceAll([const SubjectsRoute()]);
  }

  @override
  void dispose() {
    _disposed = true;
    // The catch-all behind the stops on the moves this controller makes itself:
    // a lesson can also be left by the trail, the browser's Back button or the
    // settings menu, and a program left running would hold the runtime for
    // whatever screen comes next.
    unawaited(stop());
    unawaited(_drafts.flush());
    _lifecycle.dispose();
    super.dispose();
  }

}
