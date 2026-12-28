/// Whether [given] says the same thing as [expected].
///
/// Compared line by line, with trailing whitespace and surrounding blank lines
/// off both sides. Everything else counts: `print` separates its arguments with
/// a space and quotes nothing, so `a b` and `ab`, `42` and `"42"`, `Hallo` and
/// `hallo` are all different answers, and noticing that is what a prediction
/// and a quiz question ask for.
///
/// The trimming is not politeness. A program's output ends in a newline the
/// student cannot deliberately type, and a text field hands back whatever the
/// keyboard left at the end of a line — neither is something they got wrong.
bool matchesAnswer(String given, String expected) => _normalize(given) == _normalize(expected);

/// [text] as one string again, so the comparison above is a real one: two
/// `List<String>`s are equal in Dart only when they are the same object.
String _normalize(String text) {
  final lines = text.replaceAll('\r\n', '\n').split('\n').map((line) => line.trimRight()).toList();
  while (lines.isNotEmpty && lines.first.isEmpty) {
    lines.removeAt(0);
  }
  while (lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }
  return lines.join('\n');
}
