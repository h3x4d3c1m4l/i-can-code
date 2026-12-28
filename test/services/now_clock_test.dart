import 'package:flutter_test/flutter_test.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:mobx/mobx.dart';

void main() {
  test('reads the time from its source', () {
    final clock = NowClock(source: () => DateTime(2026, 12, 7, 14, 32));

    expect(clock.now, DateTime(2026, 12, 7, 14, 32));
  });

  // A testWidgets test fails on a timer still pending at its end, so each of
  // these also holds that the clock leaves none behind.
  testWidgets('read outside a reaction, it starts no timer', (tester) async {
    NowClock().now;
  });

  testWidgets('a reaction that reads it runs again at each whole minute, and stops with it', (tester) async {
    var time = DateTime(2026, 12, 7, 14, 32, 40);
    final clock = NowClock(source: () => time);
    final seen = <DateTime>[];

    Future<void> elapse(Duration duration) async {
      time = time.add(duration);
      await tester.pump(duration);
    }

    final dispose = autorun((_) => seen.add(clock.now));
    expect(seen, [DateTime(2026, 12, 7, 14, 32, 40)]);

    await elapse(const Duration(seconds: 19));
    expect(seen, hasLength(1), reason: 'the minute has not turned yet');

    await elapse(const Duration(seconds: 1));
    expect(seen.last, DateTime(2026, 12, 7, 14, 33));

    await elapse(const Duration(minutes: 1));
    expect(seen.last, DateTime(2026, 12, 7, 14, 34));

    dispose();
  });
}
