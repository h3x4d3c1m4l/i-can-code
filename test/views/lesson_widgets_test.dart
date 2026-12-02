
import 'dart:io';
import 'dart:ui' as ui;

import 'package:code_forge/code_forge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_confetti/flutter_confetti.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:i_can_code/l10n/generated/app_localizations.dart';
import 'package:i_can_code/services/lessons/course_icon.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/python/python_attempt_runner.dart';
import 'package:i_can_code/theme/app_theme.dart';
import 'package:i_can_code/theme/presets/app_color_preset.dart';
import 'package:i_can_code/theme/squircle_input_border.dart';
import 'package:i_can_code/theme/theme.dart';
import 'package:i_can_code/views/components/app_button.dart';
import 'package:i_can_code/views/components/app_button_row.dart';
import 'package:i_can_code/views/components/code_editor/code_editing_controller.dart';
import 'package:i_can_code/views/components/code_editor/code_editor_card.dart';
import 'package:i_can_code/views/components/duotone_icon.dart';
import 'package:i_can_code/views/components/lesson/code_sample.dart';
import 'package:i_can_code/views/components/lesson/collapsible_prose_group.dart';
import 'package:i_can_code/views/components/lesson/confetti_burst.dart';
import 'package:i_can_code/views/components/lesson/lesson_complete_panel.dart';
import 'package:i_can_code/views/components/lesson/lesson_prose.dart';
import 'package:i_can_code/views/components/lesson/optional_step_banner.dart';
import 'package:i_can_code/views/components/lesson/section_heading.dart';
import 'package:i_can_code/views/components/lesson/step_progress_bar.dart';
import 'package:i_can_code/views/components/run_button.dart';
import 'package:i_can_code/views/components/tour_target.dart';
import 'package:i_can_code/views/lesson_screen/components/file_dialog.dart';
import 'package:i_can_code/views/lesson_screen/components/files_card.dart';
import 'package:i_can_code/views/lesson_screen/components/line_ordering_board.dart';
import 'package:i_can_code/views/lesson_screen/components/output_panel.dart';
import 'package:i_can_code/views/lesson_screen/components/pair_match_board.dart';
import 'package:i_can_code/views/lesson_screen/components/prediction_field.dart';
import 'package:i_can_code/views/lesson_screen/components/prediction_verdict.dart';
import 'package:i_can_code/views/lesson_screen/components/scroll_to_on_arrival.dart';
import 'package:i_can_code/views/lesson_screen/components/step_transition.dart';
import 'package:i_can_code/views/subjects_screen/components/subject_card.dart';
import 'package:material_ui/material_ui.dart' show InputBorder, InputDecorator;

import '../support/code_editor.dart';
import '../support/recording_url_launcher.dart';

/// Wraps [child] in what the lesson widgets need: the app theme, the
/// localizations, and the scroll view they always sit inside — prose is taller
/// than the viewport, and without one the Column overflows.
Widget _host(Widget child, {Brightness brightness = Brightness.light}) => FTheme(
  data: buildAppTheme(brightness: brightness),
  child: Localizations(
    locale: const Locale('nl'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(1200, 800)),
        child: Align(
          child: SizedBox(
            width: 700,
            child: SingleChildScrollView(child: child),
          ),
        ),
      ),
    ),
  ),
);

/// [_host] plus the [Overlay] a tooltip needs. The app really does have one
/// above every screen — `OverlayHost` wraps the router, see *The bar* in
/// `CLAUDE.md` — so this is the shape the progress bar is built in, not a prop.
Widget _hostWithOverlay(Widget child) =>
    _host(
      Overlay(
        // `_host` puts its child in a scroll view, which gives the overlay
        // unbounded height; it sizes to this entry instead.
        initialEntries: [OverlayEntry(canSizeOverlay: true, builder: (_) => child)],
      ),
    );

/// [_host]'s theme and locale, under a real [Navigator] rather than a scroll
/// view: `showFDialog` looks one up, the same reason `app_header_test.dart`
/// builds one for the settings menu's own confirm dialog.
Widget _hostWithNavigator(Widget child) => FTheme(
  data: buildAppTheme(),
  child: Localizations(
    locale: const Locale('nl'),
    delegates: AppLocalizations.localizationsDelegates,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(1200, 800)),
        child: Navigator(
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => Align(child: SizedBox(width: 700, child: child)),
          ),
        ),
      ),
    ),
  ),
);

/// The position of the one scroll view under test that scrolls sideways.
ScrollPosition _sideways(WidgetTester tester) => tester
    .state<ScrollableState>(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.right))
    .position;

/// Stands in for the platform's clipboard, and answers with what was last put
/// on it. With [refuse] every write is turned down, the way a browser may.
String? Function() _clipboard(WidgetTester tester, {bool refuse = false}) {
  String? held;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method != 'Clipboard.setData') return null;
    if (refuse) throw PlatformException(code: 'copy_fail');
    held = (call.arguments as Map<Object?, Object?>)['text'] as String?;
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

  return () => held;
}

List<String> _titles(int count) => [for (var step = 1; step <= count; step++) 'Stap $step'];

void main() {
  late Lesson lesson;

  setUpAll(() {
    // The suite's own lesson rather than one that ships: the course lives
    // outside this repository, and a renderer test must not break because an
    // author reworded a paragraph.
    lesson = Lesson.parse(File('test/fixtures/lesson.md').readAsStringSync());
  });

  group('splitProseOnSubheadings', () {
    test('returns one headless group when there is no subheading', () {
      final groups = splitProseOnSubheadings('Alleen tekst.\n\nEn nog een alinea.');

      expect(groups, hasLength(1));
      expect(groups.single.heading, isNull);
      expect(groups.single.body, 'Alleen tekst.\n\nEn nog een alinea.');
    });

    test('keeps the prose before the first subheading as a headless group', () {
      final groups = splitProseOnSubheadings('Intro.\n\n### Een\n\nInhoud.');

      expect(groups.map((g) => g.heading), [null, 'Een']);
      expect(groups.first.body, 'Intro.');
      expect(groups.last.body, 'Inhoud.');
    });

    test('drops an empty preamble rather than rendering nothing', () {
      final groups = splitProseOnSubheadings('### Een\n\nInhoud.');

      expect(groups.map((g) => g.heading), ['Een']);
    });

    test('a `###` line inside a fence is code, not a heading', () {
      final groups = splitProseOnSubheadings('### Kop\n\n```python\n### niet een kop\n```\n\nNa.');

      expect(groups, hasLength(1));
      expect(groups.single.heading, 'Kop');
      expect(groups.single.body, contains('### niet een kop'));
    });

    test('a heading ending in {collapsed} asks to start folded', () {
      final groups = splitProseOnSubheadings('### Een {collapsed}\n\nInhoud.');

      expect(groups.single.heading, 'Een');
      expect(groups.single.collapsed, isTrue);
    });

    test('a heading without the marker starts open', () {
      final groups = splitProseOnSubheadings('### Een\n\nInhoud.');

      expect(groups.single.collapsed, isFalse);
    });

    test('the marker only counts at the end of the heading', () {
      final groups = splitProseOnSubheadings('### Over {collapsed} als markering\n\nInhoud.');

      expect(groups.single.heading, 'Over {collapsed} als markering');
      expect(groups.single.collapsed, isFalse);
    });

    test('a deeper heading is left to the renderer', () {
      final groups = splitProseOnSubheadings('#### Vier\n\nInhoud.');

      expect(groups, hasLength(1));
      expect(groups.single.heading, isNull);
    });
  });

  group('splitProseOnEmojiLists', () {
    test('prose without such a list comes back as one block of markdown', () {
      final blocks = splitProseOnEmojiLists('Tekst.\n\n- een\n- twee\n\nNa.');

      expect(blocks, hasLength(1));
      expect((blocks.single as ProseMarkdown).markdown, 'Tekst.\n\n- een\n- twee\n\nNa.');
    });

    test('a list whose items all open with an emoji is cut out of the prose around it', () {
      final blocks = splitProseOnEmojiLists('Voor.\n\n- ❓ een\n- 🏷️ twee\n\nNa.');

      expect(blocks, hasLength(3));
      expect((blocks[0] as ProseMarkdown).markdown, 'Voor.');
      expect((blocks[1] as ProseEmojiList).items, [(emoji: '❓', body: 'een'), (emoji: '🏷️', body: 'twee')]);
      expect((blocks[2] as ProseMarkdown).markdown, 'Na.');
    });

    test('one item without an emoji leaves the whole list to the renderer', () {
      final blocks = splitProseOnEmojiLists('- ❓ een\n- twee\n\nNa.');

      expect(blocks, hasLength(1));
      expect((blocks.single as ProseMarkdown).markdown, '- ❓ een\n- twee\n\nNa.');
    });

    test('an emoji needs a space and text behind it', () {
      for (final list in ['- ❓', '- ❓een', '- © een']) {
        expect(splitProseOnEmojiLists(list).single, isA<ProseMarkdown>(), reason: list);
      }
    });

    test('an emoji made of several code points stays whole', () {
      final blocks = splitProseOnEmojiLists('- 👩‍💻 een\n- 👍🏽 twee\n- 🇳🇱 drie');

      expect((blocks.single as ProseEmojiList).items.map((item) => item.emoji), ['👩‍💻', '👍🏽', '🇳🇱']);
    });

    test('a line indented under an item belongs to it, less the indentation', () {
      final blocks = splitProseOnEmojiLists('- ❓ een\n\n  ```python\n  if x:\n      print(x)\n  ```\n- 🏷️ twee');

      final items = (blocks.single as ProseEmojiList).items;
      expect(items.first.body, 'een\n\n```python\nif x:\n    print(x)\n```');
      expect(items.last.body, 'twee');
    });

    test('a list inside a fence is code, not a list', () {
      final blocks = splitProseOnEmojiLists('```text\n- ❓ een\n```');

      expect(blocks.single, isA<ProseMarkdown>());
    });

    test('a nested list is left to the renderer', () {
      final blocks = splitProseOnEmojiLists('- een\n  - ❓ twee');

      expect(blocks.single, isA<ProseMarkdown>());
    });
  });

  group('splitProseOnTables', () {
    test('prose without a table comes back as one block of markdown', () {
      final blocks = splitProseOnTables('Een | in de tekst.\n\nNa.');

      expect((blocks.single as ProseMarkdown).markdown, 'Een | in de tekst.\n\nNa.');
    });

    test('a table is cut out of the prose around it, up to the first blank line', () {
      final blocks = splitProseOnTables('Voor.\n\n| a | b |\n| --- | :-: |\n| 1 | 2 |\n\nNa.');

      expect(blocks, hasLength(3));
      expect((blocks[0] as ProseMarkdown).markdown, 'Voor.');
      expect((blocks[1] as ProseTable).markdown, '| a | b |\n| --- | :-: |\n| 1 | 2 |');
      expect((blocks[2] as ProseMarkdown).markdown, 'Na.');
    });

    test('a table inside a fence is code, not a table', () {
      final blocks = splitProseOnTables('```text\n| a | b |\n| --- | --- |\n```');

      expect(blocks.single, isA<ProseMarkdown>());
    });

    test('a table indented under a list item stays in the list', () {
      final blocks = splitProseOnTables('- een\n\n  | a | b |\n  | --- | --- |\n- twee');

      expect(blocks.single, isA<ProseMarkdown>());
    });

    test('dashes without a pipe underline a heading rather than a header row', () {
      final blocks = splitProseOnTables('a | b\n---');

      expect(blocks.single, isA<ProseMarkdown>());
    });
  });

  group('LessonProse', () {
    testWidgets('renders every section of the fixture without throwing', (tester) async {
      for (final section in lesson.sections) {
        await tester.pumpWidget(_host(LessonProse(markdown: section.prose)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: section.title);
      }
    });

    testWidgets('shows the prose but never the hidden blocks', (tester) async {
      await tester.pumpWidget(_host(LessonProse(markdown: lesson.sections.first.prose)));
      await tester.pumpAndSettle();

      expect(find.textContaining('Welcome to the first lesson'), findsOneWidget);
      expect(find.textContaining('metadata'), findsNothing);
      expect(find.textContaining('raise Exception'), findsNothing);
    });

    testWidgets('keeps a worked example as a code block', (tester) async {
      await tester.pumpWidget(_host(LessonProse(markdown: lesson.sections.first.prose)));
      await tester.pumpAndSettle();

      expect(find.textContaining('print("Hello, world")'), findsOneWidget);
    });

    testWidgets('a code block is spaced evenly above and below', (tester) async {
      await tester.pumpWidget(
        _host(const LessonProse(markdown: 'Voor.\n\n```python\nprint("x")\n```\n\nNa.')),
      );
      await tester.pumpAndSettle();

      final code = find.textContaining('print("x")');
      final card = tester.getRect(find.ancestor(of: code, matching: find.byType(DecoratedBox)).first);
      final above = tester.getRect(find.textContaining('Voor.'));
      final below = tester.getRect(find.textContaining('Na.'));
      final inside = tester.getRect(code);

      // 6 paragraph spacing + 20 sheet blockSpacing + 8 of the block's own.
      // A paragraph carries its spacing below itself, so without the builder's
      // trailing space the gap under a block would be 8px against 26 above.
      expect(card.top - above.bottom, 34);
      expect(below.top - card.bottom, 34);
      // The card's own padding. Its top gap is larger because the language
      // label sits above the code inside the card.
      expect(card.bottom - inside.bottom, CodeEditorCard.codePadding.bottom);
    });

    testWidgets('a subheading becomes a group that starts open', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: 'Intro.\n\n### Kop\n\nInhoud.')));
      await tester.pumpAndSettle();

      expect(find.byType(CollapsibleProseGroup), findsOneWidget);
      expect(find.textContaining('Inhoud.'), findsOneWidget);
      // The prose before the first `###` stays outside the group.
      expect(find.textContaining('Intro.'), findsOneWidget);
    });

    testWidgets('pressing a subheading folds its prose away, and again unfolds it', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: '### Kop\n\nInhoud.')));
      await tester.pumpAndSettle();

      final group = find.byType(CollapsibleProseGroup);
      final open = tester.getSize(group).height;
      final heading = tester.getSize(find.text('Kop')).height;

      await tester.tap(find.text('Kop'));
      await tester.pumpAndSettle();

      final folded = tester.getSize(group).height;
      expect(folded, lessThan(open));
      // Nothing of the prose is left standing: only the heading remains.
      expect(folded, lessThanOrEqualTo(heading + 8));

      await tester.tap(find.text('Kop'));
      await tester.pumpAndSettle();

      expect(tester.getSize(group).height, open);
    });

    testWidgets('pressing a link opens it', (tester) async {
      final launcher = RecordingUrlLauncher.install();

      await tester.pumpWidget(_host(const LessonProse(markdown: '[documentatie](https://example.com/music.html)')));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('documentatie'));

      expect(launcher.launched, ['https://example.com/music.html']);
    });

    testWidgets('with a hanging gutter every line of prose shares one left edge', (tester) async {
      await tester.pumpWidget(
        _host(const LessonProse(markdown: 'Intro.\n\n### Kop\n\nInhoud.', hangingGutter: true)),
      );
      await tester.pumpAndSettle();

      final intro = tester.getRect(find.textContaining('Intro.'));
      final heading = tester.getRect(find.text('Kop'));
      final content = tester.getRect(find.textContaining('Inhoud.'));
      final chevron = tester.getRect(find.byIcon(FLucideIcons.chevronDown));

      expect(heading.left, intro.left);
      expect(content.left, intro.left);
      // The chevron sits in the gutter the prose is indented by, not outside it.
      expect(chevron.right, lessThanOrEqualTo(heading.left));
      expect(heading.left - CollapsibleProseGroup.gutter, lessThanOrEqualTo(chevron.left));
    });

    testWidgets('the chevron itself is pressable, not just the heading', (tester) async {
      await tester.pumpWidget(
        _host(const LessonProse(markdown: '### Kop\n\nInhoud.', hangingGutter: true)),
      );
      await tester.pumpAndSettle();

      final group = find.byType(CollapsibleProseGroup);
      final open = tester.getSize(group).height;

      await tester.tapAt(tester.getCenter(find.byIcon(FLucideIcons.chevronDown)));
      await tester.pumpAndSettle();

      expect(tester.getSize(group).height, lessThan(open));
    });

    testWidgets('a heading marked {collapsed} arrives folded, without animating open', (tester) async {
      await tester.pumpWidget(
        _host(const LessonProse(markdown: '### Kop {collapsed}\n\nInhoud.', hangingGutter: true)),
      );
      await tester.pump();

      final group = find.byType(CollapsibleProseGroup);
      final folded = tester.getSize(group).height;
      // The marker is a directive, not part of the title.
      expect(find.text('Kop'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(tester.getSize(group).height, folded);

      await tester.tap(find.text('Kop'));
      await tester.pumpAndSettle();
      expect(tester.getSize(group).height, greaterThan(folded));
    });

    testWidgets('a step without subheadings builds no group at all', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: 'Alleen tekst.')));
      await tester.pumpAndSettle();

      expect(find.byType(CollapsibleProseGroup), findsNothing);
    });

    testWidgets('a code block names its language in the corner', (tester) async {
      await tester.pumpWidget(
        _host(const LessonProse(markdown: '```python\nprint("x")\n```')),
      );
      await tester.pumpAndSettle();

      // The language's *name*, through `subjectLabel`, and not the fence's own
      // token: the corner of the card reads the way the editor's strip does.
      expect(find.text('Python'), findsOneWidget);

      // Right-aligned like the editor card's runtime label, with the copy
      // button after it where the editor has its reset.
      final card = tester.getRect(
        find.ancestor(of: find.textContaining('print("x")'), matching: find.byType(DecoratedBox)).first,
      );
      final label = tester.getRect(find.text('Python'));
      final copy = tester.getRect(find.bySemanticsLabel('Kopiëren'));
      expect(
        card.right - copy.right,
        CodeEditorCard.headerPadding.right,
        reason: 'a worked example and the editor indent identically',
      );
      expect(label.right, lessThan(copy.left));
    });

    testWidgets('a block with no language keeps the strip, for its copy button', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: '```\nplain text\n```')));
      await tester.pumpAndSettle();

      final copy = tester.getRect(find.bySemanticsLabel('Kopiëren'));
      final code = tester.getRect(find.textContaining('plain text'));

      expect(code.top, greaterThan(copy.bottom));
    });

    testWidgets('a python block is syntax highlighted', (tester) async {
      await tester.pumpWidget(_host(LessonProse(markdown: lesson.sections.first.prose)));
      await tester.pumpAndSettle();

      final block = tester.widget<Text>(find.textContaining('print("Hello, world")'));
      final colours = <Color?>{};
      block.textSpan!.visitChildren((span) {
        if (span is TextSpan && (span.text?.isNotEmpty ?? false)) colours.add(span.style?.color);
        return true;
      });

      expect(colours.length, greaterThan(1), reason: 'a highlighted line uses more than one colour');
    });

    testWidgets('a block in an unknown language stays readable', (tester) async {
      // No grammar is not an error — the sample still has to be legible.
      await tester.pumpWidget(_host(const LessonProse(markdown: '```brainfuck\n+[->+]\n```')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('+[->+]'), findsOneWidget);
    });

    testWidgets('a code block is legible on the dark surface', (tester) async {
      // `styleSheet.code` is shared with inline code, which sits on the light
      // page, so the block needs its own builder — keyed on `pre`, not `code`.
      await tester.pumpWidget(_host(LessonProse(markdown: lesson.sections.first.prose)));
      await tester.pumpAndSettle();

      final block = tester.widget<Text>(find.textContaining('print("Hello, world")'));
      final tokens = buildAppTheme().extensions.whereType<AppTheme>().first;

      // The highlighter colours the tokens it recognises and leaves the rest on
      // the base style, which must still read against the dark surface.
      expect(block.textSpan!.style?.color, tokens.colors.codeForeground);
      expect(block.textSpan!.style?.color, isNot(tokens.colors.codeBackground));
    });

    testWidgets('a code block fills the width it is given', (tester) async {
      await tester.pumpWidget(_host(LessonProse(markdown: lesson.sections.first.prose)));
      await tester.pumpAndSettle();

      final box = tester.renderObject<RenderBox>(
        find.ancestor(of: find.textContaining('print("Hello, world")'), matching: find.byType(SizedBox)).first,
      );
      expect(box.size.width, 700, reason: 'the host is 700 wide; a one-line example must not shrink-wrap');
    });

    testWidgets('an emoji list draws each emoji where the bullet would be', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: 'Voor.\n\n- ❓ `input` stelt een vraag\n- 🏷️ twee')));
      await tester.pumpAndSettle();

      expect(find.text('•'), findsNothing);
      // Out of the item's own text, or it would be drawn twice.
      expect(find.textContaining('❓'), findsOneWidget);
      expect(tester.getRect(find.text('❓')).right, tester.getRect(find.textContaining('stelt een vraag')).left);
      expect(tester.getRect(find.text('❓')).left, tester.getRect(find.textContaining('Voor.')).left);
    });

    testWidgets('an emoji list is spaced the way an ordinary list is', (tester) async {
      Future<List<double>> tops(String list) async {
        await tester.pumpWidget(_host(LessonProse(markdown: 'Voor.\n\n$list\n\nNa.')));
        await tester.pumpAndSettle();

        return [
          for (final text in ['Voor.', 'een', 'twee', 'Na.']) tester.getRect(find.textContaining(text)).top,
        ];
      }

      expect(await tops('- ❓ een\n- 🏷️ twee'), await tops('- een\n- twee'));
    });

    testWidgets('a list without emoji keeps its bullets', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: '- een\n- twee')));
      await tester.pumpAndSettle();

      expect(find.text('•'), findsNWidgets(2));
    });

    testWidgets('a table is drawn in the theme, not in Material light', (tester) async {
      await tester.pumpWidget(
        _host(
          const LessonProse(markdown: 'Voor.\n\n| Vorm | Set |\n| --- | --- |\n| Volgorde | nee |'),
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();

      Color? colorOf(String text) => tester.widget<Text>(find.text(text)).textSpan!.style?.color;
      expect(colorOf('nee'), colorOf('Voor.'));
      expect(colorOf('Set'), buildAppTheme(brightness: Brightness.dark).colors.secondaryForeground);
    });

    testWidgets('a table whose words fit fills the width and does not scroll', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: '| a | b |\n| --- | --- |\n| een | twee |')));
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(Table)).width, 700);
      expect(_sideways(tester).maxScrollExtent, 0);
    });

    testWidgets('a table too wide for its column scrolls sideways rather than break a word', (tester) async {
      await tester.pumpWidget(
        _host(
          const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              child: LessonProse(markdown: '| eigenschap | woordenboek |\n| --- | --- |\n| volgorde | toevoegen |'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_sideways(tester).maxScrollExtent, greaterThan(0));
      final cells = tester.renderObjectList<RenderParagraph>(
        find.descendant(of: find.byType(Table), matching: find.byType(RichText)),
      );
      for (final cell in cells) {
        expect(
          cell.size.width,
          greaterThanOrEqualTo(cell.getMinIntrinsicWidth(double.infinity) - precisionErrorTolerance),
          reason: cell.text.toPlainText(),
        );
      }
    });

    testWidgets('a table is spaced from the prose below it as a list is', (tester) async {
      Future<double> gapUnder(String block, Finder last) async {
        await tester.pumpWidget(_host(LessonProse(markdown: 'Voor.\n\n$block\n\nNa.')));
        await tester.pumpAndSettle();

        return tester.getRect(find.textContaining('Na.')).top - tester.getRect(last).bottom;
      }

      // Its scroll view leaves the scrollbar room underneath, out of the gap.
      expect(
        await gapUnder('| a | b |\n| --- | --- |\n| een | twee |', find.byType(Table)),
        await gapUnder('- ❓ een\n- 🏷️ twee', find.textContaining('twee')),
      );
    });

    testWidgets('a cell with inline code keeps the line height of the cells beside it', (tester) async {
      await tester.pumpWidget(_host(const LessonProse(markdown: '| a | b |\n| --- | --- |\n| een `in` | twee |')));
      await tester.pumpAndSettle();

      // The package forces the line height of a mixed cell from `p`.
      expect(tester.getSize(find.textContaining('een')).height, tester.getSize(find.text('twee')).height);
    });
  });

  group('FilesCard', () {
    testWidgets('names each file as written, under an upper-cased label', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(
          FilesCard(label: 'Bestanden', files: [ShownFile.given('Cijfers.csv', 'naam\n')]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BESTANDEN'), findsOneWidget);
      expect(find.text('Cijfers.csv'), findsOneWidget, reason: 'a file name is not a label to shout');
      expect(find.text('naam'), findsNothing, reason: 'what it holds opens in a dialog');
    });

    testWidgets('opens a file in a dialog, and closes it again', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(
          FilesCard(label: 'Bestanden', files: [ShownFile.given('cijfers.csv', 'naam,cijfer\nSanne,7.5\n')]),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Open cijfers.csv'));
      await tester.pumpAndSettle();

      expect(find.text('naam,cijfer\nSanne,7.5'), findsOneWidget);
      expect(find.textContaining('staat naast je programma'), findsOneWidget);

      await tester.tap(find.text('Sluiten'));
      await tester.pumpAndSettle();
      expect(find.text('naam,cijfer\nSanne,7.5'), findsNothing);
    });

    testWidgets('shows rows ended in \\r\\n as plain lines, and copies them as written', (tester) async {
      // What `csv.writer` writes. Drawn as is, every row would leave a gap under it.
      final copied = _clipboard(tester);
      await tester.pumpWidget(
        _hostWithNavigator(
          const FilesCard(
            label: 'Geschreven bestanden',
            files: [ShownFile(path: 'uit.csv', text: 'a\r\nb\r\n', origin: FileOrigin.created)],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('uit.csv'));
      await tester.pumpAndSettle();

      expect(find.text('a\nb'), findsOneWidget);
      expect(find.textContaining('Je programma heeft dit bestand geschreven'), findsOneWidget);

      await tester.tap(find.text('Kopiëren'));
      await tester.pumpAndSettle();
      expect(copied(), 'a\r\nb\r\n');
      // The tick has to be gone before the test ends, or its timer outlives it.
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('tags a file the program changed, and says so when it is opened', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(
          const FilesCard(
            label: 'Geschreven bestanden',
            files: [ShownFile(path: 'cijfers.csv', text: 'x\n', origin: FileOrigin.changed)],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('gewijzigd'), findsOneWidget);

      await tester.tap(find.text('cijfers.csv'));
      await tester.pumpAndSettle();
      expect(find.textContaining('weer zoals het was'), findsOneWidget);
    });

    testWidgets('says what it cannot show, and offers nothing to copy', (tester) async {
      for (final (file, says) in const [
        (ShownFile(path: 'data.bin', text: null, origin: FileOrigin.created), 'geen tekst'),
        (ShownFile(path: 'leeg.txt', text: '', origin: FileOrigin.created), 'is leeg'),
      ]) {
        await tester.pumpWidget(_hostWithNavigator(FilesCard(label: 'Geschreven bestanden', files: [file])));
        await tester.pumpAndSettle();
        await tester.tap(find.text(file.path));
        await tester.pumpAndSettle();

        expect(find.textContaining(says), findsOneWidget, reason: file.path);
        expect(find.text('Kopiëren'), findsNothing, reason: file.path);
        await tester.tap(find.text('Sluiten'));
        await tester.pumpAndSettle();
        // A fresh Navigator for the next file: the old one keeps its page.
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('says when it shows only the start of a file', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(
          const FilesCard(
            label: 'Geschreven bestanden',
            files: [ShownFile(path: 'groot.txt', text: 'xxx', truncated: true, origin: FileOrigin.created)],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('groot.txt'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Dit is het begin'), findsOneWidget);
    });

    testWidgets('offers no download where there is no browser to save through', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(FilesCard(label: 'Bestanden', files: [ShownFile.given('a.txt', '1\n')])),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('a.txt'));
      await tester.pumpAndSettle();

      expect(find.text('Downloaden'), findsNothing);
    });
  });

  group('OutputPanel', () {
    testWidgets('a pass shows the output and the verdict', (tester) async {
      await tester.pumpWidget(
        _host(const OutputPanel(result: AttemptResult(passed: true, output: 'Hello, world\n'))),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello, world'), findsOneWidget);
      expect(find.text('Goed!'), findsOneWidget);
    });

    testWidgets('lists the files the program wrote under its output', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(
          const OutputPanel(
            result: AttemptResult(
              passed: true,
              output: 'klaar\n',
              writtenFiles: [WrittenFile(path: 'uit.csv', text: 'a\n', size: 2)],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GESCHREVEN BESTANDEN'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('uit.csv')).dy,
        greaterThan(tester.getTopLeft(find.text('klaar')).dy),
        reason: 'the output is what the student asked for; the files come after it',
      );
    });

    testWidgets('shows no files card for a program that wrote none', (tester) async {
      await tester.pumpWidget(
        _host(const OutputPanel(result: AttemptResult(passed: true, output: 'klaar\n'))),
      );
      await tester.pumpAndSettle();

      expect(find.text('GESCHREVEN BESTANDEN'), findsNothing);
    });

    testWidgets('says so when more files were written than it lists', (tester) async {
      await tester.pumpWidget(
        _hostWithNavigator(
          const OutputPanel(
            result: AttemptResult(
              passed: true,
              output: '',
              writtenFiles: [WrittenFile(path: 'f00.txt', text: 'x', size: 1)],
              filesCut: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('meer bestanden'), findsOneWidget);
    });

    testWidgets('the verdict stands above the output, whatever it says', (tester) async {
      // The answer to what the student asked, before the evidence for it. Output
      // is capped at 256 KB, so a runaway program must not push it off screen.
      for (final entry in {
        const AttemptResult(passed: true, output: 'Hello, world\n'): 'Goed!',
        const AttemptResult(passed: false, output: 'Hello, world\n', checkMessage: 'Bijna.'): 'Bijna.',
      }.entries) {
        await tester.pumpWidget(_host(OutputPanel(result: entry.key)));
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.textContaining(entry.value)).dy,
          lessThan(tester.getTopLeft(find.text('Hello, world')).dy),
          reason: entry.value,
        );
      }
    });

    testWidgets('a failed check shows the validator\'s own words', (tester) async {
      await tester.pumpWidget(
        _host(
          const OutputPanel(
            result: AttemptResult(passed: false, output: '', checkMessage: 'Gebruik de print-functie.'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Gebruik de print-functie.'), findsOneWidget);
      expect(find.text('Goed!'), findsNothing);
    });

    testWidgets('a check message is markdown, not literal backticks', (tester) async {
      // Validator messages are authored beside the lesson's prose and use the
      // same code spans, so they must be rendered the same way.
      await tester.pumpWidget(
        _host(
          const OutputPanel(
            result: AttemptResult(
              passed: false,
              output: '',
              checkMessage: '`print` eerst 42, gebruik 2 losse `print`-regels.',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('`'), findsNothing, reason: 'backticks must be markup, not content');
      expect(find.textContaining('print'), findsWidgets);
    });

    testWidgets('a crash introduces the traceback before showing it', (tester) async {
      await tester.pumpWidget(
        _host(
          const OutputPanel(
            result: AttemptResult(passed: false, output: '', programError: 'NameError: prnt'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // A bare traceback reads as the app breaking.
      expect(find.text('Python kon je code niet (geheel) uitvoeren:'), findsOneWidget);
    });

    testWidgets('a crash shows the traceback and no verdict', (tester) async {
      await tester.pumpWidget(
        _host(
          const OutputPanel(
            result: AttemptResult(
              passed: false,
              output: 'before\n',
              programError: 'Traceback (most recent call last):\nNameError: prnt',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('before'), findsOneWidget);
      expect(find.textContaining('NameError'), findsOneWidget);
      expect(find.text('Goed!'), findsNothing);
    });

    testWidgets('a run with no output at all still shows its verdict', (tester) async {
      await tester.pumpWidget(_host(const OutputPanel(result: AttemptResult(passed: true, output: ''))));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Goed!'), findsOneWidget);
    });

    testWidgets('a pytest run lists its tests between the verdict and the output', (tester) async {
      await tester.pumpWidget(
        _host(
          const OutputPanel(
            result: AttemptResult(
              passed: false,
              output: '1 failed, 1 passed\n',
              testsProblem: TestsProblem.failing,
              tests: [
                TestOutcome(name: 'test_deel', kind: TestOutcomeKind.passed),
                TestOutcome(name: 'test_nul', kind: TestOutcomeKind.failed, message: 'assert 4 == 5'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final verdict = tester.getTopLeft(find.textContaining('Nog niet elke test slaagt')).dy;
      final list = tester.getTopLeft(find.text('test_deel')).dy;
      final output = tester.getTopLeft(find.text('1 failed, 1 passed')).dy;
      expect(verdict, lessThan(list));
      expect(list, lessThan(output));
      expect(find.text('assert 4 == 5'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('mislukt')), findsOneWidget);
    });

    testWidgets('an unmessaged require_aaa is said in the reader\'s language', (tester) async {
      await tester.pumpWidget(
        _host(
          const OutputPanel(
            result: AttemptResult(passed: false, output: '', checkMessage: 'English placeholder', aaaTest: 'test_deel'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Geef in'), findsOneWidget);
      expect(find.textContaining('English placeholder'), findsNothing);
    });
  });

  group('PredictionField', () {
    testWidgets('takes the app\'s corner, which a text field cannot be given directly', (tester) async {
      // forui types a field's border as Material's InputBorder, whose concrete
      // forms draw a plain rounded rectangle — so this is the one control in the
      // app that `squircle()` cannot reach. See SquircleInputBorder.
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_host(PredictionField(controller: controller, onChange: (_) {})));
      await tester.pumpAndSettle();

      final border = tester.widget<InputDecorator>(find.byType(InputDecorator)).decoration.border;
      final states = <Set<WidgetState>>[{}, {WidgetState.focused}, {WidgetState.disabled}];

      for (final state in states) {
        expect(
          (border! as WidgetStateProperty<InputBorder>).resolve(state),
          isA<SquircleInputBorder>(),
          reason: '$state',
        );
      }
    });
  });

  group('CodeEditorCard', () {
    // code_forge asserts on an unbounded height, and the card always sits inside
    // a scroll view, which is exactly the constraint the app hands it.
    testWidgets('a capped editor takes the Enter key up to its limit', (tester) async {
      final controller = CodeEditingController(text: 'print(1)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(
          CodeEditorCard(
            controller: controller,
            status: 'python',
            maxLines: 2,
            height: CodeEditorCard.heightForLines(2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CodeForge));
      await tester.pump();
      typeInto(controller, '\n');
      await tester.pump();

      expect(controller.text, 'print(1)\n', reason: 'the second line is inside the limit');

      // The card is sized to the limit, so a third line could only scroll out
      // of sight.
      typeInto(controller, '\n');
      await tester.pump(codeForgeTimers);

      expect(controller.text, 'print(1)\n', reason: 'and the split line is rejoined exactly as it was');
    });

    testWidgets('a capped editor leaves the caret where Enter found it', (tester) async {
      final controller = CodeEditingController(text: 'print(1)\nprint(2)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(
          CodeEditorCard(
            controller: controller,
            status: 'python',
            maxLines: 2,
            height: CodeEditorCard.heightForLines(2),
          ),
        ),
      );
      await tester.pump();

      controller.selection = const TextSelection.collapsed(offset: 12);
      typeInto(controller, '\n');
      await tester.pump(codeForgeTimers);

      expect(controller.text, 'print(1)\nprint(2)', reason: 'an Enter mid-word past the limit does nothing');
      expect(controller.selection, const TextSelection.collapsed(offset: 12));
    });

    testWidgets('a capped editor flattens what a paste adds past the limit', (tester) async {
      final controller = CodeEditingController(text: 'print(1)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(
          CodeEditorCard(
            controller: controller,
            status: 'python',
            maxLines: 2,
            height: CodeEditorCard.heightForLines(2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter is not the only way a newline arrives.
      controller.text = 'print(1)\nprint(2)\nprint(3)';
      await tester.pumpAndSettle();

      // The lines past the limit are joined onto the last one it allows, rather
      // than dropped: nothing the student typed disappears.
      expect(controller.text, 'print(1)\nprint(2)print(3)');
    });

    testWidgets('a normal editor still accepts the Enter key', (tester) async {
      final controller = CodeEditingController(text: 'print(1)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_host(CodeEditorCard(controller: controller, status: 'python')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CodeForge));
      await tester.pump();
      typeInto(controller, '\n');
      await tester.pump(codeForgeTimers);

      expect(controller.text, contains('\n'));
    });

    testWidgets('shows line numbers', (tester) async {
      final controller = CodeEditingController(text: 'print(1)\nprint(2)\nprint(3)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_host(CodeEditorCard(controller: controller, status: 'python')));
      await tester.pumpAndSettle();

      // A traceback says "line 3", which needs line 3 labelled.
      expect(tester.widget<CodeForge>(find.byType(CodeForge)).codeForgeFeatures.enableGutter, isTrue);
    });

    testWidgets('a capped editor has no gutter', (tester) async {
      final controller = CodeEditingController(text: 'print(1)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(
          CodeEditorCard(
            controller: controller,
            status: 'python',
            maxLines: 2,
            height: CodeEditorCard.heightForLines(2),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Short enough to count by eye, so a column of numbers beside it is only
      // clutter.
      expect(tester.widget<CodeForge>(find.byType(CodeForge)).codeForgeFeatures.enableGutter, isFalse);
    });

    testWidgets('an editor sized to its lines has nothing to scroll', (tester) async {
      // code_forge lays its code out at least as large as the window, which
      // let a box of six lines scroll a screen down, and sideways in a box
      // narrower than the window.
      for (final lines in [1, 2, 6]) {
        final controller = CodeEditingController(
          text: List.generate(lines, (index) => 'print($index)').join('\n'),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          _host(
            CodeEditorCard(
              controller: controller,
              status: 'python',
              height: CodeEditorCard.heightForLines(lines),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Its two-dimensional view builds subclasses of Scrollable, one per axis.
        final scrollables = tester.stateList<ScrollableState>(
          find.descendant(of: find.byType(CodeForge), matching: find.byWidgetPredicate((widget) => widget is Scrollable)),
        );
        final vertical = scrollables.firstWhere((state) => state.axisDirection == AxisDirection.down);
        final horizontal = scrollables.firstWhere((state) => state.axisDirection == AxisDirection.right);

        expect(vertical.position.maxScrollExtent, 0, reason: '$lines line(s) must fit');
        expect(horizontal.position.maxScrollExtent, 0, reason: 'short lines must not scroll sideways');
      }
    });

    testWidgets('lays out inside a scroll view', (tester) async {
      final controller = CodeEditingController(text: 'print(42)\nprint(3.14)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_host(CodeEditorCard(controller: controller, status: 'python')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('main.py'), findsOneWidget);
      expect(find.text('python'), findsOneWidget);
    });

    testWidgets('takes the height it is given, however long the code is', (tester) async {
      final long = CodeEditingController(text: List.filled(80, 'print(1)').join('\n'));
      addTearDown(long.dispose);

      final height = CodeEditorCard.heightForLines(2);
      await tester.pumpWidget(_host(CodeEditorCard(controller: long, status: 'python', height: height)));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(CodeForge)).height,
        height,
        reason: '80 lines must scroll inside the editor, not stretch the page',
      );
    });

    testWidgets('no reset button when there is no starter code to reset to', (tester) async {
      final controller = CodeEditingController(text: 'print(1)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_host(CodeEditorCard(controller: controller, status: 'python')));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Code herstellen'), findsNothing);
    });

    testWidgets('a reset button restores the starter code, after asking', (tester) async {
      final controller = CodeEditingController(text: 'print("gewijzigd")');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _hostWithNavigator(
          CodeEditorCard(controller: controller, status: 'python', starterCode: 'print("start")'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Code herstellen'));
      await tester.pumpAndSettle();

      // Irreversible, so it asks, and backing out leaves the code alone.
      expect(find.text('Code herstellen?'), findsOneWidget);
      await tester.tap(find.text('Annuleren'));
      await tester.pumpAndSettle();
      expect(controller.text, 'print("gewijzigd")');

      await tester.tap(find.bySemanticsLabel('Code herstellen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Herstel'));
      await tester.pumpAndSettle();

      expect(controller.text, 'print("start")');
    });
  });

  group('StepProgressBar', () {
    List<String> titles(int count) => _titles(count);

    testWidgets('a segment names its step on hover', (tester) async {
      // A row of identical bars is the one part of the header that cannot say
      // where it goes, so hovering one has to.
      await tester.pumpWidget(
        _hostWithOverlay(
          Align(child: StepProgressBar(titles: titles(3), current: 0, passed: const {}, onTap: (_) {})),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2. Stap 2'), findsNothing);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey(1))));
      // The clock has to be moved on by hand: forui waits out `hoverEnterDuration`
      // with a `Future.delayed`, which schedules no frame for pumpAndSettle to
      // find.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('2. Stap 2'), findsOneWidget);
    });

    testWidgets('a screen reader hears the step\'s name, not just its number', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host(Align(child: StepProgressBar(titles: titles(3), current: 0, passed: const {}, onTap: (_) {}))));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('2 / 3: Stap 2'), findsOneWidget);

      handle.dispose();
    });

    testWidgets('renders one segment per step and reports taps', (tester) async {
      var tapped = -1;
      await tester.pumpWidget(
        _host(
          StepProgressBar(titles: _titles(3), current: 1, passed: const {0}, onTap: (step) => tapped = step),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey(0)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey(2)));
      // FTappable runs a short timer for its pressed state, and leaving it
      // pending fails the test.
      await tester.pumpAndSettle();

      expect(tapped, 2);
    });

    testWidgets('paints passed, current and upcoming differently', (tester) async {
      await tester.pumpWidget(
        _host(
          Align(
            child: StepProgressBar(titles: _titles(3), current: 1, passed: const {0}, onTap: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Color? fillOf(int step) {
        final box = tester.widget<DecoratedBox>(
          find.descendant(of: find.byKey(ValueKey(step)), matching: find.byType(DecoratedBox)).first,
        );
        return (box.decoration as ShapeDecoration).color;
      }

      final colors = buildAppTheme().extensions.whereType<AppTheme>().first.colors;

      // An info step reaches `passed` by being walked past, so this is also
      // what a completed reading step looks like.
      expect(fillOf(0), colors.progressComplete);
      expect(fillOf(1), colors.progressCurrent);
      expect(fillOf(2), colors.progressTrack);
    });

    testWidgets('is compact enough to sit in the header', (tester) async {
      await tester.pumpWidget(
        _host(Align(child: StepProgressBar(titles: _titles(4), current: 0, passed: const {}, onTap: (_) {}))),
      );
      await tester.pumpAndSettle();

      // Four segments and three 6px gaps.
      expect(
        tester.getSize(find.byType(StepProgressBar)).width,
        4 * StepProgressBar.segmentWidth + 3 * 6,
      );
    });
  });

  group('CodeEditorCard colours', () {
    testWidgets('draws its caret against the editor, not the page', (tester) async {
      // `colors.primary` is near-black in the neutral preset, and so is the
      // editor's surface, which would make the caret invisible.
      final controller = CodeEditingController(text: 'print(1)');
      addTearDown(controller.dispose);

      await tester.pumpWidget(_host(CodeEditorCard(controller: controller, status: 'python')));
      await tester.pumpAndSettle();

      final tokens = buildAppTheme().extensions.whereType<AppTheme>().first;
      final style = tester.widget<CodeForge>(find.byType(CodeForge)).codeForgeStyling.selectionStyle!;

      expect(style.cursorColor, tokens.colors.codeForeground);
      expect(style.cursorColor, isNot(tokens.colors.codeBackground));
      expect(style.cursorColor, isNot(buildAppTheme().colors.primary));
    });
  });

  group('the step heading', () {
    // One size for every kind, so the steps read as one sequence.
    //
    // Built here rather than looked up in the fixture lesson: this is about the
    // heading, not about which kinds a lesson happens to use, and searching the
    // lesson made a new SectionKind fail here for the wrong reason.
    for (final kind in SectionKind.values) {
      testWidgets('${kind.name} uses the shared title size', (tester) async {
        final section = LessonSection(id: kind.name, title: 'Een kop', kind: kind, prose: '', emoji: '🔮');

        await tester.pumpWidget(_host(SectionHeading(section: section)));
        await tester.pumpAndSettle();

        // `textContaining`, not `text`: the heading is a `Text.rich` whose
        // first span is the step's emoji.
        expect(
          tester.widget<Text>(find.textContaining(section.title)).style?.fontSize,
          SectionHeading.titleSize,
        );
      });
    }

    testWidgets('the step\'s emoji is drawn in front of its title', (tester) async {
      final section = lesson.sections.first;

      await tester.pumpWidget(_host(SectionHeading(section: section)));
      await tester.pumpAndSettle();

      final heading = tester.widget<Text>(find.textContaining(section.title));

      expect(section.emoji, isNotNull, reason: 'the fixture lesson should carry one');
      expect(heading.textSpan?.toPlainText(), startsWith(section.emoji!));
    });

    testWidgets('a step without an emoji still renders its title', (tester) async {
      const section = LessonSection(id: 's', title: 'Zonder emoji', kind: SectionKind.info, prose: '');

      await tester.pumpWidget(_host(const SectionHeading(section: section)));
      await tester.pumpAndSettle();

      expect(tester.widget<Text>(find.textContaining('Zonder emoji')).textSpan?.toPlainText(), 'Zonder emoji');
    });

    testWidgets('a required step carries no badge and no way past it', (tester) async {
      await tester.pumpWidget(_host(SectionHeading(section: lesson.sections.first)));
      await tester.pumpAndSettle();

      expect(find.byType(OptionalStepBanner), findsNothing);
    });

    testWidgets('an optional step is badged and can be skipped', (tester) async {
      var skipped = 0;
      final section = lesson.sections.first;

      await tester.pumpWidget(_host(SectionHeading(section: section, onSkip: () => skipped++)));
      await tester.pumpAndSettle();

      expect(find.text('VERDIEPING'), findsOneWidget);
      expect(find.textContaining(section.title), findsOneWidget);

      await tester.tap(find.text('Overslaan'));
      await tester.pumpAndSettle();

      expect(skipped, 1);
    });

    testWidgets('the badge and the way past sit under the title, not over it', (tester) async {
      final section = lesson.sections.first;

      await tester.pumpWidget(_host(SectionHeading(section: section, onSkip: () {})));
      await tester.pumpAndSettle();

      // A badge above the title would ask the reader to take in a label for a
      // step they have not been told the name of yet, and would put every
      // optional step's title at a different height from every required one's.
      expect(
        tester.getTopLeft(find.byType(OptionalStepBanner)).dy,
        greaterThan(tester.getBottomLeft(find.textContaining(section.title)).dy - 1),
      );
    });

    testWidgets('the skip link is legible and underlined', (tester) async {
      // `link` rather than `primary`: the neutral accent is 1.2:1 on the page,
      // so it cannot carry text. The underline is what marks it as a link.
      await tester.pumpWidget(_host(SectionHeading(section: lesson.sections.first, onSkip: () {})));
      await tester.pumpAndSettle();

      final tokens = buildAppTheme().extensions.whereType<AppTheme>().first;
      final style = tester.widget<Text>(find.text('Overslaan')).style;

      expect(style?.color, tokens.colors.link);
      expect(style?.decoration, TextDecoration.underline);
    });
  });

  group('SubjectCard', () {
    testWidgets('an icon fills the tile in place of the label', (tester) async {
      await tester.pumpWidget(
        _host(const SubjectCard(label: 'P', icon: CourseIcon.snake, title: 'Python', meta: '0 / 3')),
      );
      await tester.pumpAndSettle();

      expect(tester.widget<DuotoneIcon>(find.byType(DuotoneIcon)).icon, CourseIcon.snake);
      expect(find.text('P'), findsNothing);
    });

    testWidgets('without one the tile keeps its initial', (tester) async {
      await tester.pumpWidget(
        _host(const SubjectCard(label: 'P', title: 'Python', meta: '0 / 3')),
      );
      await tester.pumpAndSettle();

      expect(find.text('P'), findsOneWidget);
      expect(find.byType(DuotoneIcon), findsNothing);
    });

    testWidgets('the tile is a window onto the page, never the accent', (tester) async {
      await tester.pumpWidget(
        _host(SubjectCard(label: 'P', title: 'Python', meta: '0 / 3', onTap: () {})),
      );
      await tester.pumpAndSettle();

      // An icon's outline is the accent itself in a dark scheme, so the tile
      // it stands on cannot be.
      final colors = buildAppTheme().colors;
      final tile =
          tester.widget<DecoratedBox>(
                find.ancestor(of: find.text('P'), matching: find.byType(DecoratedBox)).first,
              ).decoration
              as ShapeDecoration;
      expect(tile.color, colors.background);
      expect(tester.widget<Text>(find.text('P')).style?.color, colors.foreground);
    });

    testWidgets('a finished row is marked with a filled badge, not a bare tick', (tester) async {
      await tester.pumpWidget(
        _host(SubjectCard(label: '1', title: 'Invoer en uitvoer', meta: '0 / 3', finished: true, onTap: () {})),
      );
      await tester.pumpAndSettle();

      final tokens = buildAppTheme();
      final badge =
          tester
                  .widgetList<DecoratedBox>(
                    find.ancestor(of: find.byIcon(FLucideIcons.check), matching: find.byType(DecoratedBox)),
                  )
                  .first
                  .decoration
              as ShapeDecoration;

      // Filled with the completed colour, with the tick knocked out of it —
      // never white, which fails AA on the greens both presets use here.
      expect(badge.color, tokens.extensions.whereType<AppTheme>().first.colors.progressComplete);
      expect(
        tester.widget<Icon>(find.byIcon(FLucideIcons.check)).color,
        tokens.extensions.whereType<AppTheme>().first.colors.progressCompleteForeground,
      );

      // A lamp, so a circle rather than the squircle everything else is, and a
      // flat disc: an outline round it read as a second shape rather than as a
      // crisper edge.
      //
      // The exact numbers are [CompletedBadge]'s to tune, so nothing here pins
      // one: these hold the shape of the thing, not its settings.
      expect((badge.shape as CircleBorder).side.style, BorderStyle.none);

      // And it is lit by a stack of shadows, not one: a tight core, a halo and
      // a wide bloom, all centred. A single shadow reads as a ring at a small
      // blur and as nothing at a large one.
      final shadows = badge.shadows!;
      expect(shadows.length, greaterThan(1));
      expect(shadows.every((shadow) => shadow.offset == Offset.zero), isTrue);

      // Spreading and fading outward, which is what makes the falloff look
      // like light rather than like stacked rings.
      for (var layer = 1; layer < shadows.length; layer++) {
        expect(shadows[layer].blurRadius, greaterThan(shadows[layer - 1].blurRadius));
        expect(shadows[layer].color.a, lessThan(shadows[layer - 1].color.a));
      }
    });

    testWidgets('an unavailable tile keeps the page colour on its grey fill', (tester) async {
      await tester.pumpWidget(
        _host(const SubjectCard(label: '2', title: 'Condities', meta: 'binnenkort', onTap: null)),
      );
      await tester.pumpAndSettle();

      expect(tester.widget<Text>(find.text('2')).style?.color, buildAppTheme().colors.foreground);
    });

    group('pressed', () {
      final face = find.descendant(of: find.byType(SubjectCard), matching: find.byType(DecoratedBox)).first;

      Future<TestGesture> press(WidgetTester tester) async {
        await tester.pumpWidget(
          _host(SubjectCard(label: '1', title: 'Invoer en uitvoer', meta: '0 / 3', onTap: () {})),
        );
        await tester.pumpAndSettle();
        return tester.startGesture(tester.getCenter(find.byType(SubjectCard)));
      }

      testWidgets('starts sinking into its collar at once, and comes back up', (tester) async {
        final gesture = await press(tester);
        final rest = tester.getTopLeft(face);

        // Half of forui's own 100ms wait. A click is over within it, and the
        // card then never moved at all.
        await tester.pump(Duration.zero);
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.getTopLeft(face).dy, greaterThan(rest.dy));
        expect(tester.getTopLeft(face).dx, rest.dx);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(face), rest);
      });

      testWidgets('does not shrink', (tester) async {
        final gesture = await press(tester);

        // Part way into forui's press animation, where its scale would be
        // furthest from done.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(SubjectCard), isNot(paints..transform()));

        await gesture.up();
        await tester.pumpAndSettle();
      });
    });
  });

  group('LessonCompletePanel', () {
    Widget panel({
      int completedSteps = 3,
      VoidCallback? onNextLesson,
      Lesson? nextLesson,
      String? nextGroup,
      VoidCallback? onMoreConfetti,
    }) =>
        LessonCompletePanel(
      icon: CourseIcon.keyboard,
      title: 'Invoer en uitvoer',
      completedSteps: completedSteps,
      stepCount: 3,
      onNextLesson: onNextLesson,
      nextLesson: nextLesson,
      nextGroup: nextGroup,
      onMoreConfetti: onMoreConfetti,
      onBack: () {},
      backLabel: 'Vorige stap',
      backTip: '3. Laatste stap',
      onLeave: () {},
      leaveLabel: 'Terug naar Python',
    );

    const loops = Lesson(id: 'for', title: 'Herhalen met for', icon: CourseIcon.loop, sections: []);

    // The icon is a placeholder in the line's plain text, not a character.
    Finder line(String text) => find.byWidgetPredicate(
      (widget) => widget is RichText && widget.text.toPlainText(includePlaceholders: false) == text,
    );
    const week = 'Week 2 · Herhalen';

    testWidgets('names the lesson that comes next, after the group it is in', (tester) async {
      // "Volgende les" cannot say which one without growing as long as the
      // title, so the page says it above the button.
      await tester.pumpWidget(_host(panel(onNextLesson: () {}, nextLesson: loops, nextGroup: week)));
      await tester.pumpAndSettle();

      final next = line('Hierna: Week 2 · Herhalen › Herhalen met for');
      expect(next, findsOneWidget);
      // In front of its name, the icon its catalog tile carries.
      final icon = find.descendant(of: next, matching: find.byType(DuotoneIcon));
      expect(tester.widget<DuotoneIcon>(icon).icon, CourseIcon.loop);
    });

    testWidgets('a next lesson in no group is named on its own', (tester) async {
      await tester.pumpWidget(_host(panel(onNextLesson: () {}, nextLesson: loops)));
      await tester.pumpAndSettle();

      expect(line('Hierna: Herhalen met for'), findsOneWidget);
    });

    testWidgets('says nothing about a next lesson on the last one', (tester) async {
      await tester.pumpWidget(_host(panel()));
      await tester.pumpAndSettle();

      expect(find.textContaining('Hierna', findRichText: true), findsNothing);
    });

    testWidgets('only the way back needs a tip to say where it goes', (tester) async {
      await tester.pumpWidget(_host(panel(onNextLesson: () {}, nextLesson: loops, nextGroup: week)));
      await tester.pumpAndSettle();

      AppButton button(IconData icon) =>
          tester.widget(find.byWidgetPredicate((widget) => widget is AppButton && widget.icon == icon));

      expect(button(FLucideIcons.chevronLeft).tip, '3. Laatste stap');
      // The line above it names the lesson, and a tip would open over that line.
      expect(button(FLucideIcons.chevronRight).tip, isNull);
      // Its label already names the place.
      expect(button(FLucideIcons.list).tip, isNull);
    });

    testWidgets('offers more confetti, quietly', (tester) async {
      var presses = 0;
      await tester.pumpWidget(_host(panel(onMoreConfetti: () => presses++)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('🎉 Meer confetti'));
      await tester.pumpAndSettle();
      expect(presses, 1);
    });

    testWidgets('leaves the confetti button out for a reader who asked for less motion', (tester) async {
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: panel(onMoreConfetti: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('🎉 Meer confetti'), findsNothing);
    });

    testWidgets('a finished lesson is named as finished', (tester) async {
      await tester.pumpWidget(_host(panel()));
      await tester.pumpAndSettle();

      expect(find.text('Invoer en uitvoer afgerond!'), findsOneWidget);
      expect(find.text('3 van de 3 stappen gedaan.'), findsOneWidget);
    });

    testWidgets('a lesson left with a step unfinished does not claim to be', (tester) async {
      // A skipped "Verdieping" reaches the end page without completing the
      // lesson, and the page MUST NOT congratulate the student for it.
      await tester.pumpWidget(_host(panel(completedSteps: 2)));
      await tester.pumpAndSettle();

      expect(find.text('Einde van Invoer en uitvoer'), findsOneWidget);
      expect(find.text('2 van de 3 stappen gedaan.'), findsOneWidget);
    });

    testWidgets('the way forward carries the brand fill, whether or not there is a next lesson', (tester) async {
      final primary = buildAppTheme().colors.primary;
      ShapeDecoration decorationOf(String label) => tester
          .widget<DecoratedBox>(
            find.ancestor(of: find.text(label), matching: find.byType(DecoratedBox)).first,
          )
          .decoration as ShapeDecoration;

      await tester.pumpWidget(_host(panel(onNextLesson: () {})));
      await tester.pumpAndSettle();

      expect(decorationOf('Volgende les').color, primary);
      expect(decorationOf('Terug naar Python').color, isNot(primary));

      // The last lesson of a subject has nowhere else to go, so the catalog
      // becomes the way forward rather than the quiet option beside it.
      await tester.pumpWidget(_host(panel()));
      await tester.pumpAndSettle();

      expect(find.text('Volgende les'), findsNothing);
      expect(decorationOf('Terug naar Python').color, primary);
    });
  });

  group('ConfettiBurst', () {
    testWidgets('fires a cannon from either side', (tester) async {
      await tester.pumpWidget(_host(const SizedBox(width: 600, height: 400, child: ConfettiBurst())));
      await tester.pump();

      final cannons = tester.widgetList<Confetti>(find.byType(Confetti)).toList();
      expect(cannons, hasLength(2));
      expect(cannons.map((c) => c.options!.x), [0, 1]);
      // Aimed inward and upward — 90 is straight up.
      expect(cannons.map((c) => c.options!.angle), [60, 120]);
      expect(cannons.every((c) => c.options!.colors.contains(buildAppTheme().colors.primary)), isTrue);

      // Disposes the tickers the cannons started, which would otherwise still
      // be running when the test ends.
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('draws nothing at all for a reader who asked for less motion', (tester) async {
      // `prefers-reduced-motion: reduce` on the web, which the engine maps onto
      // MediaQuery's disableAnimations.
      await tester.pumpWidget(
        _host(
          // Inside the host, whose own MediaQuery would otherwise replace this
          // one wholesale rather than being amended by it.
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: const SizedBox(width: 600, height: 400, child: ConfettiBurst()),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(Confetti), findsNothing);
    });

    testWidgets('a small burst is one cannon, straight up from the middle', (tester) async {
      await tester.pumpWidget(_host(const SizedBox(width: 600, height: 400, child: ConfettiBurst.small())));
      await tester.pump();

      final cannons = tester.widgetList<Confetti>(find.byType(Confetti)).toList();
      expect(cannons, hasLength(1));
      expect(cannons.single.options!.x, 0.5);
      expect(cannons.single.options!.angle, 90);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    group('from a target', () {
      /// A 700 × 400 layer, the host's own width, with an 80 × 40 button at
      /// (100, 300) when [withButton].
      Widget layer(ConfettiBurst burst, {bool withButton = true, bool lessMotion = false}) => _host(
        SizedBox(
          height: 400,
          child: TourTargetScope(
            registry: TourTargetRegistry(),
            child: Stack(
              children: [
                if (withButton)
                  const Positioned(
                    left: 100,
                    top: 300,
                    width: 80,
                    height: 40,
                    child: TourTarget(id: 'run', child: SizedBox.expand()),
                  ),
                Positioned.fill(
                  // Inside the host, whose own MediaQuery would replace this one.
                  child: Builder(
                    builder: (context) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(disableAnimations: lessMotion),
                      child: burst,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      testWidgets('comes out of the middle of it', (tester) async {
        await tester.pumpWidget(layer(const ConfettiBurst.small(from: 'run')));
        // The first frame lays the layer out, the second aims from it.
        await tester.pump();
        await tester.pump();

        final cannon = tester.widget<Confetti>(find.byType(Confetti));
        expect(cannon.options!.x, closeTo(140 / 700, 1e-9));
        expect(cannon.options!.y, closeTo(320 / 400, 1e-9));
        expect(cannon.options!.angle, 90);

        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('comes from the bottom centre when it is not there', (tester) async {
        await tester.pumpWidget(layer(const ConfettiBurst.small(from: 'run'), withButton: false));
        await tester.pump();
        await tester.pump();

        final cannon = tester.widget<Confetti>(find.byType(Confetti));
        expect(cannon.options!.x, 0.5);
        expect(cannon.options!.y, 0.82);

        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('draws nothing for a reader who asked for less motion', (tester) async {
        await tester.pumpWidget(layer(const ConfettiBurst.small(from: 'run'), lessMotion: true));
        await tester.pump();
        await tester.pump();

        expect(find.byType(Confetti), findsNothing);
      });
    });
  });

  group('AppButton', () {
    testWidgets('an icon sits on the side it was given, not always the same one', (tester) async {
      Future<double> iconX(AppButtonIconSide side) async {
        await tester.pumpWidget(
          _host(
            Align(
              child: AppButton(
                icon: FLucideIcons.chevronRight,
                iconSide: side,
                onPress: () {},
                child: const Text('Volgende'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getCenter(find.byIcon(FLucideIcons.chevronRight)).dx;
      }

      final labelX = await iconX(AppButtonIconSide.trailing).then((x) async {
        final label = tester.getCenter(find.text('Volgende')).dx;
        expect(x, greaterThan(label), reason: 'a trailing chevron points out of the button');
        return label;
      });

      // Leading, so the glyph names the action rather than the destination.
      expect(await iconX(AppButtonIconSide.leading), lessThan(labelX));
    });

    testWidgets('an outlined button draws an edge around the page colour', (tester) async {
      await tester.pumpWidget(
        _host(
          Align(
            child: AppButton.icon(
              icon: FLucideIcons.chevronLeft,
              semanticsLabel: 'Vorige stap',
              onPress: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(of: find.byType(AppButton), matching: find.byType(DecoratedBox)).first,
                  )
                  .decoration
              as ShapeDecoration;
      final neutralButton = AppTheme.of(AppColorPreset.neutral).colors.neutralButton;
      final page = tester.element(find.byType(AppButton)).theme.colors.background;

      // The page's own colour, opaque so the collar under it cannot show
      // through. A fill of its own would make it the neutral tone.
      expect(decoration.color, page);
      // The colour the neutral tone is *filled* with, so the two read as the
      // same button with and without its fill.
      expect((decoration.shape as ContinuousRectangleBorder).side.color, neutralButton);
      // Its glyph too, which `theme_test` already holds to AA against both the
      // page and a card — so the tone needs no colour pair of its own.
      expect(tester.widget<Icon>(find.byIcon(FLucideIcons.chevronLeft)).color, neutralButton);
    });

    testWidgets('an icon-only button is named for a screen reader', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        _host(
          Align(
            child: AppButton.icon(
              icon: FLucideIcons.chevronLeft,
              semanticsLabel: 'Vorige stap',
              onPress: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // There is no text in it to fall back on, so without this the button is
      // announced as nothing at all.
      expect(find.bySemanticsLabel('Vorige stap'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a row gives an icon-only button the height of the labelled one beside it', (tester) async {
      await tester.pumpWidget(
        _host(
          Align(
            child: AppButtonRow(
              children: [
                AppButton.icon(
                  icon: FLucideIcons.chevronLeft,
                  semanticsLabel: 'Vorige stap',
                  onPress: () {},
                ),
                AppButton(onPress: () {}, child: const Text('Volgende')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Every button is the same height whatever is in it — the row no longer
      // equalises them, because a wrapping row cannot.
      final sizes = tester.widgetList<AppButton>(find.byType(AppButton)).map((b) => tester.getSize(find.byWidget(b)));
      expect(sizes.map((size) => size.height).toSet(), hasLength(1), reason: 'heights: $sizes');
    });

    testWidgets('a row wraps rather than overflowing when the buttons do not fit', (tester) async {
      await tester.pumpWidget(
        _host(
          // Aligned, so the box may actually be narrower than the host: a
          // SizedBox cannot shrink under a tight incoming constraint.
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              // Wide enough for any one of them, too narrow for all three —
              // the lesson's own case in the narrower of its two columns.
              width: 400,
              child: AppButtonRow(
              children: [
                  AppButton.icon(icon: FLucideIcons.chevronLeft, semanticsLabel: 'Vorige stap', onPress: () {}),
                  AppButton(onPress: () {}, child: const Text('Controleer code')),
                  AppButton(onPress: () {}, child: const Text('Volgende')),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // A Row reported an overflow here and painted the yellow bars over
      // whatever was last in it, which is what a lesson's third button did in
      // the narrower of the two columns.
      expect(tester.takeException(), isNull);

      final boxes = tester
          .widgetList<AppButton>(find.byType(AppButton))
          .map((button) => tester.getRect(find.byWidget(button)))
          .toList();

      expect(boxes.every((box) => box.width <= 400), isTrue, reason: 'boxes: $boxes');
      expect(boxes.map((box) => box.top).toSet().length, greaterThan(1), reason: 'it broke into lines');
      // The lines still agree with each other: every button is one height.
      expect(boxes.map((box) => box.height).toSet(), hasLength(1), reason: 'boxes: $boxes');
    });

    testWidgets('keeps its width when it starts working', (tester) async {
      await tester.pumpWidget(
        _host(Align(child: AppButton(onPress: () {}, child: const Text('Draai code & controleer')))),
      );
      await tester.pumpAndSettle();
      final idle = tester.getSize(find.byType(AppButton));

      await tester.pumpWidget(
        _host(
          Align(child: AppButton(busy: true, onPress: null, child: const Text('Draai code & controleer'))),
        ),
      );
      await tester.pump();

      expect(tester.getSize(find.byType(AppButton)), idle, reason: 'the button must not jump when pressed');
      expect(find.byType(FCircularProgress), findsOneWidget);
    });

    testWidgets('a measured wait fills the button and keeps its label', (tester) async {
      Future<Rect> fillAt(double progress) async {
        await tester.pumpWidget(
          _host(
            Align(
              child: AppButton(progress: progress, onPress: null, child: const Text('Naar het bordje schrijven')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getRect(find.descendant(of: find.byType(AppButton), matching: find.byType(ColoredBox)));
      }

      final quarter = await fillAt(0.25);
      final full = await fillAt(1);
      final button = tester.getRect(
        find.descendant(of: find.byType(AppButton), matching: find.byType(DecoratedBox)).first,
      );

      expect(quarter.width, lessThan(full.width));
      expect(quarter.left, moreOrLessEquals(button.left), reason: 'it grows from the leading edge');
      expect(full.width, moreOrLessEquals(button.width), reason: 'a finished bar is the whole button');

      // A measured wait says how much longer, so there is no reason to take the
      // words away as well.
      expect(find.byType(FCircularProgress), findsNothing);
      final label = tester.widget<Visibility>(
        find.descendant(of: find.byType(AppButton), matching: find.byType(Visibility)),
      );
      expect(label.visible, isTrue);
    });

    group('pressed', () {
      final face = find.descendant(of: find.byType(AppButton), matching: find.byType(DecoratedBox)).first;

      Future<TestGesture> press(WidgetTester tester) async {
        await tester.pumpWidget(_host(Align(child: AppButton(onPress: () {}, child: const Text('Volgende')))));
        await tester.pumpAndSettle();
        return tester.startGesture(tester.getCenter(find.byType(AppButton)));
      }

      testWidgets('sinks into its collar at once, and comes back up', (tester) async {
        final gesture = await press(tester);
        final rest = tester.getTopLeft(face);

        // No time may pass first: a click is over in less than forui's own
        // 100ms wait, and the button then never sank at all.
        await tester.pump(Duration.zero);
        expect(tester.getTopLeft(face).dy, greaterThan(rest.dy));
        expect(tester.getTopLeft(face).dx, rest.dx);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(face), rest);
      });

      testWidgets('does not shrink', (tester) async {
        final gesture = await press(tester);

        // Part way into forui's press animation, where its scale would be
        // furthest from done.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(AppButton), isNot(paints..transform()));

        await gesture.up();
        await tester.pumpAndSettle();
      });
    });
  });

  group('RunButton', () {
    Widget button({required bool running, VoidCallback? onRun, VoidCallback? onStop}) => _host(
      Align(
        child: RunButton(
          running: running,
          runLabel: 'Draai code & controleer',
          stopLabel: 'Stoppen',
          onRun: onRun ?? () {},
          onStop: onStop ?? () {},
        ),
      ),
    );

    testWidgets('keeps its size when the run becomes a stop', (tester) async {
      await tester.pumpWidget(button(running: false));
      await tester.pumpAndSettle();
      final idle = tester.getSize(find.byType(AppButton));

      await tester.pumpWidget(button(running: true));
      await tester.pump();

      // Both labels stay laid out, so the shorter one cannot shrink the button
      // out from under the pointer that just pressed it.
      expect(tester.getSize(find.byType(AppButton)), idle);
    });

    testWidgets('swaps the play mark for a stop, and the handler with it', (tester) async {
      var ran = 0;
      var stopped = 0;

      await tester.pumpWidget(button(running: false, onRun: () => ran++, onStop: () => stopped++));
      await tester.pumpAndSettle();
      expect(find.byIcon(FLucideIcons.play), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      await tester.pumpAndSettle();
      expect((ran, stopped), (1, 0));

      await tester.pumpWidget(button(running: true, onRun: () => ran++, onStop: () => stopped++));
      await tester.pumpAndSettle();
      expect(find.byIcon(FLucideIcons.square), findsOneWidget);
      expect(find.byIcon(FLucideIcons.play), findsNothing, reason: 'a running program cannot be started');
      await tester.tap(find.byType(AppButton));
      await tester.pumpAndSettle();
      expect((ran, stopped), (1, 1));
    });

    testWidgets('is named for a screen reader by the label that is showing', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(button(running: true));
      await tester.pumpAndSettle();

      // The run label is still laid out to hold the width open, but only one of
      // the two may be read out.
      expect(find.bySemanticsLabel('Stoppen'), findsOneWidget);
      expect(find.bySemanticsLabel('Draai code & controleer'), findsNothing);

      handle.dispose();
    });
  });

  group('CodeSample', () {
    Widget sample({String source = 'print("hoi")\nprint(42)\n', bool copyable = true}) => Builder(
      builder: (context) {
        final tokens = context.appTheme;

        return CodeSample(
          source: source,
          language: 'python',
          copyable: copyable,
          style: tokens.text.code.copyWith(color: tokens.colors.codeForeground),
          labelStyle: tokens.text.codeSmall.copyWith(color: tokens.colors.codeMuted),
          surface: tokens.colors.codeBackground,
        );
      },
    );

    /// Drags the mouse from the first character of [code] to its last.
    Future<void> dragAcross(WidgetTester tester, Finder code) async {
      final box = tester.getRect(code);
      final mouse = await tester.startGesture(box.centerLeft + const Offset(1, 0), kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(box.center);
      await tester.pump();
      await mouse.moveTo(box.centerRight - const Offset(1, 0));
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
    }

    testWidgets('the button copies the whole sample, and a tick says so for a moment', (tester) async {
      final held = _clipboard(tester);
      await tester.pumpWidget(_host(sample()));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Kopiëren'));
      await tester.pumpAndSettle();

      // What is shown, so without the newline the block ends on.
      expect(held(), 'print("hoi")\nprint(42)');
      expect(find.byIcon(FLucideIcons.check), findsOneWidget);
      expect(find.byIcon(FLucideIcons.copy), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      expect(find.byIcon(FLucideIcons.copy), findsOneWidget);
      expect(find.byIcon(FLucideIcons.check), findsNothing);
    });

    testWidgets('a clipboard that refuses is not confirmed', (tester) async {
      _clipboard(tester, refuse: true);
      await tester.pumpWidget(_host(sample()));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Kopiëren'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byIcon(FLucideIcons.check), findsNothing);
    });

    testWidgets('a sample that may not be copied yet hides the button and keeps its place', (tester) async {
      await tester.pumpWidget(_host(sample(copyable: false)));
      await tester.pumpAndSettle();

      final label = tester.getRect(find.text('Python'));
      final height = tester.getSize(find.byType(CodeSample)).height;
      expect(find.bySemanticsLabel('Kopiëren'), findsNothing);
      expect(
        Focus.of(tester.element(find.byIcon(FLucideIcons.copy))).canRequestFocus,
        isFalse,
        reason: 'a hidden button takes no Tab',
      );

      await tester.pumpWidget(_host(sample()));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Kopiëren'), findsOneWidget);
      expect(tester.getRect(find.text('Python')), label, reason: 'nothing moves when the button arrives');
      expect(tester.getSize(find.byType(CodeSample)).height, height);
    });

    testWidgets('code is selected with the pointer, and the selection is copied', (tester) async {
      final held = _clipboard(tester);
      await tester.pumpWidget(_hostWithOverlay(sample(source: 'print(42)')));
      await tester.pumpAndSettle();

      final code = find.textContaining('print');
      await dragAcross(tester, code);
      Actions.invoke(tester.element(code), CopySelectionTextIntent.copy);
      await tester.pump();

      expect(held(), 'print(42)');
    });

    testWidgets('a sample that may not be copied yet cannot be selected either', (tester) async {
      final held = _clipboard(tester);
      await tester.pumpWidget(_hostWithOverlay(sample(source: 'print(42)', copyable: false)));
      await tester.pumpAndSettle();

      final code = find.textContaining('print');
      await dragAcross(tester, code);
      Actions.invoke(tester.element(code), CopySelectionTextIntent.copy);
      await tester.pump();

      expect(held(), isNull);
    });

    testWidgets('the code takes the keyboard on a press, and no Tab', (tester) async {
      // What the app shell gives a screen and `_host` does not: the traversal
      // `WidgetsApp` binds to Tab, and a focused scope for it to start from.
      await tester.pumpWidget(
        Shortcuts(
          shortcuts: WidgetsApp.defaultShortcuts,
          child: Actions(
            actions: WidgetsApp.defaultActions,
            child: FocusScope(autofocus: true, child: _hostWithOverlay(sample())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final code = tester.widget<SelectableRegion>(find.byType(SelectableRegion)).focusNode!;
      final seen = <FocusNode?>{};
      for (var press = 0; press < 3; press++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        seen.add(FocusManager.instance.primaryFocus);
      }
      expect(
        Focus.of(tester.element(find.byIcon(FLucideIcons.copy))).hasPrimaryFocus,
        isTrue,
        reason: 'the copy button is the one stop in a sample',
      );
      expect(seen, isNot(contains(code)));

      await tester.tapAt(tester.getCenter(find.textContaining('print')), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(code.hasFocus, isTrue, reason: 'or the copy shortcut would reach nothing');
    });
  });

  group('a read-only code block', () {
    /// The page, the card, and nothing else down the middle of the block.
    ///
    /// `MarkdownBody` merges the app's style sheet onto a **Material** one, and
    /// merge keeps the fallback wherever the app leaves a null. That fallback is
    /// built from a default light `ThemeData` — there is no Material ancestor —
    /// so an unset slot paints a fixed light colour that never follows the app's
    /// theme. On the dark page it read as a white halo around the code card.
    Future<Set<int>> colours(WidgetTester tester, Brightness brightness) async {
      final key = GlobalKey();
      final theme = buildAppTheme(brightness: brightness);

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: FTheme(
            data: theme,
            child: Localizations(
              locale: const Locale('nl'),
              delegates: AppLocalizations.localizationsDelegates,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: MediaQuery(
                  data: const MediaQueryData(size: Size(700, 400)),
                  child: ColoredBox(
                    color: theme.colors.background,
                    child: const Padding(
                      padding: EdgeInsets.all(30),
                      child: LessonProse(markdown: 'Tekst.\n\n```python\nprint("hoi")\n```\n\nNa.'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      late final ui.Image image;
      await tester.runAsync(() async => image = await boundary.toImage());
      final data = (await tester.runAsync(() => image.toByteData()))!;

      // A column down the middle, which crosses the page, the gap above the
      // card, the card itself and the gap below it.
      final seen = <int>{};
      for (var y = 0; y < image.height; y++) {
        final i = (y * image.width + (image.width ~/ 2)) * 4;
        seen.add((data.getUint8(i) << 16) | (data.getUint8(i + 1) << 8) | data.getUint8(i + 2));
      }
      return seen;
    }

    for (final brightness in Brightness.values) {
      testWidgets('sits straight on the ${brightness.name} page, with no Material surface behind it', (tester) async {
        final theme = buildAppTheme(brightness: brightness);
        final seen = await colours(tester, brightness);

        expect(seen, contains(_rgb(theme.colors.background)), reason: 'the page should reach the block');
        expect(seen, contains(_rgb(theme.appTheme.colors.codeBackground)), reason: 'the card should be drawn');
        // Material 3's default light surface. Nothing in this app may paint it.
        expect(seen, isNot(contains(0xFEF7FF)));

        final hex = seen.map((c) => c.toRadixString(16).padLeft(6, '0')).toList();
        expect(seen.length, 2, reason: 'only the page and the card should be painted here, found $hex');
      });
    }
  });

  group('StepTransition', () {
    /// A step, keyed the way the lesson screen keys one: by its index.
    Widget step(int index) =>
        KeyedSubtree(key: ValueKey('step$index'), child: SizedBox.expand(child: Text('stap $index')));

    Widget host(Widget child, {bool motion = true}) => _host(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: !motion),
          child: SizedBox(height: 300, child: child),
        ),
      ),
    );

    /// Where a step sits once it has arrived.
    Future<double> settled(WidgetTester tester) async {
      await tester.pumpAndSettle();
      return tester.getTopLeft(find.byKey(const ValueKey('step0'))).dx;
    }

    testWidgets('going on, the step leaving goes left and the one arriving comes from the right', (tester) async {
      await tester.pumpWidget(host(StepTransition(forward: true, child: step(0))));
      final rest = await settled(tester);

      await tester.pumpWidget(host(StepTransition(forward: true, child: step(1))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Both are on screen at once, travelling the same way: the one being read
      // is pushed off the way the reader came from.
      expect(tester.getTopLeft(find.byKey(const ValueKey('step0'))).dx, lessThan(rest));
      expect(tester.getTopLeft(find.byKey(const ValueKey('step1'))).dx, greaterThan(rest));

      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('step0')), findsNothing);
      expect(tester.getTopLeft(find.byKey(const ValueKey('step1'))).dx, rest);
    });

    testWidgets('going back, both travel the other way', (tester) async {
      await tester.pumpWidget(host(StepTransition(forward: true, child: step(1))));
      await tester.pumpAndSettle();
      final rest = tester.getTopLeft(find.byKey(const ValueKey('step1'))).dx;

      // The direction of the *move*, which is why it is read off the view model
      // rather than worked out from the two steps here.
      await tester.pumpWidget(host(StepTransition(forward: false, child: step(0))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.getTopLeft(find.byKey(const ValueKey('step1'))).dx, greaterThan(rest));
      expect(tester.getTopLeft(find.byKey(const ValueKey('step0'))).dx, lessThan(rest));
    });

    testWidgets('a reader who asked for less motion gets the next step and no travel', (tester) async {
      await tester.pumpWidget(host(StepTransition(forward: true, child: step(0)), motion: false));
      final rest = await settled(tester);

      await tester.pumpWidget(host(StepTransition(forward: true, child: step(1)), motion: false));
      await tester.pump();

      expect(find.byKey(const ValueKey('step0')), findsNothing);
      expect(tester.getTopLeft(find.byKey(const ValueKey('step1'))).dx, rest);
    });
  });

  group('ScrollToOnArrival', () {
    const result = ValueKey('result');

    /// A page taller than the window, whose result starts below the fold.
    /// [after] is what the page still has under the result.
    Widget page({Object? token, double after = 900, bool motion = true}) => _host(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: !motion),
          child: Column(
            children: [
              const SizedBox(height: 900),
              if (token != null) ScrollToOnArrival(token: token, child: const SizedBox(key: result, height: 200)),
              SizedBox(height: after),
            ],
          ),
        ),
      ),
    );

    ScrollPosition position(WidgetTester tester) => tester.state<ScrollableState>(find.byType(Scrollable)).position;

    testWidgets('a result that arrives travels up to just under the bar', (tester) async {
      await tester.pumpWidget(page());
      await tester.pumpWidget(page(token: Object()));
      // The scroll starts after the frame that laid the result out, and its
      // clock starts on the frame after that.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(position(tester).pixels, greaterThan(0));
      expect(tester.getTopLeft(find.byKey(result)).dy, greaterThan(ScrollToOnArrival.clearance), reason: 'on its way');

      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(result)).dy, ScrollToOnArrival.clearance);
    });

    testWidgets('the next result scrolls again, and a rebuild of the same one does not', (tester) async {
      final first = Object();
      await tester.pumpWidget(page(token: first));
      await tester.pumpAndSettle();

      position(tester).jumpTo(0);
      await tester.pumpWidget(page(token: first));
      await tester.pumpAndSettle();
      expect(position(tester).pixels, 0, reason: 'the reader scrolled away, and nothing new arrived');

      await tester.pumpWidget(page(token: Object()));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(result)).dy, ScrollToOnArrival.clearance);
    });

    testWidgets('a page with little under the result stops at its end', (tester) async {
      await tester.pumpWidget(page(after: 50));
      await tester.pumpWidget(page(token: Object(), after: 50));
      await tester.pumpAndSettle();

      expect(position(tester).pixels, position(tester).maxScrollExtent);
      expect(tester.getTopLeft(find.byKey(result)).dy, greaterThan(ScrollToOnArrival.clearance));
    });

    testWidgets('a reader who asked for less motion is taken there in one step', (tester) async {
      await tester.pumpWidget(page(motion: false));
      await tester.pumpWidget(page(token: Object(), motion: false));
      await tester.pump();

      expect(tester.getTopLeft(find.byKey(result)).dy, ScrollToOnArrival.clearance);
    });

    testWidgets('a page that opens with its result already on it opens at its top', (tester) async {
      // A step come back to, such as a board that was solved before leaving.
      await tester.pumpWidget(page(token: Object()));
      await tester.pumpAndSettle();

      expect(position(tester).pixels, 0);
    });
  });

  group('bankOrder', () {
    test('deals every line once', () {
      expect(bankOrder('order-countdown', 5), unorderedEquals([0, 1, 2, 3, 4]));
    });

    test('the same section deals the same board', () {
      // The board is rebuilt on every move; a fresh shuffle each time would
      // move the lines under the reader's hand mid-puzzle.
      expect(bankOrder('order-countdown', 6), bankOrder('order-countdown', 6));
    });

    test('never comes back in the author\'s own order, which is the answer', () {
      // Brute-forced over many seeds rather than one: the guard only fires on
      // the deals that would have landed sorted, and a single seed is unlikely
      // to be one of them.
      for (var count = 2; count <= 8; count++) {
        for (var seed = 0; seed < 200; seed++) {
          expect(
            bankOrder('seed-$seed', count),
            isNot([for (var index = 0; index < count; index++) index]),
            reason: 'seed-$seed at $count lines',
          );
        }
      }
    });
  });

  group('LineOrderingBoard', () {
    const pool = ['for count in range(3, 0, -1):', '    print(count)', 'print("Go!")'];

    /// [_host] plus an [Overlay], which is where a [Draggable] puts the tile it
    /// is carrying. The app has one above the router; a bare widget test does
    /// not, and starting a drag without one throws.
    Widget board({
      List<int> arranged = const [],
      void Function(int, int)? onPlace,
      void Function(int, int)? onMove,
      void Function(int)? onRemove,
    }) => _host(
      Overlay(
        initialEntries: [
          OverlayEntry(
            // The host's scroll view leaves the height unbounded, so the entry
            // is what sizes the overlay.
            canSizeOverlay: true,
            builder: (context) => LineOrderingBoard(
              seed: 'order-countdown',
              pool: pool,
              arranged: arranged,
              onPlace: onPlace ?? (_, _) {},
              onRemove: onRemove ?? (_) {},
              onMove: onMove ?? (_, _) {},
            ),
          ),
        ],
      ),
    );

    /// Every custom semantics action label anywhere in the tree.
    ///
    /// Walked rather than looked up on one node: a custom action sits on the
    /// tile's own `Semantics`, which is not the node the line's text makes.
    Set<String> customActions(WidgetTester tester) {
      final labels = <String>{};

      void visit(SemanticsNode node) {
        for (final id in node.getSemanticsData().customSemanticsActionIds ?? const <int>[]) {
          final action = CustomSemanticsAction.getAction(id);
          if (action?.label case final String label) labels.add(label);
        }
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      // Walked over every pipeline owner: the root one holds no semantics of
      // its own, they live on the child owner the render view brings.
      void visitOwner(PipelineOwner owner) {
        if (owner.semanticsOwner?.rootSemanticsNode case final SemanticsNode root) visit(root);
        owner.visitChildren(visitOwner);
      }

      visitOwner(tester.binding.rootPipelineOwner);
      return labels;
    }

    testWidgets('every line is on the board, once', (tester) async {
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();

      for (final line in pool) {
        expect(find.text(line), findsOneWidget, reason: line);
      }
      expect(find.text('Sleep hier een regel naartoe, of tik er een aan.'), findsOneWidget);
    });

    testWidgets('the empty program says tap to a finger', (tester) async {
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();

      expect(find.text('Sleep hier een regel naartoe, of tik er een aan.'), findsOneWidget);
    }, variant: TargetPlatformVariant.mobile());

    testWidgets('and click to a mouse', (tester) async {
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();

      expect(find.text('Sleep hier een regel naartoe, of klik er een aan.'), findsOneWidget);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('a placed line leaves the available ones and is not drawn twice', (tester) async {
      await tester.pumpWidget(board(arranged: const [2]));
      await tester.pumpAndSettle();

      expect(find.text('print("Go!")'), findsOneWidget);
      expect(find.text('Sleep hier een regel naartoe, of tik er een aan.'), findsNothing);
    });

    testWidgets('tapping an available line appends it', (tester) async {
      final placed = <(int, int)>[];
      await tester.pumpWidget(board(arranged: const [0], onPlace: (line, at) => placed.add((line, at))));
      await tester.pumpAndSettle();

      await tester.tap(find.text('    print(count)'));
      await tester.pumpAndSettle();

      // The line's index in the pool, and the end of the program as it stands.
      expect(placed, [(1, 1)]);
    });

    testWidgets('a line dropped between two others lands in that gap', (tester) async {
      final moves = <(int, int)>[];
      await tester.pumpWidget(
        board(arranged: const [0, 1, 2], onMove: (from, to) => moves.add((from, to))),
      );
      await tester.pumpAndSettle();

      // The zones in tree order: the bank's own target, then one above each
      // placed line and one below the last. Index 1 is the gap above the first
      // line, which is what "the top of the program" means.
      final zones = find.byType(DragTarget<DraggedLine>);
      // Its centre while it is still closed. A zone grows downward from a
      // fixed top once the line is over it, so a point in the closed strip
      // stays inside the open one — and the margin around it is not hit-tested,
      // which a point measured off the top edge would land in.
      final gap = tester.getCenter(zones.at(1));

      final gesture = await tester.startGesture(tester.getCenter(find.text('print("Go!")')));
      // Held before it moves: the board asks for that so a finger scrolling the
      // page does not take the line with it.
      await tester.pump(LineOrderingBoard.dragDelay + const Duration(milliseconds: 50));
      await gesture.moveTo(gap);
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(moves, [(2, 0)], reason: 'both positions are counted before the move');
    });

    testWidgets('a line dropped back on the available ones is put back', (tester) async {
      final removed = <int>[];
      await tester.pumpWidget(board(arranged: const [0, 1], onRemove: removed.add));
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(tester.getCenter(find.text(pool[1])));
      await tester.pump(LineOrderingBoard.dragDelay + const Duration(milliseconds: 50));
      await gesture.moveTo(tester.getCenter(find.text(pool[2])));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(removed, [1]);
    });

    testWidgets('the line being carried keeps the width of the row it came from', (tester) async {
      // A `feedback` is mounted in the Overlay under loose constraints, so
      // without a width handed to it the line shrinks to a stub around its own
      // text the moment it is picked up.
      await tester.pumpWidget(board(arranged: const [0]));
      await tester.pumpAndSettle();

      // Measured before the drag: once it starts the line is on the board twice,
      // as the ghost it left behind and as the tile in flight.
      final start = tester.getCenter(find.text(pool[1]));

      final gesture = await tester.startGesture(start);
      await tester.pump(LineOrderingBoard.dragDelay + const Duration(milliseconds: 50));
      await gesture.moveTo(start - const Offset(0, 30));
      await tester.pump();

      expect(
        tester.getSize(find.byKey(LineOrderingBoard.draggedLineKey)).width,
        tester.getSize(find.byType(LineOrderingBoard)).width,
      );

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a placed line keeps the two moves a drag cannot reach', (tester) async {
      // Dragging is a pointer gesture and reaches no keyboard and no screen
      // reader. These actions are what the two arrow buttons used to be.
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(board(arranged: const [0, 1]));
      await tester.pumpAndSettle();

      expect(customActions(tester), containsAll(['Regel omhoog', 'Regel omlaag']));

      // Disposed here rather than in a tearDown, which runs after the test
      // framework has already checked for leaked handles.
      handle.dispose();
    });

    testWidgets('the ends have nothing to move past, so they offer no such action', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(board(arranged: const [0]));
      await tester.pumpAndSettle();

      expect(customActions(tester), isEmpty);
      handle.dispose();
    });

    testWidgets('the arrow buttons are gone, and only the way back remains', (tester) async {
      await tester.pumpWidget(board(arranged: const [0, 1]));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Regel omhoog'), findsNothing);
      expect(find.bySemanticsLabel('Regel omlaag'), findsNothing);
      expect(find.bySemanticsLabel('Regel terugleggen'), findsNWidgets(2));
    });
  });

  group('matchesPrediction', () {
    test('a prediction that says the same thing matches', () {
      expect(matchesPrediction('Hallo\n42', 'Hallo\n42\n'), isTrue);
    });

    test('the newline print leaves behind is not a mistake', () {
      // Every print() ends its line, and no student can deliberately type a
      // trailing newline into a box. Nor can they see the trailing spaces a
      // keyboard leaves.
      expect(matchesPrediction('Hallo', 'Hallo\n'), isTrue);
      expect(matchesPrediction('Hallo  \n\n', 'Hallo\n'), isTrue);
      expect(matchesPrediction('\nHallo\n', 'Hallo\n'), isTrue);
    });

    test('everything else counts, because that is the exercise', () {
      // The space print() puts between two arguments is the whole point of the
      // step that ships; quotes and case are what the lesson before it taught.
      expect(matchesPrediction('Hallo42', 'Hallo 42\n'), isFalse);
      expect(matchesPrediction('hallo', 'Hallo\n'), isFalse);
      expect(matchesPrediction('"42"', '42\n'), isFalse);
      // A line short is a different answer, not a near miss.
      expect(matchesPrediction('Hallo', 'Hallo\n42\n'), isFalse);
    });

    test('a blank line *inside* the output is kept', () {
      expect(matchesPrediction('a\n\nb', 'a\n\nb\n'), isTrue);
      expect(matchesPrediction('a\nb', 'a\n\nb\n'), isFalse);
    });
  });

  group('PredictionVerdict', () {
    Widget verdict({required String prediction, required String output, String? explanation}) => _host(
      PredictionVerdict(
        result: AttemptResult(passed: true, output: output),
        prediction: prediction,
        explanation: explanation,
      ),
    );

    testWidgets('a right prediction is said once, not printed twice', (tester) async {
      await tester.pumpWidget(verdict(prediction: 'Hallo', output: 'Hallo\n'));
      await tester.pumpAndSettle();

      expect(find.text('Goed voorspeld!'), findsOneWidget);
      // Right, the two cards would hold the same text and the second would read
      // as a second answer.
      expect(find.text('Hallo'), findsOneWidget);
      expect(find.text('JOUW VOORSPELLING'), findsNothing);
    });

    testWidgets('a wrong prediction shows both, to be compared', (tester) async {
      await tester.pumpWidget(verdict(prediction: 'Hallo42', output: 'Hallo 42\n'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Net niet'), findsOneWidget);
      expect(find.text('JOUW VOORSPELLING'), findsOneWidget);
      expect(find.text('Hallo42'), findsOneWidget);
      expect(find.text('Hallo 42'), findsOneWidget);
    });

    testWidgets('the explanation is shown to everyone, right or wrong', (tester) async {
      // Feedback is what makes a practice test beat re-reading, and a student
      // who guessed right has learned no more about *why* than one who did not.
      for (final prediction in ['Hallo', 'iets anders']) {
        await tester.pumpWidget(
          verdict(prediction: prediction, output: 'Hallo\n', explanation: 'Omdat print het zo doet.'),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Omdat print het zo doet.'), findsOneWidget, reason: prediction);
      }
    });

    testWidgets('a broken program is not the student getting it wrong', (tester) async {
      // The lesson's own program failed, or there is no runtime to run it on.
      // Either way it is said the way every other step says it.
      await tester.pumpWidget(
        _host(
          const PredictionVerdict(
            result: AttemptResult(passed: false, output: '', programError: 'NameError: name "x" is not defined'),
            prediction: 'Hallo',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('NameError'), findsOneWidget);
      expect(find.text('Goed voorspeld!'), findsNothing);
      expect(find.textContaining('Net niet'), findsNothing);
    });
  });

  group('boardOrder', () {
    test('deals both halves of every pair, into one pool', () {
      final tiles = boardOrder('printing-pairs', 4);

      expect(tiles, hasLength(8));
      expect(
        tiles,
        unorderedEquals([
          for (var pair = 0; pair < 4; pair++) ...[(pair: pair, cue: true), (pair: pair, cue: false)],
        ]),
      );
    });

    test('the same section deals the same board', () {
      // The board is rebuilt on every pick, hover and resize; a fresh shuffle
      // each time would move the tiles under the reader's hand.
      expect(boardOrder('printing-pairs', 6), boardOrder('printing-pairs', 6));
    });

    test('never comes back in the order the lesson wrote it', () {
      // Which would stand every pair side by side, in the file's own order.
      for (var count = 2; count <= 8; count++) {
        for (final seed in ['a', 'printing-pairs', 'zzz', 'een-twee-drie', '']) {
          final written = [
            for (var pair = 0; pair < count; pair++) ...[(pair: pair, cue: true), (pair: pair, cue: false)],
          ];

          expect(boardOrder(seed, count), isNot(written), reason: '$seed x $count');
        }
      }
    });

    test('does not keep the cues away from the answers', () {
      // One pool is the point: a board split into a block of each tells the
      // student which half of a pair a tile is before they have read it.
      final halves = boardOrder('printing-pairs', 4).map((tile) => tile.cue).toList();

      expect(halves.sublist(0, 4), isNot(everyElement(isTrue)));
    });
  });

  group('PairMatchBoard.tileSizeFor', () {
    test('puts every tile in one row while they fit', () {
      // (700 - 3 gaps) / 4.
      expect(PairMatchBoard.tileSizeFor(700, 4), closeTo(166, 0.5));
    });

    test('takes tiles off the row rather than letting one go under the minimum', () {
      final side = PairMatchBoard.tileSizeFor(700, 8);

      expect(side, greaterThanOrEqualTo(PairMatchBoard.minTileSize));
      // All eight across would be 77 each; four fit at 166, so the block wraps.
      expect(side, closeTo(166, 0.5));
    });

    test('width left over once every tile is placed stops at the cap', () {
      expect(PairMatchBoard.tileSizeFor(2000, 4), PairMatchBoard.maxTileSize);
    });

    test('a board narrower than two tiles draws one per row', () {
      expect(PairMatchBoard.tileSizeFor(260, 4), PairMatchBoard.maxTileSize);
    });
  });

  group('PairMatchBoard', () {
    const pairs = [
      LessonPair(cue: 'kat', answer: 'cat'),
      LessonPair(cue: 'hond', answer: 'dog'),
      LessonPair(cue: 'vis', answer: 'fish'),
    ];

    Widget board({
      Set<int> matched = const {},
      Set<PairHalf> picked = const {},
      ValueChanged<PairHalf>? onPick,
    }) => _host(
      PairMatchBoard(
        seed: 'printing-pairs',
        pairs: pairs,
        matched: matched,
        picked: picked,
        onPick: onPick ?? (_) {},
      ),
    );

    /// What every tile on the board is filled with. The widget's own target
    /// value, not the frame it is currently animating through.
    List<Color> fills(WidgetTester tester) => tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .map((tile) => (tile.decoration! as ShapeDecoration).color!)
        .toList();

    /// A board of squares is taller than the test surface, so a tile has to be
    /// scrolled to before it can be tapped.
    Future<void> press(WidgetTester tester, String half) async {
      await tester.ensureVisible(find.textContaining(half));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(half), warnIfMissed: false);
      await tester.pumpAndSettle();
    }

    testWidgets('draws a tile for every half', (tester) async {
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();

      expect(fills(tester), hasLength(pairs.length * 2));
      for (final pair in pairs) {
        expect(find.textContaining(pair.cue), findsOneWidget);
        expect(find.textContaining(pair.answer), findsOneWidget);
      }
    });

    testWidgets('every tile is a square, and none larger than the cap', (tester) async {
      await tester.pumpWidget(board());
      await tester.pumpAndSettle();

      final sizes = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((tile) => tester.getSize(find.byWidget(tile)))
          .toList();

      expect(sizes, hasLength(pairs.length * 2));
      expect(sizes, everyElement(predicate<Size>((size) => size.width == size.height, 'is square')));
      // Six tiles across the 700 the host gives it would be 107 each, under the
      // minimum, so the board wraps to four.
      expect(sizes.first.width, closeTo(PairMatchBoard.tileSizeFor(700, 6), 0.5));
    });

    testWidgets('a tap names the tile it landed on, half and all', (tester) async {
      final picks = <PairHalf>[];

      await tester.pumpWidget(board(onPick: picks.add));
      await tester.pumpAndSettle();

      await press(tester, 'hond');
      await press(tester, 'dog');

      // Where a tile stands is the deal's business; what it reports is which
      // half of which pair it is.
      expect(picks, [(pair: 1, cue: true), (pair: 1, cue: false)]);
    });

    testWidgets('a matched tile is done and no longer answers a tap', (tester) async {
      final picks = <PairHalf>[];

      await tester.pumpWidget(board(matched: const {0}, onPick: picks.add));
      await tester.pumpAndSettle();

      await press(tester, 'kat');

      expect(picks, isEmpty);
    });

    testWidgets('a matched pair is drawn as done, both halves of it', (tester) async {
      final tokens = buildAppTheme().appTheme;

      await tester.pumpWidget(board(matched: const {2}));
      await tester.pumpAndSettle();

      expect(fills(tester).where((fill) => fill == tokens.colors.successSurface), hasLength(2));
    });

    testWidgets('a wrong pick shows on both of its tiles and on no others', (tester) async {
      final tokens = buildAppTheme().appTheme;

      await tester.pumpWidget(board(picked: const {(pair: 0, cue: true), (pair: 1, cue: false)}));
      await tester.pumpAndSettle();

      expect(fills(tester).where((fill) => fill == tokens.colors.warningSurface), hasLength(2));
    });

    testWidgets('a pick on its own is not wrong yet', (tester) async {
      final tokens = buildAppTheme().appTheme;

      await tester.pumpWidget(board(picked: const {(pair: 0, cue: true)}));
      await tester.pumpAndSettle();

      expect(fills(tester).where((fill) => fill == tokens.colors.warningSurface), isEmpty);
    });

    testWidgets('the board only says so once every pair is together', (tester) async {
      await tester.pumpWidget(board(matched: const {0, 1}));
      await tester.pumpAndSettle();

      expect(find.text('Goed!'), findsNothing);

      await tester.pumpWidget(board(matched: const {0, 1, 2}));
      await tester.pumpAndSettle();

      expect(find.text('Goed!'), findsOneWidget);
    });

    /// The board with a step's prose above it and its buttons below, so that
    /// what it says once solved starts under the 600 high test surface.
    Widget lowBoard(Set<int> matched) => _host(
      Column(
        children: [
          const SizedBox(height: 500),
          PairMatchBoard(seed: 'printing-pairs', pairs: pairs, matched: matched, picked: const {}, onPick: (_) {}),
          const SizedBox(height: 400),
        ],
      ),
    );

    testWidgets('the last pair brings what the board says into view', (tester) async {
      await tester.pumpWidget(lowBoard(const {0, 1}));
      await tester.pumpAndSettle();

      await tester.pumpWidget(lowBoard(const {0, 1, 2}));
      await tester.pumpAndSettle();

      expect(tester.getRect(find.text('Goed!')).bottom, lessThan(600));
    });

    testWidgets('a board that is solved when its step opens stays at its top', (tester) async {
      await tester.pumpWidget(lowBoard(const {0, 1, 2}));
      await tester.pumpAndSettle();

      expect(tester.getRect(find.text('Goed!')).top, greaterThan(600));
    });
  });
}

int _rgb(Color color) =>
    ((color.r * 255).round() << 16) | ((color.g * 255).round() << 8) | (color.b * 255).round();

extension on FThemeData {

  /// The app's own tokens, without needing a `BuildContext`.
  AppTheme get appTheme => extensions.whereType<AppTheme>().first;

}
