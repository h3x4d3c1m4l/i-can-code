import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:get_it/get_it.dart';
import 'package:i_can_code/app_info.dart';
import 'package:i_can_code/extensions/build_context_extension.dart';
import 'package:i_can_code/services/changelog/changelog.dart';
import 'package:i_can_code/services/changelog/update_notice.dart';
import 'package:i_can_code/theme/app_theme.dart';
import 'package:i_can_code/views/components/app_button.dart';
import 'package:i_can_code/views/components/app_dialog.dart';
import 'package:i_can_code/views/components/lesson/lesson_prose.dart';
import 'package:i_can_code/views/components/scroll_card.dart';

/// Opens the changelog, and takes the bar's update mark away.
///
/// While an update is due it opens on what is new since the version this
/// browser ran before, the way the mark promises, with a button to show all.
///
/// [context] MUST be able to reach `OverlayHost`'s Navigator, as for every
/// [showAppDialog]. The mark that may have opened it is gone by the time the
/// dialog closes, so nothing here reads [context] after the dialog is open.
Future<void> showChangelog(BuildContext context) async {
  List<ChangelogRelease>? releases;
  try {
    releases = parseChangelog(await rootBundle.loadString(kChangelogAsset));
  } on Object {
    // A broken build. The dialog says so rather than staying shut.
  }
  if (!context.mounted) return;

  final notice = GetIt.I.isRegistered<UpdateNotice>() ? GetIt.I<UpdateNotice>() : null;
  final since = notice != null && notice.due ? notice.previousVersion : null;
  final closed = showAppDialog<void>(
    context,
    wide: true,
    builder: (context) => ChangelogDialog(releases: releases, since: since),
  );
  // After the dialog is pushed: dismissing removes the mark, and with it the
  // context the dialog was opened from.
  notice?.dismiss();
  await closed;
}

/// The releases in `CHANGELOG.md`, newest first, in a card that scrolls.
class ChangelogDialog extends StatefulWidget {

  /// Null when the changelog could not be read.
  final List<ChangelogRelease>? releases;

  /// The version the reader came from. Given, the dialog opens on the releases
  /// after it, and offers the rest behind a button.
  final String? since;

  const ChangelogDialog({required this.releases, this.since, super.key});

  @override
  State<ChangelogDialog> createState() => _ChangelogDialogState();

}

class _ChangelogDialogState extends State<ChangelogDialog> {

  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.releases;
    final since = widget.since;
    final newer = all == null || since == null ? null : releasesSince(all, since);
    // Nothing newer is a rollback, or a version the file never had: all of it
    // says more than an empty card.
    final filtered = !_showAll && newer != null && newer.isNotEmpty && newer.length < all!.length;
    final releases = filtered ? newer : all;

    return AppDialog(
      title: Text(context.localizations.changelog_title),
      body: switch ((releases, filtered)) {
        (null, _) => Text(context.localizations.changelog_loadFailed),
        (_, true) => Text(context.localizations.changelog_since(since!)),
        _ => null,
      },
      content: releases == null
          ? null
          : ScrollCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 28,
                children: [for (final release in releases) _Release(release)],
              ),
            ),
      actions: [
        if (filtered)
          AppButton(
            tone: AppButtonTone.neutral,
            onPress: () => setState(() => _showAll = true),
            child: Text(context.localizations.changelog_showAll),
          ),
        AppButton(
          onPress: () => Navigator.of(context).pop(),
          child: Text(context.localizations.changelog_close),
        ),
      ],
    );
  }

}

class _Release extends StatelessWidget {

  final ChangelogRelease release;

  const _Release(this.release);

  @override
  Widget build(BuildContext context) {
    final text = context.appTheme.text;
    final version = release.version;
    final details = [
      ?release.date,
      if (version != null && version == appVersion) context.localizations.changelog_current,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          version == null
              ? context.localizations.changelog_unreleased
              : context.localizations.changelog_version(version),
          style: text.h3.copyWith(fontSize: 20),
        ),
        if (details.isNotEmpty)
          Text(
            details.join(' · '),
            style: text.bodySmall.copyWith(color: context.theme.colors.mutedForeground),
          ),
        for (final group in release.groups) ...[
          const SizedBox(height: 12),
          if (group.heading case final String heading) ...[
            Text(heading, style: text.label),
            const SizedBox(height: 4),
          ],
          LessonProse(markdown: group.body, fontSize: 17, paragraphSpacing: 0),
        ],
      ],
    );
  }

}
