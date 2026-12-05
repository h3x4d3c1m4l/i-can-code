import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:i_can_code/extensions/build_context_extension.dart';
import 'package:i_can_code/theme/app_theme.dart';
import 'package:i_can_code/views/components/fade_through.dart';
import 'package:i_can_code/views/components/header_icon_button.dart';
import 'package:i_can_code/views/components/playful_app_logo.dart';
import 'package:i_can_code/views/components/settings_menu.dart';
import 'package:i_can_code/views/components/shortened_tip.dart';
import 'package:i_can_code/views/components/shrinking_trail.dart';
import 'package:i_can_code/views/components/tour_target.dart';
import 'package:i_can_code/views/components/update_mark.dart';

/// One level of the trail in [AppHeader].
class AppCrumb {

  final String label;

  /// Null for a level that cannot be navigated to — the current page, or a
  /// grouping with no screen of its own.
  final VoidCallback? onTap;

  /// What this crumb does, in the bar's introduction. Null leaves it out.
  final String? tip;

  const AppCrumb(this.label, {this.onTap, this.tip});

}

/// A part of the bar an introduction can point at. A crumb is named together
/// with its index, as `(AppHeaderPart.crumb, index)`.
enum AppHeaderPart { showBar, crumb, trailing, settings, hideBar }

/// A short introduction to parts of a screen, run the first time any of it is
/// offered in this browser. See `app_header_host.dart`.
class AppTour {

  /// What [TourStore] remembers it by. Two screens offering the same id share
  /// one introduction.
  final String id;

  final List<AppTourStop> stops;

  const AppTour(this.id, this.stops);

}

/// One thing an introduction lights up, and what it says about it.
class AppTourStop {

  /// The [TourTarget.id] of what is lit. The stop is passed over while nothing
  /// by that id is on screen.
  final Object target;

  final String tip;

  const AppTourStop(this.target, this.tip);

}

/// What one screen puts in the app's header.
///
/// A screen hands over an [AppHeaderBuilder] rather than a built bar, because
/// **the bar is not the screen's to build**: it lives above the router and
/// outlives every screen that fills it. See `app_header_host.dart`.
class AppHeaderConfig {

  /// Levels below the app name: the subject, the lesson.
  final List<AppCrumb> crumbs;

  /// Tapping the app name goes home. Null on the screen that *is* home, so it
  /// does not offer to navigate to itself.
  final VoidCallback? onTapHome;

  /// Sits between the trail and the cog. The lesson screen puts its progress
  /// bar here.
  final Widget? trailing;

  /// Whether this screen is one worth reading without the bar above it, which
  /// is what puts the button that hides it in the bar. See
  /// `app_header_host.dart`.
  final bool offersZen;

  /// Shown after the app's own name. Null on every screen but the first, where
  /// it would be a number following the reader around.
  final String? version;

  /// Where the reader is, in a few characters, shown **only while the bar is
  /// hidden** — the one thing from the bar worth keeping when the rest is put
  /// away. Null on a screen that has no such place, and on every screen that
  /// does not offer zen at all.
  ///
  /// A string rather than two numbers: the host places it and does not count.
  final String? zenLabel;

  /// What a screen reader hears in place of [zenLabel], which is digits.
  final String? zenSemanticsLabel;

  /// Introduces the bar the first time a screen carrying this id is opened, in
  /// this browser. Null on a screen with no introduction to the bar.
  ///
  /// The introduction stops at the zen buttons when [offersZen] is set, at
  /// every crumb with a [AppCrumb.tip], at [trailing] when it has a
  /// [trailingTip], and at the settings cog.
  final String? barTourId;

  /// Introductions to the screen's own parts, offered while those parts are
  /// on screen. Run by the bar's host all the same, one at a time and after
  /// [barTourId]'s, because the bar may have to come out for one of them.
  final List<AppTour> tours;

  /// What [trailing] does, in the introduction. Null leaves it out.
  final String? trailingTip;

  /// Whether the bar points at the changelog after an update. Off on a screen
  /// that is read, where a new mark beside the cog would only distract.
  final bool announcesUpdate;

  const AppHeaderConfig({
    this.crumbs = const [],
    this.onTapHome,
    this.trailing,
    this.offersZen = false,
    this.version,
    this.zenLabel,
    this.zenSemanticsLabel,
    this.barTourId,
    this.tours = const [],
    this.trailingTip,
    this.announcesUpdate = true,
  });

}

/// Resolves a screen's header against the *shell's* context, on every rebuild.
///
/// It runs inside the host's own [Observer], so anything observable it reads —
/// the step a lesson is on, the locale — keeps the bar up to date without the
/// screen having to push anything.
typedef AppHeaderBuilder = AppHeaderConfig Function(BuildContext context);

/// The bar every screen but the initialization screen carries: the mark and the
/// trail on the left, the screen's own chrome and the settings cog on the right.
/// The trail always starts at the app itself.
///
/// Positioned by `AppHeaderHost`, which is what keeps it in place — and on
/// screen — while the screen underneath it is replaced.
class AppHeader extends StatelessWidget {

  /// The bar's height. Read by the host, which reserves exactly this much for
  /// it above the screen.
  static const double height = 76;

  /// The gap that separates the cog, the hide button and the trailing widget
  /// from each other.
  static const double _gap = 20;

  /// What a crumb keeps when the trail is shortened: its padding, and room
  /// for a letter and the ellipsis after it at the trail's type size.
  static const double _minCrumbWidth = 40;

  /// The bar's own left and right margin. Public because the button that brings
  /// the bar back stands in the cog's place while it is away, and lines up with
  /// it by taking the same number.
  static const double horizontalPadding = 32;

  /// Levels below the app name: the subject, the lesson, the step.
  final List<AppCrumb> crumbs;

  /// Tapping the app name goes home. Null on the screen that *is* home, so it
  /// does not offer to navigate to itself.
  final VoidCallback? onTapHome;

  /// Sits between the trail and the cog. The lesson screen puts its progress
  /// bar here.
  final Widget? trailing;

  /// Puts the bar away. Null on a screen that does not offer zen mode, where
  /// the bar carries no such button at all.
  final VoidCallback? onHide;

  /// The app's version, after the mark. See [AppHeaderConfig.version].
  final String? version;

  /// See [AppHeaderConfig.announcesUpdate].
  final bool announcesUpdate;

  const AppHeader({
    this.crumbs = const [],
    this.onTapHome,
    this.trailing,
    this.onHide,
    this.version,
    this.announcesUpdate = true,
    super.key,
  });

  /// How wide the bar's *contents* are allowed to get.
  ///
  /// forui's breakpoints are Tailwind's, and `xl` is the first one that clears
  /// the widest column the app lays out — a lesson's two-column step, at
  /// `1120 + 26` inside the same padding. So the trail and the cog stop at the
  /// edge of the widest page rather than following the window out to a corner
  /// of a wide monitor. The bar's *surface* is full width all the same: it is
  /// the top of the window, not a card in it.
  static double maxContentWidth(BuildContext context) => context.theme.breakpoints.xl;

  /// How far the cog's right edge sits from the window's own.
  ///
  /// [horizontalPadding] and no more until the bar stops filling the window,
  /// after which the capped content is centred and takes the rest. The host
  /// stands the button that brings a hidden bar back on this same number, which
  /// is what keeps it in the cog's column at every width.
  static double chromeInset(BuildContext context) {
    final available = MediaQuery.sizeOf(context).width - horizontalPadding * 2;
    return horizontalPadding + math.max(0, available - maxContentWidth(context)) / 2;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxContentWidth(context)),
            child: Row(
              children: [
                const PlayfulAppLogo(),
                const SizedBox(width: 12),
                // MUST be the only flexible child: a second would share the free
                // space and leave its unused half *after* the cog.
                Expanded(
                  child: FadeThrough(
                    child: KeyedSubtree(
                      // Keyed on what the trail *says*. A screen that rebuilds
                      // without changing its trail hands over an equal key, which
                      // is an update rather than a swap and so does not fade.
                      key: ValueKey('$version/${crumbs.map((crumb) => crumb.label).join('›')}'),
                      child: _buildTrail(context),
                    ),
                  ),
                ),
                // The screen's own chrome and the hide button fade as one group, and
                // the group's width is animated: a bar that changed width the
                // instant the last of it faded out would jump the cog sideways.
                AnimatedSize(
                  duration: context.motion(FadeThrough.duration),
                  curve: Curves.easeOutCubic,
                  child: FadeThrough(child: _buildChrome(context)),
                ),
                const SizedBox(width: _gap),
                UpdateMark(spacing: _gap, enabled: announcesUpdate),
                const TourTarget(id: AppHeaderPart.settings, child: SettingsMenu()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Everything between the trail and the cog, or null when this screen has
  /// nothing to put there.
  Widget? _buildChrome(BuildContext context) {
    if (trailing == null && onHide == null) return null;

    return Row(
      key: ValueKey('${trailing != null}/${onHide != null}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (trailing case final Widget trailing) ...[
          const SizedBox(width: _gap),
          TourTarget(id: AppHeaderPart.trailing, child: trailing),
        ],
        if (onHide case final VoidCallback onHide) ...[
          const SizedBox(width: _gap),
          TourTarget(
            id: AppHeaderPart.hideBar,
            child: HeaderIconButton(
              // The glyph names what pressing it does: closing the top panel away.
              icon: FLucideIcons.panelTopClose,
              semanticsLabel: context.localizations.appHeader_hideBar,
              onPress: onHide,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTrail(BuildContext context) {
    return DefaultTextStyle(
      style: context.appTheme.text.h3.copyWith(fontSize: 18, fontWeight: FontWeight.w800),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        // The version is a second word on the same line, so it sits on the same
        // baseline. Centring is what the row does by default, and centring two
        // boxes of different type sizes lines up neither the letters nor the
        // tops — it leaves the smaller one sitting a little low.
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          // Flexible, or the row would lay the crumbs out as wide as they
          // like and they would never be asked to shorten.
          Flexible(child: _buildCrumbs(context)),
          // Beside the trail rather than inside the first crumb: the crumb is
          // the app's *name*, and a version tacked onto it would be read out as
          // part of it and carried into every screen's trail.
          if (version case final String version) ...[
            const SizedBox(width: 10),
            Text(
              'v$version',
              style: context.appTheme.text.bodySmall.copyWith(
                fontSize: 14,
                color: context.theme.colors.mutedForeground,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The crumbs, shortened rather than scrolled when the bar is too narrow
  /// for them: see [ShrinkingTrail]. The last one is where the reader is, so
  /// it is the last to lose anything.
  Widget _buildCrumbs(BuildContext context) {
    return ShrinkingTrail(
      minCrumbWidth: _minCrumbWidth,
      divider: IconTheme(
        data: context.theme.breadcrumbStyle.iconStyle,
        child: const Icon(FLucideIcons.chevronRight),
      ),
      crumbs: [
        _Crumb(
          label: context.localizations.app_title,
          current: crumbs.isEmpty,
          onPress: onTapHome,
        ),
        for (final (index, crumb) in crumbs.indexed)
          _Crumb(
            label: crumb.label,
            tourId: (AppHeaderPart.crumb, index),
            current: index == crumbs.length - 1,
            onPress: crumb.onTap,
          ),
      ],
    );
  }

}

/// One level of the trail, drawn the way forui draws a breadcrumb item.
///
/// Not an `FBreadcrumbItem`, which only works inside an `FBreadcrumb`, and
/// that is a plain `Row`: it overflows where [ShrinkingTrail] shortens. The
/// look is still forui's, read from the same `FBreadcrumbStyle`.
class _Crumb extends StatelessWidget {

  final String label;

  /// What an introduction finds this crumb by. Null on the app's own name,
  /// which none points at.
  final Object? tourId;

  /// The page the reader is on, which is drawn in the page's own ink.
  final bool current;

  /// Null for a level that cannot be opened.
  final VoidCallback? onPress;

  const _Crumb({required this.label, required this.current, this.tourId, this.onPress});

  @override
  Widget build(BuildContext context) {
    final style = context.theme.breadcrumbStyle;

    // One line, cut with an ellipsis once [ShrinkingTrail] narrows its box.
    Widget text = Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis);
    if (tourId case final Object id) text = TourTarget(id: id, child: text);
    final content = Padding(padding: style.padding, child: text);

    final crumb = onPress == null
        ? Semantics(
            selected: current ? true : null,
            child: DefaultTextStyle(
              style: style.textStyle.resolve({if (current) FTappableVariant.selected, context.platformVariant}),
              child: content,
            ),
          )
        : FTappable(
            style: style.tappableStyle,
            focusedOutlineStyle: style.focusedOutlineStyle,
            selected: current,
            onPress: onPress,
            builder: (context, variants, child) =>
                DefaultTextStyle(style: style.textStyle.resolve(variants), child: child!),
            child: content,
          );

    // A crumb that was cut says the rest on hover. Not in its semantics as
    // well: the text's own label is the whole of it, cut or not.
    return ShortenedTip(message: label, child: crumb);
  }

}
