import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/l10n/generated/app_localizations.dart';
import 'package:i_can_code/services/changelog/changelog.dart';
import 'package:i_can_code/services/changelog/update_notice.dart';
import 'package:i_can_code/theme/theme.dart';
import 'package:i_can_code/views/components/changelog_dialog.dart';
import 'package:i_can_code/views/components/update_mark.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Widget _host(Widget child) => FTheme(
  data: buildAppTheme(),
  child: Localizations(
    locale: const Locale('nl'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(800, 800)),
        // `showFDialog` looks up a Navigator.
        child: Navigator(
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => Align(alignment: Alignment.topRight, child: child),
          ),
        ),
      ),
    ),
  ),
);

final Finder _mark = find.byIcon(FLucideIcons.sparkles);

void main() {
  late UpdateNotice notice;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    notice = UpdateNotice();
    GetIt.I.registerSingleton<UpdateNotice>(notice);
  });

  tearDown(() async {
    // rootBundle caches the load as a future of the test that made it, and a
    // later test awaiting it would wait on a fake clock that no longer runs.
    rootBundle.evict(kChangelogAsset);
    await GetIt.I.reset();
  });

  testWidgets('shows only while an update is due', (tester) async {
    await tester.pumpWidget(_host(const UpdateMark(spacing: 20)));
    expect(_mark, findsNothing);

    notice.simulateUpdate(from: '0.1.0');
    await tester.pumpAndSettle();
    expect(_mark, findsOneWidget);
  });

  testWidgets('the mark carries a dot, and a press on the dot opens the changelog', (tester) async {
    notice.simulateUpdate(from: '0.1.0');
    await tester.pumpWidget(_host(const UpdateMark(spacing: 20)));
    await tester.pumpAndSettle();

    final dot = find.byWidgetPredicate(
      (widget) => widget is DecoratedBox && widget.decoration is ShapeDecoration &&
          (widget.decoration as ShapeDecoration).shape is CircleBorder,
    );
    expect(dot, findsOneWidget);

    await tester.tapAt(tester.getCenter(dot));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.byType(ChangelogDialog), findsOneWidget);
  });

  testWidgets('a screen that does not announce updates shows no mark', (tester) async {
    notice.simulateUpdate(from: '0.1.0');
    await tester.pumpWidget(_host(const UpdateMark(spacing: 20, enabled: false)));
    await tester.pumpAndSettle();

    expect(_mark, findsNothing);
    expect(notice.due, isTrue, reason: 'left for the next screen');
  });

  testWidgets('pressing it opens the changelog and takes the mark away', (tester) async {
    notice.simulateUpdate(from: '0.1.0');
    await tester.pumpWidget(_host(const UpdateMark(spacing: 20)));
    await tester.pumpAndSettle();

    await tester.tap(_mark);
    // The asset loads outside the fake clock.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.byType(ChangelogDialog), findsOneWidget);
    expect(find.text('Wat is er nieuw'), findsOneWidget);
    expect(tester.widget<ChangelogDialog>(find.byType(ChangelogDialog)).releases, isNotEmpty);
    expect(notice.due, isFalse);
    expect(_mark, findsNothing);
  });

  testWidgets('after an update it shows what came since, and everything on request', (tester) async {
    const releases = [
      ChangelogRelease(version: '0.3.0', date: null, groups: []),
      ChangelogRelease(version: '0.2.0', date: null, groups: []),
      ChangelogRelease(version: '0.1.0', date: null, groups: []),
    ];
    await tester.pumpWidget(_host(const ChangelogDialog(releases: releases, since: '0.2.0')));

    expect(find.text('Versie 0.3.0'), findsOneWidget);
    expect(find.text('Versie 0.2.0'), findsNothing);

    await tester.tap(find.text('Alle versies'));
    await tester.pumpAndSettle();

    expect(find.text('Versie 0.2.0'), findsOneWidget);
    expect(find.text('Versie 0.1.0'), findsOneWidget);
    expect(find.text('Alle versies'), findsNothing);
  });

  testWidgets('opened without an update, it shows every version', (tester) async {
    const releases = [
      ChangelogRelease(version: '0.2.0', date: null, groups: []),
      ChangelogRelease(version: '0.1.0', date: null, groups: []),
    ];
    await tester.pumpWidget(_host(const ChangelogDialog(releases: releases)));

    expect(find.text('Versie 0.1.0'), findsOneWidget);
    expect(find.text('Alle versies'), findsNothing);
  });
}
