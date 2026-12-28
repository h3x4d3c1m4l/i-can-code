import 'package:flutter_test/flutter_test.dart';
import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:i_can_code/services/quiz/quiz_store.dart';
import 'package:mobx/mobx.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

CourseLesson _lesson(String id, {bool quiz = true}) => CourseLesson(
  entry: const LessonEntry(subject: 'python', order: 1, paths: {'nl': 'x'}),
  translations: {
    'nl': Lesson(
      id: id,
      title: id,
      sections: const [
        LessonSection(id: 'a', title: 'A', kind: SectionKind.info, prose: ''),
        LessonSection(id: 'b', title: 'B', kind: SectionKind.info, prose: ''),
      ],
      quiz: [
        if (quiz)
          const QuizQuestion(id: 'q', title: 'Q', kind: QuizKind.answer, prose: '', accepted: ['42']),
      ],
    ),
  },
);

final CourseLesson _loops = _lesson('loops');
final CourseLesson _plain = _lesson('plain', quiz: false);

/// 14:32 on a Monday, local time.
final DateTime _start = DateTime(2026, 12, 7, 14, 32);

void main() {
  late DateTime now;
  late ProgressStore progress;
  late NowClock clock;
  late QuizStore store;

  QuizStore fresh() => QuizStore(progress: progress, clock: clock);

  /// What a fresh store over the same storage reads back, which is what a
  /// reload produces.
  Future<QuizStatus> reloaded(CourseLesson lesson) async {
    final reloaded = fresh();
    await reloaded.load(Course(lessons: [_loops, _plain]));
    return reloaded.statusOf(lesson);
  }

  Future<void> finish(CourseLesson lesson) async {
    await progress.markFinished(lesson, 'a');
    await progress.markFinished(lesson, 'b');
  }

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    now = _start;
    progress = ProgressStore();
    clock = NowClock(source: () => now);
    store = fresh();
  });

  test('a lesson without a quiz has none, finished or not', () async {
    expect(store.statusOf(_plain), isA<QuizAbsent>());

    await finish(_plain);
    await store.noteLessonFinished(_plain);

    expect(store.statusOf(_plain), isA<QuizAbsent>());
    expect(store.hasState, isFalse);
  });

  test('an unfinished lesson has its quiz locked', () {
    expect(store.statusOf(_loops), isA<QuizLocked>());
    expect(store.hasState, isFalse);
  });

  test('finishing a lesson opens its quiz a day later, and not a minute sooner', () async {
    await finish(_loops);
    await store.noteLessonFinished(_loops);

    final until = _start.add(QuizStoreBase.wait);
    expect(store.statusOf(_loops), isA<QuizWaiting>().having((status) => status.until, 'until', until));
    expect(store.hasState, isTrue);

    now = until.subtract(const Duration(minutes: 1));
    expect(store.statusOf(_loops), isA<QuizWaiting>());

    now = until;
    expect(store.statusOf(_loops), isA<QuizReady>());
  });

  test('a lesson finished with nothing recorded has its quiz open at once', () async {
    // Finished before quizzes came in, or brought in by an imported file.
    await finish(_loops);

    expect(store.statusOf(_loops), isA<QuizReady>());
  });

  test('a lesson finished again after a restart keeps the quiz it had', () async {
    await finish(_loops);
    await store.noteLessonFinished(_loops);
    await progress.forget(_loops);

    now = _start.add(const Duration(hours: 3));
    await finish(_loops);
    await store.noteLessonFinished(_loops);

    expect(
      store.statusOf(_loops),
      isA<QuizWaiting>().having((status) => status.until, 'until', _start.add(QuizStoreBase.wait)),
    );
  });

  test('a score is kept, the last one wins, and it outlives a restart of the lesson', () async {
    await store.recordScore(_loops, correct: 3, total: 5);
    now = _start.add(const Duration(minutes: 5));
    await store.recordScore(_loops, correct: 5, total: 5);
    await progress.forget(_loops);

    expect(
      store.statusOf(_loops),
      isA<QuizDone>()
          .having((status) => status.score.correct, 'correct', 5)
          .having((status) => status.score.perfect, 'perfect', isTrue)
          .having((status) => status.score.at, 'at', now),
    );
  });

  test('the wait and the score come back after a reload', () async {
    await finish(_loops);
    await store.noteLessonFinished(_loops);
    expect(
      await reloaded(_loops),
      isA<QuizWaiting>().having((status) => status.until, 'until', _start.add(QuizStoreBase.wait)),
    );

    await store.recordScore(_loops, correct: 4, total: 5);
    expect(
      await reloaded(_loops),
      isA<QuizDone>()
          .having((status) => status.score.correct, 'correct', 4)
          .having((status) => status.score.total, 'total', 5)
          .having((status) => status.score.at, 'at', _start),
    );
  });

  test('making a quiz available opens it now and keeps its score', () async {
    await store.makeAvailable(_loops);
    expect(store.statusOf(_loops), isA<QuizReady>(), reason: 'even with the lesson not finished');

    await store.recordScore(_loops, correct: 2, total: 5);
    await store.makeAvailable(_loops);
    expect(store.statusOf(_loops), isA<QuizDone>().having((status) => status.score.correct, 'correct', 2));

    await store.makeAvailable(_plain);
    expect(store.statusOf(_plain), isA<QuizAbsent>());
  });

  test('clearing forgets every quiz, one the course no longer has included', () async {
    await store.recordScore(_loops, correct: 1, total: 5);
    await SharedPreferencesAsync().setString(QuizStoreBase.keyFor('python', 'gone'), '{"availableAt":"x"}');

    final reloadedStore = fresh();
    await reloadedStore.load(Course(lessons: [_loops]));
    await reloadedStore.recordScore(_loops, correct: 1, total: 5);
    await reloadedStore.clear();

    expect(reloadedStore.hasState, isFalse);
    expect(reloadedStore.statusOf(_loops), isA<QuizLocked>());
    expect(await SharedPreferencesAsync().getKeys(), isEmpty);
  });

  test('what it cannot read is nothing, but still something to clear', () async {
    await SharedPreferencesAsync().setString(QuizStoreBase.keyFor('python', 'loops'), 'not json');

    final reloadedStore = fresh();
    await reloadedStore.load(Course(lessons: [_loops]));

    expect(reloadedStore.statusOf(_loops), isA<QuizLocked>());
    expect(reloadedStore.hasState, isTrue);
  });

  test('a browser that refuses storage still starts, and keeps the quiz for the session', () async {
    SharedPreferencesAsyncPlatform.instance = _RefusingStorage();
    final refused = fresh();

    await refused.load(Course(lessons: [_loops]));
    await finish(_loops);
    await refused.noteLessonFinished(_loops);

    expect(refused.statusOf(_loops), isA<QuizWaiting>());
  });

  testWidgets('a waiting quiz opens by itself, on the minute it was due', (tester) async {
    await tester.runAsync(() async {
      await finish(_loops);
      await store.noteLessonFinished(_loops);
    });
    now = _start.add(QuizStoreBase.wait).subtract(const Duration(seconds: 30));
    final seen = <QuizStatus>[];
    final dispose = autorun((_) => seen.add(store.statusOf(_loops)));

    now = now.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));

    expect(seen.map((status) => status.runtimeType), [QuizWaiting, QuizReady]);
    dispose();
  });
}

final class _RefusingStorage extends InMemorySharedPreferencesAsync {

  _RefusingStorage() : super.empty();

  @override
  Future<Map<String, Object>> getPreferences(GetPreferencesParameters parameters, SharedPreferencesOptions options) =>
      throw StateError('refused');

  @override
  Future<Set<String>> getKeys(GetPreferencesParameters parameters, SharedPreferencesOptions options) =>
      throw StateError('refused');

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) => throw StateError('refused');

  @override
  Future<bool> setString(String key, String value, SharedPreferencesOptions options) => throw StateError('refused');

  @override
  Future<bool> setStringList(String key, List<String> value, SharedPreferencesOptions options) =>
      throw StateError('refused');

}
