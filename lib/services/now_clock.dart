import 'dart:async';

import 'package:mobx/mobx.dart';

/// The time, as an observable that moves on at every whole minute.
///
/// An `Observer` that reads [now] builds again at the turn of each minute for as
/// long as it is mounted. The clock runs a timer only while something observes
/// it, so a screen that reads no time costs nothing, and a widget test leaves no
/// timer behind once its tree is gone.
class NowClock {

  final DateTime Function() _source;

  late final Atom _atom = Atom(name: 'NowClock.now', onObserved: _schedule, onUnobserved: _stop);

  Timer? _timer;

  /// [source] fixes the time for a test. Left out, it is [DateTime.now].
  NowClock({DateTime Function()? source}) : _source = source ?? DateTime.now;

  /// The current time. Read outside a reaction it is simply the time; read
  /// inside one, the reaction runs again when the minute turns.
  DateTime get now {
    _atom.reportObserved();
    return _source();
  }

  void _schedule() {
    final now = _source();
    final next = DateTime(now.year, now.month, now.day, now.hour, now.minute + 1);
    _timer = Timer(next.difference(now), () {
      // Before reporting, so an observer that leaves during the report cancels
      // this timer rather than the one that already fired.
      _schedule();
      _atom.reportChanged();
    });
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

}
