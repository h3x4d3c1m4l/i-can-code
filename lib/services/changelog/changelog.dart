import 'package:meta/meta.dart';

/// Where `CHANGELOG.md` is bundled, as `pubspec.yaml` declares it.
const String kChangelogAsset = 'CHANGELOG.md';

/// One `##` section of the changelog: a version, or the changes that have none
/// yet.
@immutable
class ChangelogRelease {

  /// Null for the section headed `Unreleased`.
  final String? version;

  /// As the heading writes it, `2026-11-12`. Null when the heading gives none.
  final String? date;

  final List<ChangelogGroup> groups;

  const ChangelogRelease({required this.version, required this.date, required this.groups});

}

/// One `###` group of a release, such as `Added`, and the markdown under it.
@immutable
class ChangelogGroup {

  /// Null for what stands under the release's heading before the first `###`.
  final String? heading;

  final String body;

  const ChangelogGroup({required this.heading, required this.body});

}

/// The releases in [markdown], in the order the file lists them.
///
/// Reads the shape [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
/// gives: `## [1.2.0] - 2026-11-12` over `### Added` and the like. The brackets
/// and the date are optional. Everything above the first `##` is the file's own
/// introduction and is left out.
List<ChangelogRelease> parseChangelog(String markdown) {
  final releaseHeading = RegExp(r'^##[ \t]+\[?([^\]\s]+)\]?(?:[ \t]+-[ \t]+(\S+))?[ \t]*$');
  final groupHeading = RegExp(r'^###[ \t]+(.*?)[ \t]*$');

  final releases = <ChangelogRelease>[];
  final buffer = <String>[];
  var groups = <ChangelogGroup>[];
  String? groupTitle;
  ({String? version, String? date})? release;

  void flushGroup() {
    final body = buffer.join('\n').trim();
    if (groupTitle != null || body.isNotEmpty) groups.add(ChangelogGroup(heading: groupTitle, body: body));
    buffer.clear();
    groupTitle = null;
  }

  void flushRelease() {
    if (release case (:final version, :final date)) {
      flushGroup();
      releases.add(ChangelogRelease(version: version, date: date, groups: groups));
    }
    buffer.clear();
    groups = [];
    groupTitle = null;
  }

  for (final line in markdown.split('\n').map((line) => line.trimRight())) {
    if (releaseHeading.firstMatch(line) case final match?) {
      flushRelease();
      final name = match.group(1)!;
      release = (version: name.toLowerCase() == 'unreleased' ? null : name, date: match.group(2));
    } else if (release == null) {
      continue;
    } else if (groupHeading.firstMatch(line) case final match?) {
      flushGroup();
      groupTitle = match.group(1);
    } else {
      buffer.add(line);
    }
  }
  flushRelease();

  return releases;
}

/// The releases in [releases] that are newer than [version]: what a browser that
/// last ran [version] has not seen yet.
///
/// Unreleased changes are newer than every version, and so is a release whose
/// version cannot be compared. A [version] that cannot be compared keeps all.
List<ChangelogRelease> releasesSince(List<ChangelogRelease> releases, String version) {
  final since = _numbersOf(version);
  if (since == null) return releases;

  return [
    for (final release in releases)
      if (release.version == null || _isNewer(_numbersOf(release.version!), than: since)) release,
  ];
}

/// `1.2.3` as `[1, 2, 3]`, without a build number or a pre-release tag.
List<int>? _numbersOf(String version) {
  final numbers = version.split(RegExp('[+-]')).first.split('.').map(int.tryParse).toList();
  return numbers.any((number) => number == null) ? null : numbers.cast<int>();
}

bool _isNewer(List<int>? version, {required List<int> than}) {
  if (version == null) return true;

  for (var index = 0; index < version.length || index < than.length; index++) {
    final a = index < version.length ? version[index] : 0;
    final b = index < than.length ? than[index] : 0;
    if (a != b) return a > b;
  }
  return false;
}
