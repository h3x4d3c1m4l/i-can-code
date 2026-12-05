import 'package:flutter_test/flutter_test.dart';
import 'package:i_can_code/services/changelog/update_notice.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  test('a first visit is not an update', () async {
    final notice = UpdateNotice();
    await notice.load('1.0.0');

    expect(notice.due, isFalse);
  });

  test('a start on another version is an update, once', () async {
    await UpdateNotice().load('1.0.0');

    final updated = UpdateNotice();
    await updated.load('1.1.0');
    expect(updated.due, isTrue);
    expect(updated.previousVersion, '1.0.0', reason: 'the changelog shows what came after it');

    final again = UpdateNotice();
    await again.load('1.1.0');
    expect(again.due, isFalse, reason: 'the new version was stored by the start before');
  });

  test('opening the changelog takes the mark away', () async {
    await UpdateNotice().load('1.0.0');
    final notice = UpdateNotice();
    await notice.load('1.1.0');

    notice.dismiss();

    expect(notice.due, isFalse);
  });

  test('a build that cannot name itself stores nothing', () async {
    await UpdateNotice().load(null);

    final notice = UpdateNotice();
    await notice.load('1.0.0');
    expect(notice.due, isFalse, reason: 'still a first visit');
  });

  test('a simulated update shows without storing anything', () async {
    await UpdateNotice().load('1.0.0');

    UpdateNotice().simulateUpdate(from: '0.9.0');

    final notice = UpdateNotice();
    await notice.load('1.0.0');
    expect(notice.due, isFalse);
  });
}
