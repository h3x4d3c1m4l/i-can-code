import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/l10n/generated/app_localizations.dart';
import 'package:i_can_code/services/feature_toggles.dart';
import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:i_can_code/services/progress/code_draft_store.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:i_can_code/services/python/python_attempt_runner.dart';
import 'package:i_can_code/services/python/python_runtime.dart';
import 'package:i_can_code/services/quiz/quiz_store.dart';
import 'package:i_can_code/theme/theme.dart';
import 'package:i_can_code/views/base/build_context_accessor.dart';
import 'package:i_can_code/views/components/app_button.dart';
import 'package:i_can_code/views/lesson_screen/components/prediction_verdict.dart';
import 'package:i_can_code/views/lesson_screen/components/scroll_to_on_arrival.dart';
import 'package:i_can_code/views/lesson_screen/lesson_screen.dart';
import 'package:i_can_code/views/lesson_screen/lesson_screen_controller.dart';
import 'package:i_can_code/views/lesson_screen/lesson_screen_view_model.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A runtime whose runs end only when this test says so — which is what a
/// `sleep(3000)` looks like from the outside.
class _HeldRuntime implements PythonRuntime {

  Completer<PythonResult>? _pending;

  /// How often the runtime was asked to stop. Every stop is a worker
  /// terminated, so the count is what proves a run was actually ended.
  int cancels = 0;

  /// What the last run was fed on standard input, so a section's `stdin` block
  /// can be followed all the way to the interpreter.
  String? lastStdin;

  /// The whole program the last run was handed, which is where a section's
  /// files travel.
  String? lastProgram;

  /// How often the interpreter was asked to start. It is no longer compiled
  /// during the bootstrap, so a step that runs code has to ask for it.
  int readies = 0;

  bool get isRunning => _pending != null;

  @override
  bool get isSupported => true;

  @override
  String? get version => 'Python 3.14.0';

  @override
  Future<void> ready() async {
    readies++;
  }

  @override
  Future<PythonResult> run(String code, {String stdin = ''}) {
    lastStdin = stdin;
    lastProgram = code;
    return (_pending = Completer<PythonResult>()).future;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    // The real one answers the run in flight rather than leaving it hanging,
    // with nothing worth reading in it.
    _take()?.complete(const PythonResult(stdout: '', stderr: 'Stopped.', exitCode: 130));
  }

  /// Answers the run in flight the way a program that finished would.
  void finish({required bool passed, String output = ''}) {
    _take()?.complete(
      PythonResult(
        stdout: '$output${PythonAttemptRunner.sentinel}${jsonEncode({'ok': passed, 'output': output})}\n',
        stderr: '',
      ),
    );
  }

  Completer<PythonResult>? _take() {
    final pending = _pending;
    _pending = null;
    return pending;
  }

  @override
  void dispose() {}

}

/// Two exercises, so there is a step to move on from and a last step to end on.
const List<LessonSection> _sections = [
  LessonSection(id: 'first', title: 'Eerste', kind: SectionKind.exercise, prose: '', starter: ''),
  LessonSection(id: 'guess', title: 'Raden', kind: SectionKind.predictOutput, prose: '', program: 'print(42)'),
  LessonSection(
    id: 'arrange',
    title: 'Ordenen',
    kind: SectionKind.orderLines,
    prose: '',
    lines: ['a', 'b', 'c'],
    validator: 'pass',
  ),
  LessonSection(
    id: 'asked',
    title: 'Gevraagd',
    kind: SectionKind.exercise,
    prose: '',
    starter: '',
    stdin: 'Sanne\n',
    files: {'namen.txt': 'Sanne\n'},
  ),
  LessonSection(
    id: 'guess-asked',
    title: 'Raden met invoer',
    kind: SectionKind.predictOutput,
    prose: '',
    program: 'print(input())',
    stdin: '7\n',
    files: {'getal.txt': '7\n'},
  ),
  LessonSection(
    id: 'pairs',
    title: 'Paren',
    kind: SectionKind.matchPairs,
    prose: '',
    pairs: [
      LessonPair(cue: 'kat', answer: 'cat'),
      LessonPair(cue: 'hond', answer: 'dog'),
    ],
  ),
  LessonSection(id: 'last', title: 'Laatste', kind: SectionKind.exercise, prose: '', starter: ''),
];

void main() {
  late _HeldRuntime runtime;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    runtime = _HeldRuntime();

    GetIt.I
      ..registerSingleton<Course>(
        Course(
          lessons: [
            CourseLesson(
              entry: const LessonEntry(subject: 'python', order: 1, paths: {'nl': 'x'}),
              translations: {'nl': Lesson(id: 'loops', title: 'Loops', sections: _sections)},
            ),
          ],
        ),
      )
      ..registerSingleton<FeatureToggles>(FeatureToggles())
      ..registerSingleton<ProgressStore>(ProgressStore())
      ..registerSingleton<CodeDraftStore>(CodeDraftStore())
      ..registerSingleton<NowClock>(NowClock())
      ..registerSingleton<QuizStore>(QuizStore(progress: GetIt.I<ProgressStore>(), clock: GetIt.I<NowClock>()))
      ..registerSingleton<PythonRuntime>(runtime)
      ..registerSingleton<PythonAttemptRunner>(PythonAttemptRunner(runtime));
  });

  tearDown(GetIt.I.reset);

  /// A controller sitting on [sectionId], with its run already in flight.
  ///
  /// The section id is always one the lesson has, so nothing schedules the
  /// post-frame address rewrite — that would reach for a router this test has
  /// no tree to hold.
  Future<(LessonScreenController, LessonScreenViewModel)> running({String sectionId = 'first'}) async {
    final accessor = BuildContextAccessor();
    final viewModel = LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: sectionId);
    final controller = LessonScreenController(viewModel: viewModel, contextAccessor: accessor);

    unawaited(controller.run(_sections.firstWhere((s) => s.id == sectionId), 'time.sleep(3000)'));
    await pumpEventQueue();

    expect(viewModel.running, isTrue);
    expect(runtime.isRunning, isTrue, reason: 'the run has to reach the runtime before it can be stopped');
    // The bootstrap no longer compiles CPython, so the step in front of the
    // student is what starts it.
    expect(runtime.readies, greaterThan(0), reason: 'a step that runs code starts the interpreter');

    return (controller, viewModel);
  }

  /// A view model sitting on the order-lines step, with an empty board.
  LessonScreenViewModel arranging() => LessonScreenViewModel(
    contextAccessor: BuildContextAccessor(),
    lessonId: 'loops',
    sectionId: 'arrange',
  );

  test('lines are placed where they are dropped, and put back one at a time', () {
    final viewModel = arranging()
      ..placeLine(2, 0)
      ..placeLine(0, 0);

    expect(viewModel.arranged, [0, 2], reason: 'the second went in above the first');

    viewModel.unplaceLine(0);
    expect(viewModel.arranged, [2], reason: 'the position is removed, not the line number');
  });

  test('a position past the end appends, which is what a tap asks for', () {
    final viewModel = arranging()
      ..placeLine(1, 0)
      ..placeLine(2, 99);

    expect(viewModel.arranged, [1, 2]);
  });

  test('both positions of a move are counted before it', () {
    // What a drop between two lines means: the student picks a gap in the
    // program they can see, not one in the program left after their line has
    // been lifted out of it.
    final viewModel = arranging()
      ..placeLine(0, 0)
      ..placeLine(1, 1)
      ..placeLine(2, 2)
      // The last line into the gap at the very top.
      ..moveLine(2, 0);

    expect(viewModel.arranged, [2, 0, 1]);

    // The first line into the gap below the last — without the correction it
    // would land one place short, in the middle.
    viewModel.moveLine(0, 3);
    expect(viewModel.arranged, [0, 1, 2]);
  });

  test('a move that changes nothing changes nothing', () {
    // Dropping a line back into one of the two gaps it already touches. The
    // board refuses the drop; this is the second line of defence.
    final viewModel = arranging()
      ..placeLine(0, 0)
      ..placeLine(1, 1)
      ..moveLine(1, 1)
      ..moveLine(1, 2)
      ..moveLine(5, 0);

    expect(viewModel.arranged, [0, 1]);
  });

  test('what is arranged belongs to its own step', () {
    final viewModel = arranging()
      ..placeLine(1, 0)
      ..goTo(0);

    expect(viewModel.arranged, isEmpty, reason: 'a different step has its own board');

    viewModel.goTo(2);
    expect(viewModel.arranged, [1], reason: 'stepping away and back finds the board as it was left');
  });

  /// A controller sitting on the predict-output step, with nothing yet asked.
  (LessonScreenController, LessonScreenViewModel) predicting() {
    final accessor = BuildContextAccessor();
    final viewModel = LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: 'guess');

    return (LessonScreenController(viewModel: viewModel, contextAccessor: accessor), viewModel);
  }

  /// The whole screen, opened on [sectionId].
  Widget screen(String sectionId, {Size size = const Size(900, 2000)}) => FTheme(
    data: buildAppTheme(),
    child: Localizations(
      locale: const Locale('nl'),
      delegates: AppLocalizations.localizationsDelegates,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(size: size),
          // The text field wants one for its selection handles. The app has
          // one above every screen; see `OverlayHost`.
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (_) => LessonScreen(subjectSlug: 'learn-python', lessonId: 'loops', sectionId: sectionId),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  testWidgets('the way on sits after the answer, not above it', (tester) async {
    // A prediction's explanation is the point of the step, and a Next button
    // over it is an invitation to skip it.
    await tester.pumpWidget(screen('guess'));
    await tester.pumpAndSettle();

    final run = find.text('Controleer voorspelling');

    await tester.enterText(find.byType(EditableText), '42');
    await tester.pumpAndSettle();
    await tester.tap(run);
    await tester.pump();
    runtime.finish(passed: true, output: '42\n');
    await tester.pumpAndSettle();

    // Measured after the answer arrived, because the page scrolls to it.
    final fieldBottom = tester.getBottomLeft(find.byType(EditableText)).dy;
    final answer = tester.getRect(find.byType(PredictionVerdict));
    expect(answer.top, greaterThan(fieldBottom), reason: 'the answer comes straight after the prediction');
    expect(tester.getTopLeft(run).dy, greaterThan(answer.bottom), reason: 'and the buttons after the answer');
    expect(tester.getTopLeft(find.text('Volgende')).dy, greaterThan(answer.bottom));
  });

  testWidgets('the program of a prediction can be copied once its answer is showing, and not before', (tester) async {
    // Run somewhere else first, it is no longer a prediction.
    await tester.pumpWidget(screen('guess'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Kopiëren'), findsNothing);

    await tester.enterText(find.byType(EditableText), '42');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Controleer voorspelling'));
    await tester.pump();
    runtime.finish(passed: true, output: '42\n');
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Kopiëren'), findsOneWidget);
  });

  group('the way back through a lesson says where it goes', () {
    AppButton button(WidgetTester tester, IconData icon) =>
        tester.widget(find.byWidgetPredicate((widget) => widget is AppButton && widget.icon == icon));

    /// Opens [sectionId] as a step that was passed on an earlier visit, which
    /// is what puts the way on beside the way back.
    Future<void> open(WidgetTester tester, String sectionId) async {
      await GetIt.I<ProgressStore>().markFinished(GetIt.I<Course>().lessons.single, sectionId);
      await tester.pumpWidget(screen(sectionId));
      await tester.pumpAndSettle();
    }

    testWidgets('by the step\'s number and title, as the progress bar does', (tester) async {
      await open(tester, 'guess');

      expect(button(tester, FLucideIcons.chevronLeft).tip, '1. Eerste');
    });

    testWidgets('the way on says nothing on hover', (tester) async {
      await open(tester, 'guess');

      expect(button(tester, FLucideIcons.chevronRight).tip, isNull);
    });

    testWidgets('the first step\'s way back names the catalog it leaves for', (tester) async {
      await open(tester, 'first');

      expect(button(tester, FLucideIcons.chevronLeft).tip, 'Terug naar Python');
    });

    testWidgets('the last step\'s way on has no step to name', (tester) async {
      await open(tester, 'last');

      expect(button(tester, FLucideIcons.check).tip, isNull);
    });

    testWidgets('the end page\'s way back names the last step', (tester) async {
      await open(tester, 'last');
      await tester.ensureVisible(find.text('Afronden'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Afronden'));
      await tester.pumpAndSettle();

      expect(button(tester, FLucideIcons.chevronLeft).tip, '7. Laatste');
    });
  });

  testWidgets('an answer that arrives below the window is scrolled up under the bar', (tester) async {
    const size = Size(900, 400);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(screen('guess', size: size));
    await tester.pumpAndSettle();

    final run = find.text('Controleer voorspelling');
    // Wrong, so the answer is the tall one: the prediction is read back in it.
    await tester.enterText(find.byType(EditableText), '41');
    await tester.pumpAndSettle();
    await tester.ensureVisible(run);
    await tester.pumpAndSettle();
    await tester.tap(run);
    await tester.pump();
    runtime.finish(passed: true, output: '42\n');
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byType(PredictionVerdict)).dy, ScrollToOnArrival.clearance);
  });

  test('a prediction runs the lesson\'s own program, with no checks on it', () async {
    final (controller, viewModel) = predicting();
    final section = _sections.firstWhere((s) => s.id == 'guess');

    unawaited(controller.predict(section, 'iets anders'));
    await pumpEventQueue();
    runtime.finish(passed: true, output: '42\n');
    await pumpEventQueue();

    expect(viewModel.attempt?.output, '42\n');
    // Frozen at the moment of asking, so typing into the box afterwards cannot
    // rewrite the verdict on the screen.
    expect(viewModel.prediction, 'iets anders');
  });

  test('a wrong prediction still completes the step', () async {
    // Seeing the difference is the exercise, and there is nothing being graded
    // here: what decides the tick is that the program ran, not that the guess
    // was right.
    final (controller, viewModel) = predicting();
    final section = _sections.firstWhere((s) => s.id == 'guess');

    unawaited(controller.predict(section, 'volstrekt fout'));
    await pumpEventQueue();
    runtime.finish(passed: true, output: '42\n');
    await pumpEventQueue();

    expect(viewModel.passed, contains(viewModel.step));
    expect(GetIt.I<ProgressStore>().finishedIn(GetIt.I<Course>().lessons.single), contains('guess'));
  });

  test('the visit that finishes a lesson starts the wait for its quiz', () async {
    final lesson = CourseLesson(
      entry: const LessonEntry(subject: 'python', order: 1, paths: {'nl': 'x'}),
      translations: {
        'nl': Lesson(
          id: 'loops',
          title: 'Loops',
          sections: _sections,
          quiz: const [QuizQuestion(id: 'q', title: 'Q', kind: QuizKind.answer, prose: '', accepted: ['42'])],
        ),
      },
    );
    await GetIt.I.unregister<Course>();
    GetIt.I.registerSingleton<Course>(Course(lessons: [lesson]));
    for (final section in _sections.where((section) => section.id != 'guess')) {
      await GetIt.I<ProgressStore>().markFinished(lesson, section.id);
    }
    expect(GetIt.I<QuizStore>().statusOf(lesson), isA<QuizLocked>());

    final (controller, _) = predicting();
    unawaited(controller.predict(_sections.firstWhere((s) => s.id == 'guess'), '42'));
    await pumpEventQueue();
    runtime.finish(passed: true, output: '42\n');
    await pumpEventQueue();

    expect(GetIt.I<QuizStore>().statusOf(lesson), isA<QuizWaiting>());
  });

  test('a right prediction fires the small burst, and a wrong one does not', () async {
    final section = _sections.firstWhere((s) => s.id == 'guess');

    final (wrongController, wrong) = predicting();
    unawaited(wrongController.predict(section, '41'));
    await pumpEventQueue();
    runtime.finish(passed: true, output: '42\n');
    await pumpEventQueue();

    expect(wrong.passBursts, 0);

    final (rightController, right) = predicting();
    // No trailing newline: a student cannot type the one `print` ends on.
    unawaited(rightController.predict(section, '42'));
    await pumpEventQueue();
    runtime.finish(passed: true, output: '42\n');
    await pumpEventQueue();

    expect(right.passBursts, 1);
  });

  test('the pick that solves a board fires the small burst, and no other', () async {
    final accessor = BuildContextAccessor();
    final viewModel = LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: 'pairs');
    final controller = LessonScreenController(viewModel: viewModel, contextAccessor: accessor);
    final section = _sections.firstWhere((s) => s.id == 'pairs');

    await controller.pick(section, (pair: 0, cue: true));
    await controller.pick(section, (pair: 1, cue: false));
    expect(viewModel.passBursts, 0, reason: 'a wrong pair solves nothing');

    await controller.pick(section, (pair: 0, cue: true));
    await controller.pick(section, (pair: 0, cue: false));
    expect(viewModel.passBursts, 0, reason: 'one pair is still open');

    await controller.pick(section, (pair: 1, cue: true));
    await controller.pick(section, (pair: 1, cue: false));
    expect(viewModel.passBursts, 1);

    // The board disables a matched tile, so this pick never comes from it.
    await controller.pick(section, (pair: 1, cue: true));
    expect(viewModel.passBursts, 1, reason: 'a pick on a solved board solves it no further');
  });

  test('leaving a predict step drops the answer that arrives after it', () async {
    final (controller, viewModel) = predicting();
    final section = _sections.firstWhere((s) => s.id == 'guess');

    unawaited(controller.predict(section, 'iets'));
    await pumpEventQueue();
    await controller.stop();
    runtime.finish(passed: true, output: '42\n');
    await pumpEventQueue();

    expect(viewModel.attempt, isNull, reason: 'a stopped run reports no verdict');
    expect(viewModel.prediction, isNull, reason: 'the prediction belongs to the verdict it was asked for');
  });

  test('Stop ends the run and leaves no verdict behind', () async {
    final (controller, viewModel) = await running();

    await controller.stop();

    expect(runtime.cancels, 1);
    expect(viewModel.running, isFalse, reason: 'the button goes back to Run');
    // Stopping is not something the student got wrong, so it draws no banner at
    // all — and the program's output died with the worker holding it anyway.
    expect(viewModel.attempt, isNull);

    // The stopped run still answers. That answer belongs to nobody.
    await pumpEventQueue();
    expect(viewModel.attempt, isNull, reason: 'a stopped run must not report a verdict');
    expect(viewModel.running, isFalse);
  });

  test('a section\'s scripted input reaches the runtime', () async {
    final accessor = BuildContextAccessor();
    final viewModel = LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: 'asked');
    final controller = LessonScreenController(viewModel: viewModel, contextAccessor: accessor);

    unawaited(controller.run(_sections.firstWhere((s) => s.id == 'asked'), 'print(input())'));
    await pumpEventQueue();

    expect(runtime.lastStdin, 'Sanne\n');
  });

  test('a predicted program is fed its scripted input too', () async {
    final accessor = BuildContextAccessor();
    final viewModel = LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: 'guess-asked');
    final controller = LessonScreenController(viewModel: viewModel, contextAccessor: accessor);

    unawaited(controller.predict(_sections.firstWhere((s) => s.id == 'guess-asked'), '7'));
    await pumpEventQueue();

    expect(runtime.lastStdin, '7\n');
  });

  test('a section\'s files travel with the program, run or predicted', () async {
    final accessor = BuildContextAccessor();
    final asked = _sections.firstWhere((s) => s.id == 'asked');
    final guessed = _sections.firstWhere((s) => s.id == 'guess-asked');
    final runs = LessonScreenController(
      viewModel: LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: 'asked'),
      contextAccessor: accessor,
    );

    unawaited(runs.run(asked, 'print(1)'));
    await pumpEventQueue();
    expect(
      runtime.lastProgram,
      PythonAttemptRunner.buildProgram(code: 'print(1)', validator: asked.validator, files: asked.files),
    );
    await runs.stop();

    final predicts = LessonScreenController(
      viewModel: LessonScreenViewModel(contextAccessor: accessor, lessonId: 'loops', sectionId: 'guess-asked'),
      contextAccessor: accessor,
    );
    unawaited(predicts.predict(guessed, '7'));
    await pumpEventQueue();
    expect(runtime.lastProgram, PythonAttemptRunner.buildProgram(code: guessed.program!, files: guessed.files));
  });

  test('a section without one is run with nothing to read', () async {
    final (_, _) = await running();

    expect(runtime.lastStdin, isEmpty);
  });

  test('reaching the end page stops a run in flight', () async {
    final (controller, viewModel) = await running(sectionId: 'last');

    await controller.next(_sections.length);
    await pumpEventQueue();

    expect(runtime.cancels, 1);
    expect(viewModel.completed, isTrue);
    expect(viewModel.attempt, isNull, reason: 'the end page is no place for the last step\'s verdict');
  });

  test('leaving the screen stops a run in flight', () async {
    final (controller, viewModel) = await running();

    // The catch-all: a lesson can be left by the trail, the browser's Back
    // button or the settings menu, none of which this controller drives.
    controller.dispose();
    await pumpEventQueue();

    expect(runtime.cancels, 1);
    expect(viewModel.running, isFalse);
  });

  test('a run started after a stop still gets its verdict', () async {
    final (controller, viewModel) = await running();
    await controller.stop();

    unawaited(controller.run(_sections.first, 'print(1)'));
    await pumpEventQueue();
    runtime.finish(passed: true, output: '1\n');
    await pumpEventQueue();

    expect(viewModel.running, isFalse);
    expect(viewModel.attempt?.passed, isTrue, reason: 'stopping must not wedge the button for good');
    expect(viewModel.passed, contains(0));
  });

  test('a second Run is ignored while one is already going', () async {
    final (controller, _) = await running();

    await controller.run(_sections.first, 'print(1)');

    expect(runtime.cancels, 0, reason: 'the run in flight is left alone rather than superseded here');
  });
}
