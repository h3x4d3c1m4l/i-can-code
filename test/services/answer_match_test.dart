import 'package:flutter_test/flutter_test.dart';
import 'package:i_can_code/services/lessons/answer_match.dart';

void main() {
  group('matchesAnswer', () {
    test('a prediction that says the same thing matches', () {
      expect(matchesAnswer('Hallo\n42', 'Hallo\n42\n'), isTrue);
    });

    test('the newline print leaves behind is not a mistake', () {
      // Every print() ends its line, and no student can deliberately type a
      // trailing newline into a box. Nor can they see the trailing spaces a
      // keyboard leaves.
      expect(matchesAnswer('Hallo', 'Hallo\n'), isTrue);
      expect(matchesAnswer('Hallo  \n\n', 'Hallo\n'), isTrue);
      expect(matchesAnswer('\nHallo\n', 'Hallo\n'), isTrue);
    });

    test('everything else counts, because that is the exercise', () {
      // The space print() puts between two arguments is the whole point of the
      // step that ships; quotes and case are what the lesson before it taught.
      expect(matchesAnswer('Hallo42', 'Hallo 42\n'), isFalse);
      expect(matchesAnswer('hallo', 'Hallo\n'), isFalse);
      expect(matchesAnswer('"42"', '42\n'), isFalse);
      // A line short is a different answer, not a near miss.
      expect(matchesAnswer('Hallo', 'Hallo\n42\n'), isFalse);
    });

    test('a blank line *inside* the output is kept', () {
      expect(matchesAnswer('a\n\nb', 'a\n\nb\n'), isTrue);
      expect(matchesAnswer('a\nb', 'a\n\nb\n'), isFalse);
    });
  });
}
