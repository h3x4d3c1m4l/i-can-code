import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/l10n/generated/app_localizations.dart';
import 'package:i_can_code/services/color_vision_controller.dart';
import 'package:i_can_code/services/feature_toggles.dart';
import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/locale_controller.dart';
import 'package:i_can_code/services/now_clock.dart';
import 'package:i_can_code/services/progress/code_draft_store.dart';
import 'package:i_can_code/services/progress/progress_store.dart';
import 'package:i_can_code/services/quiz/quiz_store.dart';
import 'package:i_can_code/services/theme_mode_controller.dart';
import 'package:i_can_code/services/tour_store.dart';
import 'package:i_can_code/theme/theme.dart';
import 'package:i_can_code/views/components/app_header.dart';
import 'package:i_can_code/views/components/app_header_host.dart';
import 'package:i_can_code/views/components/app_header_publisher.dart';
import 'package:i_can_code/views/components/app_scrollbar.dart';
import 'package:i_can_code/views/components/settings_menu.dart';
import 'package:i_can_code/views/components/spotlight_scrim.dart';
import 'package:i_can_code/views/components/tour_target.dart';
import 'package:i_can_code/views/components/tour_tip.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Marks the screen under the bar, so its top edge can be measured.
const Key _screenKey = ValueKey('screen');

/// Nothing above the host, the way the app shell has nothing above it: the
/// Overlay and Navigator the bar's own cog needs are the host's to bring.
Widget _host(ValueListenable<Widget> screen, {bool disableAnimations = false}) => FTheme(
  data: buildAppTheme(),
  child: Localizations(
    locale: const Locale('nl'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(size: const Size(800, 600), disableAnimations: disableAnimations),
        child: AppHeaderHost(
          child: ValueListenableBuilder<Widget>(
            valueListenable: screen,
            builder: (_, child, _) => child,
          ),
        ),
      ),
    ),
  ),
);

/// The bar with a real page stack under it: one screen pushed over another, the
/// way the catalog goes over the subject picker.
Widget _stackedHost(GlobalKey<NavigatorState> pages, {Widget page = const SizedBox.expand(key: _screenKey)}) => FTheme(
  data: buildAppTheme(),
  child: Localizations(
    locale: const Locale('nl'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(800, 600)),
        child: AppHeaderHost(
          child: Navigator(
            key: pages,
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => _screen(crumbs: const [AppCrumb('Python')], child: page),
            ),
          ),
        ),
      ),
    ),
  ),
);

/// A screen that publishes a header and fills whatever it is given.
Widget _screen({
  List<AppCrumb> crumbs = const [],
  bool zen = false,
  Key? key,
  String? zenLabel,
  String? zenSemanticsLabel,
  String? tourId,
  List<AppTour> tours = const [],
  Widget? trailing,
  String? trailingTip,
  Widget child = const SizedBox.expand(key: _screenKey),
}) => AppHeaderPublisher(
  key: key,
  builder: (context) => AppHeaderConfig(
    crumbs: crumbs,
    onTapHome: () {},
    offersZen: zen,
    zenLabel: zenLabel,
    zenSemanticsLabel: zenSemanticsLabel,
    barTourId: tourId,
    tours: tours,
    trailing: trailing,
    trailingTip: trailingTip,
  ),
  child: child,
);

double _topOf(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

/// A page that scrolls from [top] down, which for every real screen is the top
/// of the window.
Widget _scrollingPage({Key? key, double top = 0}) => Padding(
  padding: EdgeInsets.only(top: top),
  child: ListView(key: key, children: [for (var row = 0; row < 40; row++) const SizedBox(height: 100)]),
);

/// Whether the bar is drawing its edge, once its fade has settled.
bool _hasEdge(WidgetTester tester) {
  final surface = tester.widget<DecoratedBox>(
    find.ancestor(of: find.byType(AppHeader), matching: find.byType(DecoratedBox)).first,
  );
  return (surface.decoration as BoxDecoration).boxShadow!.single.color.a > 0;
}

/// Every label in the live semantics tree.
///
/// Not `find.bySemanticsLabel`, which reads a render object's own annotation
/// and so still finds a widget an [ExcludeSemantics] above it has dropped.
Set<String> _semanticLabels(WidgetTester tester) {
  final labels = <String>{};

  void walk(SemanticsNode node) {
    if (node.label.isNotEmpty) labels.add(node.label);
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  // The host carries no semantics of its own, so this resolves to the node
  // above it — the root of the tree the app renders into.
  walk(tester.getSemantics(find.byType(AppHeaderHost)));
  return labels;
}

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    GetIt.I
      ..registerSingleton<LocaleController>(LocaleController())
      ..registerSingleton<ThemeModeController>(ThemeModeController())
      ..registerSingleton<ProgressStore>(ProgressStore())
      ..registerSingleton<CodeDraftStore>(CodeDraftStore())
      ..registerSingleton<NowClock>(NowClock())
      ..registerSingleton<QuizStore>(QuizStore(progress: GetIt.I<ProgressStore>(), clock: GetIt.I<NowClock>()))
      ..registerSingleton<TourStore>(TourStore())
      ..registerSingleton<ColorVisionController>(ColorVisionController());
  });

  tearDown(GetIt.I.reset);

  testWidgets('a screen fills the bar, and lies under it', (tester) async {
    final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')]));
    addTearDown(screen.dispose);

    await tester.pumpWidget(_host(screen));
    await tester.pumpAndSettle();

    expect(find.text('Python'), findsOneWidget);
    expect(_topOf(tester, find.byType(AppHeader)), 0);
    // The whole window, with the bar drawn over the top of it: what keeps a
    // screen's first screenful clear of the bar is its own top padding.
    expect(tester.getRect(find.byKey(_screenKey)), tester.getRect(find.byType(AppHeaderHost)));
  });

  testWidgets('navigating swaps the trail without replacing the bar', (tester) async {
    final screen = ValueNotifier<Widget>(
      _screen(crumbs: const [AppCrumb('Python')], key: const ValueKey('a')),
    );
    addTearDown(screen.dispose);

    await tester.pumpWidget(_host(screen));
    await tester.pumpAndSettle();

    // The bar is one widget for the life of the app, so everything it holds —
    // the popover the cog owns included — survives a screen it outlives.
    final cog = tester.state(find.byType(SettingsMenu));

    screen.value = _screen(
      crumbs: const [AppCrumb('Python'), AppCrumb('Invoer en uitvoer')],
      key: const ValueKey('b'),
    );
    await tester.pumpAndSettle();

    expect(tester.state(find.byType(SettingsMenu)), same(cog));
    // The screen arriving publishes before the one leaving releases, and a
    // release by an owner that no longer fills the bar is ignored — otherwise
    // this trail would be empty.
    expect(find.text('Invoer en uitvoer'), findsOneWidget);
  });

  testWidgets('the trail fades out before the new one fades in', (tester) async {
    final screen = ValueNotifier<Widget>(
      _screen(crumbs: const [AppCrumb('Python')], key: const ValueKey('a')),
    );
    addTearDown(screen.dispose);

    await tester.pumpWidget(_host(screen));
    await tester.pumpAndSettle();

    screen.value = _screen(crumbs: const [AppCrumb('Ruby')], key: const ValueKey('b'));
    // Twice: the first frame is where the screen publishes, the second is where
    // the bar rebuilds and the swap starts.
    await tester.pump();
    await tester.pump();
    // Just short of the changeover, where the old one has faded out and the new
    // one has not started. A crossfade would have both half showing here.
    await tester.pump(const Duration(milliseconds: 120));

    final fades = tester.widgetList<FadeTransition>(
      find.descendant(of: find.byType(AppHeader), matching: find.byType(FadeTransition)),
    );
    expect(fades.length, 2, reason: 'the trail leaving and the trail arriving');
    expect(fades.every((fade) => fade.opacity.value < 0.05), isTrue);

    await tester.pumpAndSettle();
    expect(find.text('Python'), findsNothing);
    expect(find.text('Ruby'), findsOneWidget);
  });

  testWidgets('leaving a screen hands the bar back to the one underneath', (tester) async {
    final pages = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_stackedHost(pages));
    await tester.pumpAndSettle();

    unawaited(pages.currentState!.push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => _screen(crumbs: const [AppCrumb('Python'), AppCrumb('Invoer')]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Invoer'), findsOneWidget);

    pages.currentState!.pop();
    await tester.pumpAndSettle();

    // The screen underneath never left, so nothing publishes on the way back:
    // the bar has to fall back to it on its own.
    expect(find.text('Invoer'), findsNothing);
    expect(find.text('Python'), findsOneWidget);
  });


  group('the edge under the bar', () {
    testWidgets('comes with content scrolled under the bar, and goes at the top', (tester) async {
      await tester.pumpWidget(_host(ValueNotifier(_screen(child: _scrollingPage()))));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isFalse, reason: 'at the top the bar and the page are one surface');

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isTrue);

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isFalse);
    });

    testWidgets('waits for a hidden bar to come back', (tester) async {
      await tester.pumpWidget(_host(ValueNotifier(_screen(zen: true, child: _scrollingPage()))));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isFalse, reason: 'its shadow would hang into the window it has left');

      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isTrue);
    });

    testWidgets('a scroll view further down the page does not count', (tester) async {
      // An editor or a terminal: it scrolls inside itself, under nothing.
      await tester.pumpWidget(_host(ValueNotifier(_screen(child: _scrollingPage(top: 200)))));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(_hasEdge(tester), isFalse);
    });

    testWidgets('a scroll view that goes takes its edge with it', (tester) async {
      // The publisher stays and only its page changes, the way a lesson swaps
      // one step for the next.
      final screen = ValueNotifier(_screen(key: const ValueKey('lesson'), child: _scrollingPage(key: const ValueKey(1))));
      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isTrue);

      screen.value = _screen(key: const ValueKey('lesson'), child: _scrollingPage(key: const ValueKey(2)));
      await tester.pumpAndSettle();

      expect(_hasEdge(tester), isFalse);
    });

    testWidgets('the screen underneath brings its own back', (tester) async {
      final pages = GlobalKey<NavigatorState>();
      await tester.pumpWidget(_stackedHost(pages, page: _scrollingPage()));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isTrue);

      unawaited(pages.currentState!.push<void>(
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => _screen(crumbs: const [AppCrumb('Invoer')])),
      ));
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isFalse, reason: 'the screen on top has scrolled nothing under the bar');

      // Nothing scrolls on the way back down, so nothing would say so again.
      pages.currentState!.pop();
      await tester.pumpAndSettle();
      expect(_hasEdge(tester), isTrue);
    });
  });

  group('a scrollbar on the page', () {
    /// Where the scrollbar's track starts, below the top of its scroll view.
    double trackTop(WidgetTester tester) {
      final paint = tester.widget<CustomPaint>(
        find.descendant(of: find.byType(AppScrollbar), matching: find.byType(CustomPaint)).first,
      );
      return (paint.foregroundPainter! as ScrollbarPainter).padding.resolve(TextDirection.ltr).top;
    }

    Widget page({double top = 0}) =>
        ScrollConfiguration(behavior: const AppScrollBehavior(), child: _scrollingPage(top: top));

    testWidgets('starts its track under the bar', (tester) async {
      await tester.pumpWidget(_host(ValueNotifier(_screen(child: page()))));
      await tester.pumpAndSettle();

      expect(trackTop(tester), AppHeader.height);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('further down the page, starts at its own top', (tester) async {
      await tester.pumpWidget(_host(ValueNotifier(_screen(child: page(top: 200)))));
      await tester.pumpAndSettle();

      expect(trackTop(tester), 0);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  group('the cog, with nothing above the bar to hang off', () {
    testWidgets('opens its menu, and past the bar it stands in', (tester) async {
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')]));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(SettingsMenu));
      await tester.pumpAndSettle();

      // An OverlayPortal with no Overlay above it throws, and the error widget
      // that replaces the cog is wide enough to squeeze the trail out of the row.
      expect(tester.takeException(), isNull);
      expect(find.text('Nederlands'), findsOneWidget);
      // The overlay it found is the window's, not the bar's: a menu clipped to
      // 76px would end inside the bar.
      expect(tester.getBottomLeft(find.text('Nederlands')).dy, greaterThan(AppHeader.height));
    });

    testWidgets('and opens the dialog that asks before wiping progress', (tester) async {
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

      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')]));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SettingsMenu));
      await tester.pumpAndSettle();

      // showFDialog looks up a Navigator, which is the other half of what the
      // bar lost by moving above the router.
      await tester.tap(find.text('Voortgang wissen'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Voortgang wissen?'), findsOneWidget);
    });
  });

  group('zen mode', () {
    testWidgets('a lesson opens with the bar away, and the page has the window', (tester) async {
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')], zen: true));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      expect(_topOf(tester, find.byType(AppHeader)), -AppHeader.height);
      // The page is never inset for the bar. It keeps the same box whichever
      // way the bar is going, and its content passes under it.
      expect(_topOf(tester, find.byKey(_screenKey)), 0);
    });

    testWidgets('the button brings the bar back without moving the page', (tester) async {
      final semantics = tester.ensureSemantics();
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')], zen: true));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      // Without it the bar is not out of the way, it is lost.
      expect(_semanticLabels(tester), contains('Balk tonen'));

      // It waits exactly where the cog will be, so pressing it puts the cog
      // under the pointer.
      final button = tester.getRect(find.bySemanticsLabel('Balk tonen'));
      final page = tester.getRect(find.byKey(_screenKey));

      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      expect(_topOf(tester, find.byType(AppHeader)), 0);
      expect(tester.getRect(find.byKey(_screenKey)), page, reason: 'the page did not move or resize');
      expect(tester.getRect(find.byType(SettingsMenu)), button);
      // Faded out is not gone: it would otherwise still be read out, and still
      // take the click meant for the bar it stood in for.
      expect(_semanticLabels(tester), isNot(contains('Balk tonen')));
      expect(_semanticLabels(tester), contains('Balk verbergen'));
      semantics.dispose();
    });

    testWidgets('the button in the bar puts it away again', (tester) async {
      final semantics = tester.ensureSemantics();
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')], zen: true));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Balk verbergen'));
      await tester.pumpAndSettle();

      expect(_topOf(tester, find.byType(AppHeader)), -AppHeader.height);
      expect(_topOf(tester, find.byKey(_screenKey)), 0, reason: 'still not moving');
      // Nothing left of the bar to reach with a tab, either.
      expect(_semanticLabels(tester), isNot(contains('Instellingen')));
      semantics.dispose();
    });

    testWidgets('the next lesson opens without the bar all the same', (tester) async {
      final screen = ValueNotifier<Widget>(
        _screen(crumbs: const [AppCrumb('Python')], zen: true, key: const ValueKey('a')),
      );
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      screen.value = _screen(crumbs: const [AppCrumb('Ruby')], zen: true, key: const ValueKey('b'));
      await tester.pumpAndSettle();

      // Asking for the bar was about the lesson being read, not about every
      // lesson after it.
      expect(_topOf(tester, find.byType(AppHeader)), -AppHeader.height);
    });

    testWidgets('the step a reader is on survives the bar going away', (tester) async {
      // The progress bar is the one thing in the header a reader mid-lesson
      // actually needs, and a step number is the least of it that still says
      // where they are.
      final semantics = tester.ensureSemantics();
      final screen = ValueNotifier<Widget>(
        _screen(
          crumbs: const [AppCrumb('Python')],
          zen: true,
          zenLabel: '2 / 17',
          zenSemanticsLabel: 'Stap 2 van 17',
        ),
      );
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      expect(find.text('2 / 17'), findsOneWidget);
      // Digits are a shorthand for the sentence, so only one of the two is read.
      expect(_semanticLabels(tester), contains('Stap 2 van 17'));
      expect(_semanticLabels(tester), isNot(contains('2 / 17')));

      // It stands beside the way back rather than anywhere else, so the two
      // fade together and neither is left on a bar that has come back.
      final counter = tester.getRect(find.text('2 / 17'));
      final button = tester.getRect(find.bySemanticsLabel('Balk tonen'));
      expect(counter.right, lessThan(button.left));
      expect(counter.center.dy, closeTo(button.center.dy, 1));

      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      expect(
        _semanticLabels(tester),
        isNot(contains('Stap 2 van 17')),
        reason: 'the bar is back and carries the progress bar itself',
      );
      semantics.dispose();
    });

    testWidgets('a screen with no step to report shows only the way back', (tester) async {
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')], zen: true));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (widget) => widget is Text && RegExp(r'^\d+ / \d+$').hasMatch(widget.data ?? ''),
        ),
        findsNothing,
      );
    });

    testWidgets('a screen that does not offer zen carries neither button', (tester) async {
      final semantics = tester.ensureSemantics();
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')]));
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      expect(_semanticLabels(tester), isNot(contains('Balk verbergen')));
      expect(_semanticLabels(tester), isNot(contains('Balk tonen')));
      expect(_topOf(tester, find.byType(AppHeader)), 0);
      semantics.dispose();
    });
  });

  group('the introduction', () {
    const trailingKey = ValueKey('trailing');
    const showBarTip = 'De balk bovenin is weggezet, zodat je rustig kunt lezen. '
        'Druk op deze knop om hem terug te halen.';
    const settingsTip = 'Hier kies je de taal en of de app licht of donker is. Je kunt hier ook je voortgang wissen.';
    const hideBarTip = 'Met deze knop zet je de balk weer weg.';

    /// A lesson's header: a crumb back to the catalog, a progress bar, zen.
    Widget lesson({VoidCallback? onLeave, Key? key}) => _screen(
      key: key,
      // Not the last crumb, which is the current page and takes no press.
      crumbs: [AppCrumb('Python', onTap: onLeave ?? () {}, tip: 'Terug naar de lijst.'), const AppCrumb('Les 1')],
      zen: true,
      tourId: 'lesson',
      trailing: const SizedBox(key: trailingKey, width: 60, height: 8),
      trailingTip: 'Elk streepje is een stap.',
    );

    bool seen() => GetIt.I<TourStore>().hasSeen('lesson');

    testWidgets('lights the bar one part at a time, and the first one is pressed', (tester) async {
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      expect(find.text(showBarTip), findsOneWidget);
      expect(find.text('1 van 5'), findsOneWidget);
      // The stop asks for the press itself, so it offers no way round it.
      expect(find.text('Volgende'), findsNothing);

      // Through the lit hole, onto the real button.
      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      expect(_topOf(tester, find.byType(AppHeader)), 0);
      expect(find.text('Terug naar de lijst.'), findsOneWidget);
      expect(
        _topOf(tester, find.byType(TourTip)),
        greaterThan(tester.getRect(find.text('Python')).bottom),
        reason: 'the tip hangs under what it explains',
      );

      await tester.tap(find.text('Volgende'));
      await tester.pumpAndSettle();
      expect(find.text('Elk streepje is een stap.'), findsOneWidget);

      await tester.tap(find.text('Volgende'));
      await tester.pumpAndSettle();
      expect(find.text(settingsTip), findsOneWidget);

      await tester.tap(find.text('Volgende'));
      await tester.pumpAndSettle();
      expect(find.text(hideBarTip), findsOneWidget);
      expect(find.text('5 van 5'), findsOneWidget);
      expect(find.text('Overslaan'), findsNothing, reason: '"Klaar" says the same thing on the last stop');

      await tester.tap(find.text('Klaar'));
      await tester.pumpAndSettle();

      expect(find.byType(SpotlightScrim), findsNothing);
      expect(_topOf(tester, find.byType(AppHeader)), 0, reason: 'finishing leaves the bar where it is');
      expect(seen(), isTrue);
    });

    testWidgets('takes no press outside the lit part', (tester) async {
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      // The crumb is lit; the cog beside it is not.
      await tester.tap(find.byType(SettingsMenu), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('Licht'), findsNothing);
      expect(find.text('Terug naar de lijst.'), findsOneWidget);
    });

    testWidgets('moves on under reduced motion too', (tester) async {
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen, disableAnimations: true));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      // The slide it waits for takes no time, and still has to end.
      expect(find.text('Terug naar de lijst.'), findsOneWidget);
    });

    testWidgets('ends on Escape, and does not come back', (tester) async {
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.byType(SpotlightScrim), findsNothing);
      expect(seen(), isTrue);

      screen.value = lesson(key: const ValueKey('next lesson'));
      await tester.pumpAndSettle();

      expect(find.byType(SpotlightScrim), findsNothing);
    });

    testWidgets('ends when the lit crumb is followed', (tester) async {
      final screen = ValueNotifier<Widget>(const SizedBox());
      addTearDown(screen.dispose);
      // Keyed, as a new route is: an unkeyed one would update the lesson's own
      // publisher in place, and the bar hears about a new screen by its claim.
      screen.value = lesson(
        onLeave: () => screen.value = _screen(key: const ValueKey('catalog'), crumbs: const [AppCrumb('Python')]),
      );

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Balk tonen'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Python'));
      await tester.pumpAndSettle();

      expect(find.byType(SpotlightScrim), findsNothing);
      expect(seen(), isTrue);
    });

    testWidgets('does not run once seen', (tester) async {
      await GetIt.I<TourStore>().markSeen('lesson');
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();

      expect(find.byType(SpotlightScrim), findsNothing);
    });

    testWidgets("a screen's own introduction waits for the bar's, and leaves the bar away", (tester) async {
      const row = #row;
      final screen = ValueNotifier<Widget>(
        _screen(
          zen: true,
          crumbs: const [AppCrumb('Python')],
          tourId: 'lesson',
          tours: const [
            AppTour('deep-dive', [AppTourStop(row, 'Een verdieping.')]),
          ],
          child: const Center(
            child: TourTarget(id: row, child: SizedBox(width: 200, height: 30)),
          ),
        ),
      );
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      expect(find.text(showBarTip), findsOneWidget, reason: "the bar's comes first");

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Een verdieping.'), findsOneWidget);
      expect(find.text('1 van 1'), findsOneWidget);
      expect(_topOf(tester, find.byType(AppHeader)), -AppHeader.height);

      await tester.tap(find.text('Klaar'));
      await tester.pumpAndSettle();

      expect(find.byType(SpotlightScrim), findsNothing);
      expect(GetIt.I<TourStore>().hasSeen('deep-dive'), isTrue);
    });

    testWidgets('comes back at once when what was seen is forgotten', (tester) async {
      await GetIt.I<TourStore>().markSeen('lesson');
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightScrim), findsNothing);

      await GetIt.I<TourStore>().clear();
      await tester.pumpAndSettle();

      expect(find.text(showBarTip), findsOneWidget);
    });

    testWidgets('the debug menu on Alt+B offers the tips again', (tester) async {
      final screen = ValueNotifier<Widget>(lesson());
      addTearDown(screen.dispose);

      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();

      expect(find.text('Seen: lesson'), findsOneWidget);

      await tester.tap(find.text('Show tips again'));
      await tester.pumpAndSettle();

      expect(find.text('Debug'), findsNothing);
      expect(find.text(showBarTip), findsOneWidget);
    });
  });

  group('the debug menu', () {
    Future<void> pumpHost(WidgetTester tester) async {
      final screen = ValueNotifier<Widget>(_screen(crumbs: const [AppCrumb('Python')]));
      addTearDown(screen.dispose);
      await tester.pumpWidget(_host(screen));
      await tester.pumpAndSettle();
    }

    testWidgets('leaves Alt+B with another modifier to the browser', (tester) async {
      await pumpHost(tester);

      // Alt+Shift+B moves to the bookmarks bar in Chrome and Edge.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();

      expect(find.text('Colour vision'), findsNothing);
    });

    testWidgets('opens from the cog in a debug build', (tester) async {
      await pumpHost(tester);

      await tester.tap(find.byType(SettingsMenu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Debug'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Colour vision'), findsOneWidget);
    });

    testWidgets('lists every feature toggle the course names, and switches it', (tester) async {
      GetIt.I
        ..registerSingleton<Course>(
          const Course(
            lessons: [
              CourseLesson(
                entry: LessonEntry(subject: 'python', order: 1, paths: {'nl': 'x'}),
                translations: {'nl': Lesson(id: 'files', title: 'Files', feature: 'files', sections: [])},
              ),
            ],
          ),
        )
        ..registerSingleton<FeatureToggles>(FeatureToggles());
      final toggles = GetIt.I<FeatureToggles>();
      await pumpHost(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();

      expect(find.text('Off · 1 lesson'), findsOneWidget);

      // Below the fold of a 600px window: the panel scrolls. The rows are
      // sorted, so `files` is the first.
      final turnOn = find.text('Turn on').first;
      await tester.ensureVisible(turnOn);
      await tester.pumpAndSettle();
      await tester.tap(turnOn);
      await tester.pumpAndSettle();

      expect(toggles.isOn('files'), isTrue);
      expect(find.text('On · 1 lesson'), findsOneWidget);

      await tester.ensureVisible(find.text('All off'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All off'));
      await tester.pumpAndSettle();

      expect(toggles.anyOn, isFalse);
    });

    testWidgets('picks a simulation and stays open', (tester) async {
      await pumpHost(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Normal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tritanopia'));
      await tester.pumpAndSettle();

      expect(GetIt.I<ColorVisionController>().deficiency, ColorVisionDeficiency.tritanopia);
      expect(find.text('Colour vision'), findsOneWidget);
      expect(find.text('Tritanopia'), findsOneWidget, reason: 'the menu has closed, and the button says what is on');
    });
  });
}
