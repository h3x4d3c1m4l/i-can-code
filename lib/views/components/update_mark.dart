import 'package:flutter/widgets.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/extensions/build_context_extension.dart';
import 'package:i_can_code/services/changelog/update_notice.dart';
import 'package:i_can_code/views/components/changelog_dialog.dart';
import 'package:i_can_code/views/components/fade_through.dart';
import 'package:i_can_code/views/components/header_icon_button.dart';
import 'package:i_can_code/views/components/hover_tip.dart';

/// The bar's pointer at the changelog, shown while [UpdateNotice.due].
///
/// Takes no room while there is nothing to point at. Below no registered
/// [UpdateNotice] (a widget test) it never shows.
class UpdateMark extends StatelessWidget {

  /// Kept after the mark, between it and whatever follows, only while it shows.
  final double spacing;

  /// Whether this screen wants the mark at all. False fades it out like a
  /// dismissal, but leaves the notice due for the next screen.
  final bool enabled;

  const UpdateMark({required this.spacing, this.enabled = true, super.key});

  @override
  Widget build(BuildContext context) {
    if (!GetIt.I.isRegistered<UpdateNotice>()) return const SizedBox.shrink();
    final notice = GetIt.I<UpdateNotice>();

    return Observer(
      // Sized as well as faded, for the reason `AppHeader` gives its chrome:
      // the cog would otherwise jump sideways once the mark had faded out.
      builder: (context) => AnimatedSize(
        duration: context.motion(FadeThrough.duration),
        curve: Curves.easeOutCubic,
        child: FadeThrough(
          // `due` first, so the observer always reads it.
          child: notice.due && enabled
              ? Row(
                  key: const ValueKey('due'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // The dot says that something is new and not what, so the tip
                    // says the rest.
                    HoverTip(
                      message: context.localizations.appHeader_updated,
                      child: Stack(
                        children: [
                          HeaderIconButton(
                            icon: FLucideIcons.sparkles,
                            semanticsLabel: context.localizations.appHeader_updated,
                            onPress: () => showChangelog(context),
                          ),
                          const Positioned(top: _UpdateDot.inset, right: _UpdateDot.inset, child: _UpdateDot()),
                        ],
                      ),
                    ),
                    SizedBox(width: spacing),
                  ],
                )
              : null,
        ),
      ),
    );
  }

}

/// The red dot on the mark's top right corner, the familiar sign for something
/// new.
///
/// A circle and not a squircle: a dot has no corners for the rule to be about.
/// It is ringed in the bar's own colour, so it stands apart from the glyph it
/// overlaps.
class _UpdateDot extends StatelessWidget {

  /// From the button's top and right edges to the dot's, ring excluded.
  static const double inset = 4;

  static const double _size = 11;
  static const double _ring = 2;

  const _UpdateDot();

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;

    // Drawn over the button, so it MUST let the press through to it.
    return IgnorePointer(
      child: SizedBox.square(
        dimension: _size,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.destructive,
            shape: CircleBorder(
              side: BorderSide(color: colors.background, width: _ring, strokeAlign: BorderSide.strokeAlignOutside),
            ),
          ),
        ),
      ),
    );
  }

}
