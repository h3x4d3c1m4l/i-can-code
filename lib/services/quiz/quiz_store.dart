import 'dart:convert';

import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:mobx/mobx.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'quiz_store.g.dart';

/// The last time a student took a lesson's end quiz.
class QuizScore {

  final int correct;
  final int total;

  /// When it was handed in.
  final DateTime at;

  const QuizScore({required this.correct, required this.total, required this.at});

  bool get perfect => correct == total;

}

/// Where a lesson's end quiz stands for this student, from [QuizStore.statusOf].
sealed class QuizStatus {

  const QuizStatus();

}

/// The lesson has no end quiz.
final class QuizAbsent extends QuizStatus {

  const QuizAbsent();

}

/// The lesson is not finished, and so its quiz is not earned yet.
final class QuizLocked extends QuizStatus {

  const QuizLocked();

}

/// The lesson is finished and the quiz opens at [until].
final class QuizWaiting extends QuizStatus {

  final DateTime until;

  const QuizWaiting(this.until);

}

/// The quiz is open and has not been taken.
final class QuizReady extends QuizStatus {

  const QuizReady();

}

/// The quiz was taken, and [score] is how the last attempt went. It may be
/// taken again.
final class QuizDone extends QuizStatus {

  final QuizScore score;

  const QuizDone(this.score);

}

class QuizStore = QuizStoreBase with _$QuizStore;

/// When each lesson's end quiz opens, and the score of the last attempt.
///
/// **Per browser** and a convenience rather than a record, like
/// [ProgressStore]: every read and write swallows its own failure.
///
/// Restarting a lesson leaves its quiz alone. Clearing all progress clears it.
abstract class QuizStoreBase with Store {

  /// How long after a lesson is finished its quiz opens. Long enough that the
  /// quiz asks what the student still knows, not what is still on screen.
  static const Duration wait = Duration(hours: 24);

  /// One key per lesson, for the reason [ProgressStore.keyFor] gives.
  static String keyFor(String subject, String lessonId) => '$_prefix$subject.$lessonId';

  static const String _prefix = 'quiz.';

  final SharedPreferencesAsync _preferences;
  final ProgressStore _progress;
  final NowClock _clock;

  /// What is known about each quiz, by [keyFor]. A lesson with no entry has
  /// neither been finished since quizzes came in nor been taken.
  @observable
  Map<String, _QuizRecord> _records = {};

  /// Whether storage holds quiz state [load] did not read back: a lesson
  /// renamed or removed since, or a quiz an author took out. Nothing shows
  /// it, but a [clear] still has something to clear.
  @observable
  bool _hasUnlisted = false;

  QuizStoreBase({required this._progress, required this._clock, SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  /// Reads what was saved for every lesson with a quiz. Called once, by the
  /// initialization screen.
  ///
  /// A failure is swallowed: a browser that refuses storage MUST NOT keep the
  /// app from starting.
  Future<void> load(Course course) async {
    final loaded = <String, _QuizRecord>{};

    for (final lesson in course.lessons) {
      if (!lesson.translations.values.first.hasQuiz) continue;
      final key = _keyOf(lesson);
      try {
        final record = _QuizRecord.decode(await _preferences.getString(key));
        if (record != null) loaded[key] = record;
      } on Object {
        // Treated as "nothing saved for this quiz".
      }
    }

    final stored = await _storedKeys();
    _reset(loaded, hasUnlisted: stored.any((key) => !loaded.containsKey(key)));
  }

  /// Where [lesson]'s quiz stands now.
  ///
  /// A finished lesson with nothing recorded has its quiz open at once: it was
  /// finished before quizzes came in, or its progress was imported.
  QuizStatus statusOf(CourseLesson lesson) {
    if (!lesson.translations.values.first.hasQuiz) return const QuizAbsent();

    final record = _records[_keyOf(lesson)];
    if (record == null) return _progress.isFinished(lesson) ? const QuizReady() : const QuizLocked();
    if (record.score case final score?) return QuizDone(score);
    // Read last, so only a quiz still waiting has its reader rebuilt by the
    // minute.
    return _clock.now.isBefore(record.availableAt) ? QuizWaiting(record.availableAt) : const QuizReady();
  }

  /// Starts the wait for [lesson]'s quiz, the moment the lesson is first
  /// finished. A lesson finished again, after a restart, keeps the quiz it had.
  Future<void> noteLessonFinished(CourseLesson lesson) async {
    if (!lesson.translations.values.first.hasQuiz) return;
    final key = _keyOf(lesson);
    if (_records.containsKey(key)) return;

    await _write(key, _QuizRecord(availableAt: _clock.now.add(wait)));
  }

  /// Opens [lesson]'s quiz now, whether or not the lesson is finished. For the
  /// debug item on a catalog tile.
  Future<void> makeAvailable(CourseLesson lesson) async {
    if (!lesson.translations.values.first.hasQuiz) return;
    final key = _keyOf(lesson);

    await _write(key, _QuizRecord(availableAt: _clock.now, score: _records[key]?.score));
  }

  /// Keeps how the attempt just handed in went, in place of the last one.
  Future<void> recordScore(CourseLesson lesson, {required int correct, required int total}) async {
    final key = _keyOf(lesson);
    final now = _clock.now;

    await _write(
      key,
      _QuizRecord(
        availableAt: _records[key]?.availableAt ?? now,
        score: QuizScore(correct: correct, total: total, at: now),
      ),
    );
  }

  /// Whether anything at all has been recorded, which is what decides, with
  /// progress and drafts, if clearing can be offered. Counts what no lesson
  /// shows any more too.
  @computed
  bool get hasState => _hasUnlisted || _records.isNotEmpty;

  /// Forgets every quiz, in storage as well as in memory, including those of
  /// lessons the course no longer has.
  Future<void> clear() async {
    for (final key in {..._records.keys, ...await _storedKeys()}) {
      try {
        await _preferences.remove(key);
      } on Object {
        // Nothing to do about a storage that will not forget.
      }
    }
    _reset({}, hasUnlisted: false);
  }

  String _keyOf(CourseLesson lesson) => keyFor(lesson.entry.subject, lesson.translations.values.first.id);

  Future<void> _write(String key, _QuizRecord record) async {
    _replace({..._records, key: record});

    try {
      await _preferences.setString(key, record.encode());
    } on Object {
      // It stands for this session either way.
    }
  }

  /// Every quiz key in storage, read or not.
  Future<Set<String>> _storedKeys() async {
    try {
      return {...(await _preferences.getKeys()).where((key) => key.startsWith(_prefix))};
    } on Object {
      return const {};
    }
  }

  @action
  void _replace(Map<String, _QuizRecord> value) => _records = value;

  @action
  void _reset(Map<String, _QuizRecord> records, {required bool hasUnlisted}) {
    _records = records;
    _hasUnlisted = hasUnlisted;
  }

}

/// One lesson's quiz, as it is kept: when it opens, and the last score.
class _QuizRecord {

  final DateTime availableAt;
  final QuizScore? score;

  const _QuizRecord({required this.availableAt, this.score});

  /// Null for nothing stored, and for anything that is not what [encode]
  /// writes. A field it does not know is ignored.
  static _QuizRecord? decode(String? stored) {
    if (stored == null) return null;
    final json = jsonDecode(stored);
    if (json is! Map<String, Object?>) return null;
    final availableAt = DateTime.tryParse(json['availableAt'] as String? ?? '')?.toLocal();
    if (availableAt == null) return null;

    final score = json['score'];
    if (score is! Map<String, Object?>) return _QuizRecord(availableAt: availableAt);
    final (correct, total) = (score['correct'], score['total']);
    final at = DateTime.tryParse(score['at'] as String? ?? '')?.toLocal();
    if (correct is! int || total is! int || at == null || correct < 0 || correct > total) {
      return _QuizRecord(availableAt: availableAt);
    }

    return _QuizRecord(availableAt: availableAt, score: QuizScore(correct: correct, total: total, at: at));
  }

  /// In UTC, so a student who changes time zone keeps the same moment. [decode]
  /// hands it back in local time, which is what a screen shows.
  String encode() => jsonEncode({
    'availableAt': availableAt.toUtc().toIso8601String(),
    if (score case final score?)
      'score': {'correct': score.correct, 'total': score.total, 'at': score.at.toUtc().toIso8601String()},
  });

}
