import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/l10n/generated/app_localizations.dart';
import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/locale_controller.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:i_can_code/services/progress/code_draft_store.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:i_can_code/services/quiz/quiz_store.dart';
import 'package:i_can_code/services/theme_mode_controller.dart';
import 'package:i_can_code/theme/shape_metrics.dart';
import 'package:i_can_code/theme/theme.dart';
import 'package:i_can_code/views/components/app_header.dart';
import 'package:i_can_code/views/components/app_logo.dart';
import 'package:i_can_code/views/components/settings_menu.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The test surface's own width. A host sized wider is silently clipped, which
/// reads as a layout bug that is not there.
const double _width = 800;

Widget _host(Widget child, {double width = _width}) => FTheme(
  data: buildAppTheme(),
  child: Localizations(
    locale: const Locale('nl'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(size: Size(width, 800)),
        // A Navigator, not a bare Overlay: `showFDialog` looks one up, and the
        // Navigator brings the Overlay the popover menu needs.
        child: Navigator(
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) =>
                Align(alignment: Alignment.topCenter, child: SizedBox(width: width, child: child)),
          ),
        ),
      ),
    ),
  ),
);

/// Where a line of text actually sits: the top of its box plus the distance
/// down to the letters standing on the baseline.
double _baselineOf(WidgetTester tester, Finder finder) {
  final box = tester.renderObject<RenderBox>(finder);
  // The dry form: `getDistanceToBaseline` may only be asked by the parent that
  // is laying the box out, and asserts its way out of a test.
  return tester.getTopLeft(finder).dy + box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    GetIt.I
      ..registerSingleton<LocaleController>(LocaleController())
      // The cog's light/dark group reads it.
      ..registerSingleton<ThemeModeController>(ThemeModeController())
      // The cog reads it to decide whether to offer "reset progress".
      ..registerSingleton<ProgressStore>(ProgressStore())
      ..registerSingleton<CodeDraftStore>(CodeDraftStore())
      ..registerSingleton<NowClock>(NowClock())
      ..registerSingleton<QuizStore>(QuizStore(progress: GetIt.I<ProgressStore>(), clock: GetIt.I<NowClock>()));
  });

  tearDown(GetIt.I.reset);

  testWidgets('the cog sits against the right edge', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();

    // 32px of header padding and nothing else between it and the edge. A second
    // flexible child would share the free space and leave its unused half after
    // the cog.
    expect(tester.getBottomRight(find.byType(SettingsMenu)).dx, _width - 32);
  });

  testWidgets('trailing content sits immediately left of the cog', (tester) async {
    await tester.pumpWidget(
      _host(const AppHeader(trailing: SizedBox(width: 70, height: 28, key: ValueKey('bar')))),
    );
    await tester.pumpAndSettle();

    final trailingRight = tester.getBottomRight(find.byKey(const ValueKey('bar'))).dx;
    final cogLeft = tester.getTopLeft(find.byType(SettingsMenu)).dx;

    expect(cogLeft - trailingRight, 20, reason: 'the gap the header states, and nothing more');
  });

  testWidgets('the trail starts at the app and reads left to right', (tester) async {
    await tester.pumpWidget(
      _host(
        AppHeader(
          onTapHome: () {},
          crumbs: [const AppCrumb('Python'), AppCrumb('Invoer en uitvoer', onTap: () {})],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('I Can Code'), findsOneWidget);
    expect(find.text('Python'), findsOneWidget);
    expect(find.text('Invoer en uitvoer'), findsOneWidget);

    final x = [
      tester.getTopLeft(find.text('I Can Code')).dx,
      tester.getTopLeft(find.text('Python')).dx,
      tester.getTopLeft(find.text('Invoer en uitvoer')).dx,
    ];
    expect(x, orderedEquals([...x]..sort()), reason: 'app first, then subject, then lesson');
  });

  testWidgets('the trail sits against the logo, not out by the cog', (tester) async {
    await tester.pumpWidget(
      _host(AppHeader(onTapHome: () {}, crumbs: const [AppCrumb('Python')])),
    );
    await tester.pumpAndSettle();

    // Measured against the logo rather than against a number, because
    // FBreadcrumb adds a little padding of its own to the first crumb.
    final logoRight = tester.getBottomRight(find.byType(AppLogo)).dx;
    final trailLeft = tester.getTopLeft(find.text('I Can Code')).dx;

    expect(trailLeft - logoRight, lessThan(24), reason: 'the trail hugs the logo');
    expect(trailLeft, lessThan(_width / 2), reason: 'and is nowhere near the cog');
  });

  group('a trail too long for the bar', () {
    // A lesson's trail: the subject, the group the lesson is in, the lesson.
    Widget bar({required double width}) => _host(
      AppHeader(
        onTapHome: () {},
        crumbs: [
          AppCrumb('Python', onTap: () {}),
          const AppCrumb('Week 1 · De basis'),
          AppCrumb('Tellen vanaf nul', onTap: () {}),
        ],
      ),
      width: width,
    );

    double widthOf(WidgetTester tester, String label) => tester.getSize(find.text(label)).width;
    bool cut(WidgetTester tester, String label) =>
        tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines;

    testWidgets('is shortened from the front, and the lesson is left whole', (tester) async {
      const wide = 1800.0;
      await tester.binding.setSurfaceSize(const Size(wide, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(bar(width: wide));
      await tester.pumpAndSettle();

      expect(cut(tester, 'Week 1 · De basis'), isFalse, reason: 'nothing is cut while the trail fits');
      final lesson = widthOf(tester, 'Tellen vanaf nul');
      final group = widthOf(tester, 'Week 1 · De basis');

      await tester.binding.setSurfaceSize(null);
      await tester.pumpWidget(bar(width: _width));
      await tester.pumpAndSettle();

      expect(cut(tester, 'Week 1 · De basis'), isTrue);
      expect(widthOf(tester, 'Week 1 · De basis'), lessThan(group));
      // Where the reader is, so the last crumb to lose anything.
      expect(cut(tester, 'Tellen vanaf nul'), isFalse);
      expect(widthOf(tester, 'Tellen vanaf nul'), lesson);
    });

    testWidgets('stops short of the cog instead of running under it', (tester) async {
      await tester.pumpWidget(bar(width: _width));
      await tester.pumpAndSettle();

      expect(
        tester.getTopRight(find.text('Tellen vanaf nul')).dx,
        lessThan(tester.getTopLeft(find.byType(SettingsMenu)).dx),
      );
    });

    testWidgets('gives the lesson up too, once nothing else is left', (tester) async {
      await tester.pumpWidget(bar(width: 260));
      await tester.pumpAndSettle();

      expect(cut(tester, 'Tellen vanaf nul'), isTrue);
      expect(
        tester.getTopRight(find.text('Tellen vanaf nul')).dx,
        lessThan(tester.getTopLeft(find.byType(SettingsMenu)).dx),
      );
    });

    testWidgets('a crumb that was cut says its whole name on hover, and a whole one says nothing', (tester) async {
      await tester.pumpWidget(bar(width: _width));
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();

      await mouse.moveTo(tester.getCenter(find.text('Week 1 · De basis')));
      // forui waits out its dwell time with a `Future.delayed`, even one of
      // zero, which schedules no frame for pumpAndSettle to find.
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('Week 1 · De basis'), findsNWidgets(2), reason: 'the crumb and its tip');

      await mouse.moveTo(tester.getCenter(find.text('Tellen vanaf nul')));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('Week 1 · De basis'), findsOneWidget, reason: 'its tip went with the pointer');
      expect(find.text('Tellen vanaf nul'), findsOneWidget, reason: 'all of it is on the bar already');
    });
  });

  testWidgets('the app crumb goes home', (tester) async {
    var home = 0;
    await tester.pumpWidget(_host(AppHeader(onTapHome: () => home++, crumbs: const [AppCrumb('Python')])));
    await tester.pumpAndSettle();

    await tester.tap(find.text('I Can Code'));
    await tester.pumpAndSettle();

    expect(home, 1);
  });

  testWidgets('the bar stops at the widest page rather than at the window', (tester) async {
    // Wider than forui's `xl`, which is where the contents are capped.
    const wide = 1800.0;
    await tester.binding.setSurfaceSize(const Size(wide, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_host(AppHeader(onTapHome: () {}, crumbs: const [AppCrumb('Python')]), width: wide));
    await tester.pumpAndSettle();

    final left = tester.getTopLeft(find.byType(AppLogo)).dx;
    final right = tester.getBottomRight(find.byType(SettingsMenu)).dx;

    expect(right - left, closeTo(1280, 0.5), reason: 'capped at xl, padding included');
    expect(left, closeTo(wide - right, 0.5), reason: 'and centred, so both edges give up the same');
    // The surface underneath is the top of the window, not a card in it: only
    // what is *in* the bar is capped.
    expect(tester.getSize(find.byType(AppHeader)).width, wide);
  });

  testWidgets('the version stands beside the mark', (tester) async {
    await tester.pumpWidget(_host(const AppHeader(version: '1.2.3')));
    await tester.pumpAndSettle();

    expect(find.text('v1.2.3'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('v1.2.3')).dx,
      greaterThan(tester.getTopLeft(find.text('I Can Code')).dx),
      reason: 'after the app name, not before it',
    );
    // On the name's own baseline. The two are set at different sizes, so
    // centring their boxes would leave the smaller one sitting low.
    expect(_baselineOf(tester, find.text('v1.2.3')), closeTo(_baselineOf(tester, find.text('I Can Code')), 0.5));
  });

  testWidgets('and nowhere else: a screen that names no version shows none', (tester) async {
    await tester.pumpWidget(_host(AppHeader(onTapHome: () {}, crumbs: const [AppCrumb('Python')])));
    await tester.pumpAndSettle();

    expect(find.textContaining(RegExp(r'^v\d')), findsNothing);
  });

  testWidgets('the cog opens the settings menu', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();

    expect(find.text('Nederlands'), findsNothing);

    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();

    // FPopover.defaultBuilder returns the child untouched, so the popover adds
    // no gesture of its own and something must call the controller.
    expect(find.text('Nederlands'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    // Offered before there is anything to clear, so it can be found.
    expect(find.text('Voortgang wissen'), findsOneWidget);
  });

  testWidgets('every corner of the menu is the app\'s squircle, a hovered item\'s included', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('English')));
    await tester.pumpAndSettle();

    // forui draws its own superellipse, which is a different curve.
    Iterable<ShapeBorder> shapes() => tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((box) => box.decoration)
        .whereType<ShapeDecoration>()
        .map((decoration) => decoration.shape);
    expect(shapes().whereType<RoundedSuperellipseBorder>(), isEmpty);
    expect(shapes().whereType<ContinuousRectangleBorder>(), isNotEmpty);
  });

  testWidgets('an item\'s corner runs parallel to the menu\'s', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();

    /// The nearest box around [of] drawn as a squircle of [radius].
    Rect boxOf(Finder of, double radius) => tester.getRect(
      find
          .ancestor(
            of: of,
            matching: find.byWidgetPredicate(
              (widget) => switch (widget) {
                DecoratedBox(decoration: ShapeDecoration(shape: final ContinuousRectangleBorder shape)) =>
                  shape.borderRadius == BorderRadius.circular(radius * kSquircleScale),
                _ => false,
              },
            ),
          )
          .first,
    );

    // The last item sits in the panel's bottom corners, which is where a
    // mismatch shows.
    final item = find.text('Over deze app');
    const inset = 4.0;
    final panel = boxOf(item, kControlCornerRadius);
    final fill = boxOf(item, concentricRadius(kControlCornerRadius, inset: inset));

    expect(fill.left - panel.left, closeTo(inset, 0.01), reason: 'the radius assumes forui\'s inset');
    expect(panel.right - fill.right, closeTo(inset, 0.01));
    expect(panel.bottom - fill.bottom, closeTo(inset, 0.01));
  });

  testWidgets('reset with nothing to clear says why, instead of asking', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Voortgang wissen'));
    await tester.pumpAndSettle();

    expect(find.text('Er zijn nog geen vinkjes, code of quizscores om te wissen.'), findsOneWidget);
    expect(find.text('Voortgang wissen?'), findsNothing);
  });

  group('the reason a greyed-out item gives', () {
    const reason = 'Er zijn nog geen vinkjes, code of quizscores om te wissen.';

    /// Opens the menu in a window [width] wide and presses the greyed-out reset.
    Future<void> explain(WidgetTester tester, {required double width}) async {
      tester.view
        ..physicalSize = Size(width, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // `WidgetsApp` puts one above the app. Without it no press is ever
      // outside a popover, and nothing here would close on one.
      await tester.pumpWidget(TapRegionSurface(child: _host(const AppHeader(), width: width)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SettingsMenu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voortgang wissen'));
      await tester.pumpAndSettle();
    }

    Rect itemOf(WidgetTester tester) =>
        tester.getRect(find.ancestor(of: find.text('Voortgang wissen'), matching: find.byType(FItem)).first);

    testWidgets('stands left of the menu where there is room, so it covers no item', (tester) async {
      await explain(tester, width: 800);

      final item = itemOf(tester);
      final text = tester.getRect(find.text(reason));
      expect(text.right, lessThan(item.left));
      expect(text.top, greaterThanOrEqualTo(item.top));
      expect(text.left, greaterThanOrEqualTo(0));
    });

    testWidgets('opens under the item in a window too narrow for that', (tester) async {
      await explain(tester, width: 400);

      final item = itemOf(tester);
      final text = tester.getRect(find.text(reason));
      expect(text.top, greaterThan(item.bottom));
      expect(text.left, greaterThanOrEqualTo(0));
      expect(text.right, lessThanOrEqualTo(400));
    });

    for (final width in [800.0, 400.0]) {
      testWidgets('closes when pressed and leaves the menu open, $width wide', (tester) async {
        await explain(tester, width: width);

        await tester.tap(find.text(reason));
        await tester.pumpAndSettle();

        expect(find.text(reason), findsNothing);
        expect(find.text('Voortgang wissen'), findsOneWidget);
      });
    }
  });

  testWidgets('reset is offered once there is progress, and asks first', (tester) async {
    final lesson = CourseLesson(
      entry: const LessonEntry(subject: 'python', order: 1, paths: {'nl': 'x'}),
      translations: {
        'nl': const Lesson(
          id: 'intro',
          title: 'T',
          sections: [LessonSection(id: 'a', title: 'A', kind: SectionKind.info, prose: '')],
        ),
      },
    );
    await GetIt.I<ProgressStore>().markFinished(lesson, 'a');

    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();

    expect(find.text('Voortgang wissen'), findsOneWidget);

    await tester.tap(find.text('Voortgang wissen'));
    await tester.pumpAndSettle();

    // Irreversible, so it asks, and backing out leaves the ticks alone.
    expect(find.text('Voortgang wissen?'), findsOneWidget);
    await tester.tap(find.text('Annuleren'));
    await tester.pumpAndSettle();
    expect(GetIt.I<ProgressStore>().hasProgress, isTrue);

    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voortgang wissen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wissen'));
    await tester.pumpAndSettle();

    expect(GetIt.I<ProgressStore>().hasProgress, isFalse);
  });

  testWidgets('a quiz score alone is something to reset, and the reset clears it', (tester) async {
    // Restarting one lesson leaves its quiz alone, so a score can outlive
    // every tick.
    final lesson = CourseLesson(
      entry: const LessonEntry(subject: 'python', order: 1, paths: {'nl': 'x'}),
      translations: {
        'nl': const Lesson(
          id: 'intro',
          title: 'T',
          sections: [LessonSection(id: 'a', title: 'A', kind: SectionKind.info, prose: '')],
          quiz: [QuizQuestion(id: 'q', title: 'Q', kind: QuizKind.answer, prose: '', accepted: ['42'])],
        ),
      },
    );
    await GetIt.I<QuizStore>().recordScore(lesson, correct: 1, total: 1);

    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voortgang wissen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wissen'));
    await tester.pumpAndSettle();

    expect(GetIt.I<QuizStore>().hasState, isFalse);
  });

  testWidgets('choosing a language switches it and closes the menu', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(GetIt.I<LocaleController>().locale, const Locale('en'));
    expect(find.text('Nederlands'), findsNothing);
  });

  testWidgets('following the device is offered alongside the languages', (tester) async {
    await tester.pumpWidget(_host(const AppHeader()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();

    expect(find.text('Apparaattaal'), findsOneWidget);

    // Off the device first, or the tap below would be a no-op — following the
    // device is where the app already starts.
    await tester.tap(find.text('Nederlands'));
    await tester.pumpAndSettle();
    expect(GetIt.I<LocaleController>().followsDevice, isFalse);

    await tester.tap(find.byType(SettingsMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apparaattaal'));
    await tester.pumpAndSettle();

    // Null, not a locale: `WidgetsApp` is what resolves the device's languages
    // against the supported ones.
    expect(GetIt.I<LocaleController>().locale, isNull);
    expect(GetIt.I<LocaleController>().followsDevice, isTrue);
  });
}
