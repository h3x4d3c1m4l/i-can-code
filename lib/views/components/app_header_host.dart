import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/extensions/build_context_extension.dart';
import 'package:i_can_code/extensions/color_extension.dart';
import 'package:i_can_code/services/tour_store.dart';
import 'package:i_can_code/theme/app_theme.dart';
import 'package:i_can_code/theme/shape_metrics.dart';
import 'package:i_can_code/views/components/app_header.dart';
import 'package:i_can_code/views/components/debug_menu.dart';
import 'package:i_can_code/views/components/header_icon_button.dart';
import 'package:i_can_code/views/components/overlay_host.dart';
import 'package:i_can_code/views/components/spotlight_scrim.dart';
import 'package:i_can_code/views/components/tour_target.dart';
import 'package:i_can_code/views/components/tour_tip.dart';

part 'app_header_host_tour.dart';

/// What a screen can ask of the header.
///
/// Implemented by [AppHeaderHost]'s state and reached through [AppHeaderScope],
/// so a screen does not have to know where the bar actually is.
abstract interface class AppHeaderSlot {

  /// Claims the bar for [owner], which fills it for as long as it is the last
  /// screen standing.
  void publish(Object owner, AppHeaderBuilder builder);

  /// Gives up [owner]'s claim. The bar falls back to the screen underneath it
  /// when there still is one, and empties only when there is not.
  void release(Object owner);

  /// Whether [owner]'s page has content scrolled under the bar, which gives
  /// the bar its edge. Kept per screen, so a screen that comes back on top
  /// brings its own answer with it.
  void reportScrolledUnder(Object owner, {required bool scrolledUnder});

}

/// Hands [AppHeaderSlot] to everything below the bar.
///
/// Looked up with [BuildContext.getInheritedWidgetOfExactType], which creates no
/// dependency: a screen tells the bar what to show, it does not rebuild with it.
class AppHeaderScope extends InheritedWidget {

  final AppHeaderSlot slot;

  const AppHeaderScope({required this.slot, required super.child, super.key});

  /// Null below no host at all — a widget test that builds one screen, and the
  /// initialization screen's own tree before the shell is up.
  static AppHeaderSlot? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppHeaderScope>()?.slot;

  @override
  bool updateShouldNotify(AppHeaderScope old) => slot != old.slot;

}

/// Holds the app's bar **above the router**, so navigating cannot move it.
///
/// The bar used to be the first child of every screen's own column, which meant
/// a new screen brought a new bar: it was rebuilt from nothing on arrival and it
/// travelled with whatever transition the page had. Here it is one widget for
/// the life of the app — the mark, the cog and the popover state stay put, and
/// only what actually changed about the trail fades over (see `FadeThrough`).
///
/// Screens fill it through `AppHeaderPublisher`, and **the last one to claim it
/// is the one it shows**. More than one screen is mounted at a time — a pushed
/// screen leaves the one under it standing, and a replaced one is disposed only
/// after its successor is built — so the bar cannot simply belong to whoever
/// spoke last and empty on the first release. Claims are kept in the order they
/// arrived, which for a page stack is bottom to top: the arriving screen takes
/// the bar, and a leaving one hands it back to the screen underneath rather
/// than clearing it.
///
/// ## Zen mode
///
/// A lesson is read, so its bar starts out of the way: on a screen whose header
/// says [AppHeaderConfig.offersZen] the bar is hidden and the page takes the
/// whole window. It is **one thing the reader turns on and off**, by a button
/// each way — the one in this file brings the bar back, the one in the bar puts
/// it away again — and the answer holds for the rest of the session, lesson
/// after lesson. There is deliberately nothing that reveals it by itself: a bar
/// that came and went with the pointer changed the page's height under the
/// reader's hands.
///
/// It is not persisted either. Reading one lesson without the chrome is not a
/// setting about the app.
///
/// ## Introductions
///
/// Run here too, by [_HostTour] in `app_header_host_tour.dart`, because the
/// bar's introduction starts by bringing the bar out of zen mode.
class AppHeaderHost extends StatefulWidget {

  final Widget child;

  const AppHeaderHost({required this.child, super.key});

  @override
  State<AppHeaderHost> createState() => _AppHeaderHostState();

}

class _AppHeaderHostState extends State<AppHeaderHost> with _HostTour implements AppHeaderSlot {

  /// The bar arriving or leaving. The page does not move with it — see the
  /// band the bar slides in and out of, above.
  static const Duration _slide = Duration(milliseconds: 260);
  static const Curve _curve = Curves.easeOutCubic;

  /// Where the button that brings the bar back sits: exactly where the cog
  /// will be.
  ///
  /// It waits in the band the bar left behind, in the cog's own column
  /// ([AppHeader.chromeInset], so the two keep lining up once the bar stops
  /// filling the window) and at the cog's own height. Pressing it puts the cog
  /// under the pointer without either of them having moved.
  static const double _showBarTop = (AppHeader.height - HeaderIconButton.size) / 2;

  /// The bar's edge coming and going as the page scrolls under it.
  static const Duration _edgeFade = Duration(milliseconds: 160);

  /// The shadow under the edge. Matters of taste.
  static const double _edgeShadowDarken = 0.3;
  static const double _edgeShadowOpacity = 0.45;
  static const double _edgeShadowBlur = 14;
  static const double _edgeShadowDrop = 3;

  /// Every screen still standing, in the order they arrived. Insertion order is
  /// what makes the last entry the top of the stack.
  final Map<Object, AppHeaderBuilder> _claims = {};

  /// The screens whose page has content under the bar.
  final Set<Object> _scrolledUnder = {};

  /// Scoped to the visit, not to the session: [publish] puts it back on.
  @override
  bool _zen = true;

  /// Whether the bar had a header to show when it was last built.
  bool _barFilled = false;

  @override
  void publish(Object owner, AppHeaderBuilder builder) {
    if (!mounted) return;
    setState(() {
      _claims[owner] = builder;
      // **Every lesson opens without the bar.** A reader who asked for it back
      // asked for this lesson, not for every lesson after it — and a screen
      // that does not offer zen ignores this anyway.
      _zen = true;
    });
  }

  @override
  void release(Object owner) {
    if (!mounted || !_claims.containsKey(owner)) return;
    setState(() {
      _claims.remove(owner);
      _scrolledUnder.remove(owner);
    });
  }

  @override
  void reportScrolledUnder(Object owner, {required bool scrolledUnder}) {
    if (!mounted || _scrolledUnder.contains(owner) == scrolledUnder) return;
    setState(() => scrolledUnder ? _scrolledUnder.add(owner) : _scrolledUnder.remove(owner));
  }

  /// The header of the last screen still standing, or null below no screen that
  /// has one — the initialization screen.
  AppHeaderBuilder? get _builder => _claims.isEmpty ? null : _claims.values.last;

  @override
  Widget build(BuildContext context) {
    return AppHeaderScope(
      slot: this,
      child: TourTargetScope(
        registry: _tourTargets,
        // The cog's menu and its dialog have nowhere to go otherwise: the bar is
        // above the router, so the Overlay and Navigator every screen uses are
        // below it. See [OverlayHost].
        child: OverlayHost(
          // The builder is a screen's, so it reads the screen's observables. They
          // are tracked here rather than there, which is what lets the bar follow
          // a lesson's step without the screen pushing anything at it.
          child: Observer(
            // A header that reads no observables at all is normal here — the
            // subject picker's trail is one fixed word — so the usual warning
            // would fire on every screen that has nothing to watch.
            warnWhenNoObservables: false,
            builder: (context) {
              final config = _builder?.call(context);
              final offersZen = config?.offersZen ?? false;
              final visible = config != null && !(offersZen && _zen);
              // A hidden bar's shadow still hangs below it, into the top of the
              // window it has left.
              final edge = visible && _scrolledUnder.contains(_claims.keys.lastOrNull);
              // A bar that had nothing to show takes its place at once. It
              // arrives with the first page, under the StartupCurtain, and a
              // slide would play on through the curtain as it opens.
              final motion = _barFilled ? context.motion(_slide) : Duration.zero;
              _barFilled = config != null;
              _followTour(context, config);

              // Inside the host's Navigator, which its dialog needs.
              return DebugMenu(
                child: CallbackShortcuts(
                  bindings: {if (_touring) const SingleActivator(LogicalKeyboardKey.escape): _endTour},
                  child: Stack(
                    children: [
                      // The page has the whole window, at every width and whether the
                      // bar is showing or not, and its content passes *under* the bar
                      // rather than being cut off above it. What keeps the first
                      // screenful clear of the bar is the screen's own top padding —
                      // [AppHeader.height], which every screen with a header adds to
                      // it. A page inset from above instead would both clip its own
                      // content against an invisible edge and reflow the lesson every
                      // time either zen button was pressed.
                      //
                      // Out of reach under an introduction. Always wrapped and only
                      // switched, because a wrapper that came and went would rebuild
                      // the router under it from nothing.
                      Positioned.fill(
                        child: ExcludeSemantics(
                          excluding: _touring,
                          child: ExcludeFocus(excluding: _touring, child: widget.child),
                        ),
                      ),
                      // Below the bar in the stack, so the bar covers it on the way in
                      // rather than fading out on top of it. Nothing is behind it
                      // either way: the band it waits in is the bar's own.
                      if (offersZen) _buildShowBar(context, config, visible: visible, motion: motion),
                      _buildBar(context, config, visible: visible, edge: edge, motion: motion),
                      if (_touring) _buildTour(context),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _showBar() {
    setState(() => _zen = false);
    _tourBarShown();
  }

  void _hideBar() {
    setState(() => _zen = true);
    _tourBarHidden();
  }

  Widget _buildBar(
    BuildContext context,
    AppHeaderConfig? config, {
    required bool visible,
    required bool edge,
    required Duration motion,
  }) {
    return AnimatedPositioned(
      duration: motion,
      curve: _curve,
      onEnd: _tourBarSettled,
      top: visible ? 0 : -AppHeader.height,
      left: 0,
      right: 0,
      height: AppHeader.height,
      // Nothing to fill it with: the initialization screen has no header at
      // all, and a bar parked off screen would still take a tab.
      child: config == null
          ? const SizedBox.shrink()
          // Off screen is not gone. Without both of these the bar would still
          // be read out, and still take the tab meant for the page.
          : ExcludeSemantics(
              excluding: !visible,
              child: ExcludeFocus(
                excluding: !visible,
                child: _buildSurface(
                  context,
                  edge: edge,
                  child: AppHeader(
                    crumbs: config.crumbs,
                    onTapHome: config.onTapHome,
                    trailing: config.trailing,
                    onHide: config.offersZen ? _hideBar : null,
                    version: config.version,
                    announcesUpdate: config.announcesUpdate,
                  ),
                ),
              ),
            ),
    );
  }

  /// The bar's own fill, with a line and a shadow along its bottom while the
  /// page has content under it.
  ///
  /// Only then: at the top of a page the bar and the page are one surface, and
  /// an edge there would split them for nothing. Without one once content is
  /// under it, that content is cut off sharp against a bar of the same colour.
  Widget _buildSurface(BuildContext context, {required bool edge, required Widget child}) {
    final colors = context.theme.colors;
    final shadow = colors.border.darken(_edgeShadowDarken);

    return TweenAnimationBuilder<double>(
      tween: Tween(end: edge ? 1 : 0),
      duration: context.motion(_edgeFade),
      curve: Curves.easeOut,
      builder: (context, amount, child) => DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background,
          border: Border(bottom: BorderSide(color: colors.border.withValues(alpha: colors.border.a * amount))),
          boxShadow: [
            BoxShadow(
              color: shadow.withValues(alpha: _edgeShadowOpacity * amount),
              blurRadius: _edgeShadowBlur,
              offset: const Offset(0, _edgeShadowDrop),
            ),
          ],
        ),
        child: child,
      ),
      child: child,
    );
  }

  /// The way back to the bar, and beside it the one thing from the bar worth
  /// keeping: without the first, the bar is not out of the way but lost; without
  /// the second, a reader in zen mode cannot tell how far in they are.
  ///
  /// One group rather than two, so the counter fades with the button and cannot
  /// be left behind on a bar that has come back.
  Widget _buildShowBar(
    BuildContext context,
    AppHeaderConfig? config, {
    required bool visible,
    required Duration motion,
  }) {
    final tokens = context.appTheme;

    return Positioned(
      top: _showBarTop,
      right: AppHeader.chromeInset(context),
      // Faded out is not gone either — the same two, for the same reasons.
      child: ExcludeSemantics(
        excluding: visible,
        child: IgnorePointer(
          ignoring: visible,
          child: AnimatedOpacity(
            duration: motion,
            curve: _curve,
            opacity: visible ? 0 : 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (config?.zenLabel case final String label) ...[
                  Semantics(
                    label: config?.zenSemanticsLabel,
                    // The digits are a shorthand for what the label says, so a
                    // screen reader must not read both.
                    excludeSemantics: config?.zenSemanticsLabel != null,
                    child: Text(
                      label,
                      style: tokens.text.codeSmall.copyWith(color: tokens.colors.progressCurrent),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                TourTarget(
                  id: AppHeaderPart.showBar,
                  child: HeaderIconButton(
                    icon: FLucideIcons.panelTopOpen,
                    semanticsLabel: context.localizations.appHeader_showBar,
                    onPress: _showBar,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

}
