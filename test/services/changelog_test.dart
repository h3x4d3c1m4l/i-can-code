import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:i_can_code/services/changelog/changelog.dart';

void main() {
  test('reads releases, their dates and their groups, and skips the introduction', () {
    final releases = parseChangelog('''
# Changelog

Everything that changed.

## [Unreleased]

### Added

- Something new.

## [1.1.0] - 2026-11-12

A release with a line of its own.

### Added

- One thing.
- Another.

### Fixed

- A bug.

## 1.0.0
''');

    expect(releases.map((release) => release.version), [null, '1.1.0', '1.0.0']);
    expect(releases.map((release) => release.date), [null, '2026-11-12', null]);

    final groups = releases[1].groups;
    expect(groups.map((group) => group.heading), [null, 'Added', 'Fixed']);
    expect(groups[0].body, 'A release with a line of its own.');
    expect(groups[1].body, '- One thing.\n- Another.');

    expect(releases[2].groups, isEmpty);
  });

  test("the app's own changelog parses, and names this version", () {
    final releases = parseChangelog(File(kChangelogAsset).readAsStringSync());
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version:\s*([^+\s]+)', multiLine: true).firstMatch(pubspec)!.group(1);

    expect(releases, isNotEmpty);
    expect(releases.every((release) => release.groups.isNotEmpty), isTrue, reason: 'every release says something');
    expect(
      releases.map((release) => release.version),
      contains(version),
      reason: 'a version bump MUST move the Unreleased changes under a heading of their own',
    );
  });

  group('releasesSince', () {
    ChangelogRelease release(String? version) => ChangelogRelease(version: version, date: null, groups: const []);
    final releases = [release(null), release('0.10.0'), release('0.9.1'), release('0.9.0'), release('0.8.0')];
    List<String?> versionsSince(String version) => [for (final r in releasesSince(releases, version)) r.version];

    test('keeps the unreleased changes and every version after the one given', () {
      expect(versionsSince('0.9.0'), [null, '0.10.0', '0.9.1']);
    });

    test('compares numbers, not text', () {
      expect(versionsSince('0.9.1'), [null, '0.10.0'], reason: '10 is more than 9');
    });

    test('ignores a build number', () {
      expect(versionsSince('0.9.1+3'), [null, '0.10.0']);
    });

    test('a version the file never listed still finds what came after it', () {
      expect(versionsSince('0.8.5'), [null, '0.10.0', '0.9.1', '0.9.0']);
    });

    test('a version it cannot read keeps everything', () {
      expect(versionsSince('dev'), hasLength(releases.length));
    });
  });
}
