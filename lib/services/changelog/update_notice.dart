import 'package:mobx/mobx.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'update_notice.g.dart';

class UpdateNotice = UpdateNoticeBase with _$UpdateNotice;

/// Whether this browser ran another version of the app last time, so the bar
/// can point at the changelog.
///
/// **Per browser**, like `TourStore`, and a convenience the same way: every
/// read and write swallows its own failure. A browser that refuses storage
/// never hears about an update, and that is the whole cost.
abstract class UpdateNoticeBase with Store {

  static const String storageKey = 'app.lastVersion';

  final SharedPreferencesAsync _preferences;

  /// True from a start on a version other than the one stored, until the
  /// changelog is opened. A first visit stores a version and is not an update.
  @readonly
  bool _due = false;

  /// The version this browser ran before this start, while [_due]. The
  /// changelog shows what came after it.
  @readonly
  String? _previousVersion;

  UpdateNoticeBase({SharedPreferencesAsync? preferences}) : _preferences = preferences ?? SharedPreferencesAsync();

  /// Compares [version] with the one this browser last ran, and stores
  /// [version] in its place. Called once, by the initialization screen.
  ///
  /// [version] is null when the build cannot name itself, which stores nothing:
  /// an empty version would read as an update on the next start that can.
  Future<void> load(String? version) async {
    if (version == null) return;

    try {
      final last = await _preferences.getString(storageKey);
      if (last == version) return;
      if (last != null) _announce(from: last);
      await _preferences.setString(storageKey, version);
    } on Object {
      // Treated as "not updated".
    }
  }

  /// The changelog was opened, so the bar has nothing left to point at.
  @action
  void dismiss() => _due = false;

  /// Points at the changelog as if this start were an update from [from]. For
  /// the debug menu; nothing is stored.
  void simulateUpdate({required String from}) => _announce(from: from);

  @action
  void _announce({required String from}) {
    _previousVersion = from;
    _due = true;
  }

}
