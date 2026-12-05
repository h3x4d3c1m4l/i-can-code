import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/app_info.dart';
import 'package:i_can_code/services/changelog/changelog.dart';
import 'package:i_can_code/services/changelog/update_notice.dart';
import 'package:i_can_code/services/color_vision_controller.dart';
import 'package:i_can_code/services/error_reporting.dart';
import 'package:i_can_code/services/feature_toggles.dart';
import 'package:i_can_code/services/lessons/course.dart';
import 'package:i_can_code/services/mobile_browser_warning.dart';
import 'package:i_can_code/services/tour_store.dart';
import 'package:i_can_code/theme/app_theme.dart';
import 'package:i_can_code/views/components/app_button.dart';
import 'package:i_can_code/views/components/app_dialog.dart';
import 'package:i_can_code/views/components/scroll_card.dart';

/// Developer tools behind Alt+B, in release builds as well, so a simulation can
/// be shown on the deployed site. The app is open source, so the key hides
/// nothing. The cog offers the same menu in debug builds only.
///
/// A handler on [HardwareKeyboard] rather than `Shortcuts`: those only hear a
/// key while the focus is somewhere below them, and on a freshly opened page
/// nothing has the focus at all. It matches the *physical* B, because Option+B
/// on a Mac types "∫" and reports that as its logical key.
///
/// MUST sit below a [Navigator], which the dialog is pushed onto.
class DebugMenu extends StatefulWidget {

  final Widget child;

  const DebugMenu({required this.child, super.key});

  /// Opens the menu from below it, as Alt+B does. Null below no [DebugMenu].
  static VoidCallback? opener(BuildContext context) {
    final state = context.findAncestorStateOfType<_DebugMenuState>();
    return state == null ? null : () => unawaited(state._show());
  }

  @override
  State<DebugMenu> createState() => _DebugMenuState();

}

class _DebugMenuState extends State<DebugMenu> {

  bool _open = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    // Alt and nothing else: ⌘⌥B is Chrome's bookmark manager on a Mac, and
    // Alt+Shift+B moves to the bookmarks bar in Chrome and Edge.
    if (event is! KeyDownEvent ||
        event.physicalKey != PhysicalKeyboardKey.keyB ||
        !keys.isAltPressed ||
        keys.isControlPressed ||
        keys.isMetaPressed ||
        keys.isShiftPressed) {
      return false;
    }
    // Handled either way, so the "∫" does not land in a code editor.
    unawaited(_show());
    return true;
  }

  Future<void> _show() async {
    if (_open) return;
    _open = true;
    await showAppDialog<void>(context, wide: true, builder: (context) => const _DebugPanel());
    _open = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;

}

/// Not localized: a student only meets it by knowing the key.
class _DebugPanel extends StatelessWidget {

  const _DebugPanel();

  @override
  Widget build(BuildContext context) {
    final tours = GetIt.I.isRegistered<TourStore>() ? GetIt.I<TourStore>() : null;
    final seen = tours?.seen ?? const <String>{};
    final mobileWarning = GetIt.I.isRegistered<MobileBrowserWarning>() ? GetIt.I<MobileBrowserWarning>() : null;
    final colorVision = GetIt.I.isRegistered<ColorVisionController>() ? GetIt.I<ColorVisionController>() : null;
    // Missing on the initialization screen, before the course is read.
    final course = GetIt.I.isRegistered<Course>() ? GetIt.I<Course>() : null;
    final toggles = GetIt.I.isRegistered<FeatureToggles>() ? GetIt.I<FeatureToggles>() : null;
    final updateNotice = GetIt.I.isRegistered<UpdateNotice>() ? GetIt.I<UpdateNotice>() : null;

    return AppDialog(
      title: const Text('Debug'),
      // Scrolls once the toggles outgrow a short window.
      content: ScrollCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 20,
          children: [
            if (colorVision != null) _DebugRow(title: 'Colour vision', control: _ColorVisionPicker(colorVision)),
            _DebugRow(
              title: 'Tips',
              status: seen.isEmpty ? 'None seen yet.' : 'Seen: ${(seen.toList()..sort()).join(', ')}',
              control: AppButton(
                tone: AppButtonTone.neutral,
                icon: FLucideIcons.rotateCcw,
                // Closes as well, so the tip the current screen offers again is
                // not hidden behind this dialog.
                onPress: tours == null || seen.isEmpty
                    ? null
                    : () {
                        unawaited(tours.clear());
                        Navigator.of(context).pop();
                      },
                child: const Text('Show tips again'),
              ),
            ),
            _DebugRow(
              title: 'Mobile warning',
              status: mobileWarning?.dismissed ?? false ? 'Dismissed in this browser.' : 'Not dismissed.',
              control: AppButton(
                tone: AppButtonTone.neutral,
                icon: FLucideIcons.rotateCcw,
                // Shown again at the next start, and only in a mobile browser.
                onPress: mobileWarning == null || !mobileWarning.dismissed
                    ? null
                    : () {
                        unawaited(mobileWarning.clear());
                        Navigator.of(context).pop();
                      },
                child: const Text('Ask again'),
              ),
            ),
            _DebugRow(
              title: 'Update mark',
              status: updateNotice?.due ?? false ? 'Showing beside the cog.' : 'Hidden: no update since the last start.',
              control: AppButton(
                tone: AppButtonTone.neutral,
                icon: FLucideIcons.sparkles,
                // In memory only, so a reload hides it again.
                onPress: updateNotice == null || updateNotice.due
                    ? null
                    : () async {
                        updateNotice.simulateUpdate(from: await _versionToPretendFrom());
                        if (context.mounted) Navigator.of(context).pop();
                      },
                child: const Text('Pretend updated'),
              ),
            ),
            _DebugRow(
              title: 'Error reporting',
              status: kReportsErrors ? 'On: errors go to Sentry.' : 'Off: this build was given no Sentry DSN.',
              control: AppButton(
                tone: AppButtonTone.neutral,
                icon: FLucideIcons.bug,
                // Uncaught on purpose, so it takes the path a real error takes.
                onPress: kReportsErrors ? () => throw StateError('Test error from the debug menu.') : null,
                child: const Text('Throw test error'),
              ),
            ),
            if (toggles != null) _FeatureToggleRows(course: course, toggles: toggles),
          ],
        ),
      ),
      actions: [
        AppButton(
          onPress: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

}

/// A version two releases before the running one, so the changelog the mark
/// opens has more than one release to show.
Future<String> _versionToPretendFrom() async {
  try {
    final versions = [
      for (final release in parseChangelog(await rootBundle.loadString(kChangelogAsset))) ?release.version,
    ];
    final current = versions.indexOf(appVersion ?? '');
    if (versions.isNotEmpty) return versions[math.min(current < 0 ? 1 : current + 2, versions.length - 1)];
  } on Object {
    // Falls through to the oldest version there is.
  }
  return '0.0.0';
}

/// Every feature toggle, static or named by the course, each with what it
/// covers and a way to switch it.
class _FeatureToggleRows extends StatelessWidget {

  /// Null before the course is read, when only the static toggles are known.
  final Course? course;
  final FeatureToggles toggles;

  const _FeatureToggleRows({required this.course, required this.toggles});

  @override
  Widget build(BuildContext context) {
    final names = featureToggleNames(course: course);

    return Observer(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          _DebugRow(
            title: 'Feature toggles',
            status: names.isEmpty
                ? 'None declared, and the course names none.'
                : '${names.where(toggles.isOn).length} of ${names.length} on.',
            control: AppButton(
              tone: AppButtonTone.neutral,
              icon: FLucideIcons.eyeOff,
              // Any toggle that is on, a name nothing uses any more included.
              onPress: toggles.anyOn ? () => unawaited(toggles.clear()) : null,
              child: const Text('All off'),
            ),
          ),
          for (final name in names) _buildRow(name),
        ],
      ),
    );
  }

  Widget _buildRow(String name) {
    final on = toggles.isOn(name);
    final declared = kStaticFeatureToggles.where((toggle) => toggle.name == name).firstOrNull;
    final covered = course?.lessons.where((lesson) => lesson.features.contains(name)).length ?? 0;

    return _DebugRow(
      title: name,
      status: [
        if (on) 'On' else 'Off',
        ?declared?.description,
        if (covered > 0) '$covered ${covered == 1 ? 'lesson' : 'lessons'}',
      ].join(' · '),
      control: AppButton(
        tone: on ? AppButtonTone.outline : AppButtonTone.neutral,
        icon: on ? FLucideIcons.eyeOff : FLucideIcons.eye,
        onPress: () => unawaited(toggles.set(name, on: !on)),
        child: Text(on ? 'Turn off' : 'Turn on'),
      ),
    );
  }

}

/// A setting and its state on the left, and what changes it on the right. One
/// line each, so the dialog still fits a short window as it grows.
class _DebugRow extends StatelessWidget {

  final String title;
  final String? status;
  final Widget control;

  const _DebugRow({required this.title, required this.control, this.status});

  @override
  Widget build(BuildContext context) {
    final text = context.appTheme.text;
    final status = this.status;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: text.label),
              if (status != null) ...[
                const SizedBox(height: 4),
                Text(status, style: text.bodySmall.copyWith(color: context.theme.colors.mutedForeground)),
              ],
            ],
          ),
        ),
        const SizedBox(width: 16),
        control,
      ],
    );
  }

}

/// The simulation in use on a button, and every one in a menu under it.
class _ColorVisionPicker extends StatefulWidget {

  final ColorVisionController colorVision;

  const _ColorVisionPicker(this.colorVision);

  @override
  State<_ColorVisionPicker> createState() => _ColorVisionPickerState();

}

class _ColorVisionPickerState extends State<_ColorVisionPicker> with SingleTickerProviderStateMixin {

  /// Owned here for the reason `SettingsMenu` gives: the popover does not open
  /// itself.
  late final FPopoverController _controller = FPopoverController(vsync: this);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorVision = widget.colorVision;

    return Observer(
      builder: (context) => FPopoverMenu(
        control: FPopoverControl.managed(controller: _controller),
        menuAnchor: Alignment.topRight,
        childAnchor: Alignment.bottomRight,
        menu: [
          FItemGroup(
            children: [
              for (final deficiency in ColorVisionDeficiency.values)
                FItem(
                  title: Text(_nameOf(deficiency)),
                  subtitle: switch (_lossOf(deficiency)) {
                    final loss? => Text(loss),
                    null => null,
                  },
                  suffix: colorVision.deficiency == deficiency ? const Icon(FLucideIcons.check) : null,
                  onPress: () {
                    colorVision.simulate(deficiency);
                    unawaited(_controller.hide());
                  },
                ),
            ],
          ),
        ],
        child: AppButton(
          tone: AppButtonTone.neutral,
          icon: FLucideIcons.chevronDown,
          iconSide: AppButtonIconSide.trailing,
          onPress: _controller.toggle,
          child: Text(_nameOf(colorVision.deficiency)),
        ),
      ),
    );
  }

  String _nameOf(ColorVisionDeficiency deficiency) => switch (deficiency) {
    ColorVisionDeficiency.none => 'Normal',
    ColorVisionDeficiency.protanopia => 'Protanopia',
    ColorVisionDeficiency.deuteranopia => 'Deuteranopia',
    ColorVisionDeficiency.tritanopia => 'Tritanopia',
    ColorVisionDeficiency.achromatopsia => 'Achromatopsia',
  };

  String? _lossOf(ColorVisionDeficiency deficiency) => switch (deficiency) {
    ColorVisionDeficiency.none => null,
    ColorVisionDeficiency.protanopia => 'No red',
    ColorVisionDeficiency.deuteranopia => 'No green',
    ColorVisionDeficiency.tritanopia => 'No blue',
    ColorVisionDeficiency.achromatopsia => 'No colour at all',
  };

}
