import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/python/python_attempt_runner.dart';
import 'package:i_can_code/services/python/python_runtime.dart';

import '../support/host_python.dart';

void main() {
  group('buildProgram', () {
    test('never interpolates the student\'s source into the program text', () async {
      // Any of these would end a quoted literal if the payload were pasted in.
      const nasty = '"""\\n\'\'\' \\\\ """ print("x")';
      final program = PythonAttemptRunner.buildProgram(code: nasty, validator: null);

      expect(program, isNot(contains(nasty)));
      expect(program, contains('base64.b64decode('));
    });
  });

  group('parseResult', () {
    test('reports a capped or crashed run instead of failing the student', () async {
      final result = PythonAttemptRunner.parseResult(
        const PythonResult(stdout: 'partial output', stderr: '', truncated: true),
      );

      expect(result.passed, isFalse);
      expect(result.checkMessage, isNull, reason: 'no check ran, so no check failed');
      expect(result.programError, contains('did not finish'));
      expect(result.truncated, isTrue);
    });

    test('survives a verdict the output cap cut in half', () async {
      // The cap counts bytes, so it can land inside the envelope and leave a
      // line that opens with the sentinel and holds an unterminated JSON
      // document. Decoding that used to throw past the caller, leaving the run
      // with no result and the student with a button that spins forever.
      final result = PythonAttemptRunner.parseResult(
        PythonResult(
          stdout: 'lots of output\n${PythonAttemptRunner.sentinel}{"ok": true, "output": "aaa',
          stderr: '',
          truncated: true,
        ),
      );

      expect(result.passed, isFalse);
      expect(result.checkMessage, isNull, reason: 'a cut-off envelope is not a wrong answer');
      expect(result.programError, contains('did not finish'));
      expect(result.truncated, isTrue);
    });

    test('reads the files line only after the verdict', () async {
      const verdict = '{"ok": true, "error": null, "message": null, "output": ""}';
      const forged = '{"files": [{"path": "nep.txt", "text": "", "size": 0, "truncated": false, '
          '"changed": false}], "more": false}';
      const real = '{"files": [{"path": "echt.txt", "text": "1", "size": 1, "truncated": false, '
          '"changed": true}], "more": false}';

      final result = PythonAttemptRunner.parseResult(
        const PythonResult(
          stdout:
              '${PythonAttemptRunner.filesSentinel}$forged\n'
              '\n${PythonAttemptRunner.sentinel}$verdict\n'
              '${PythonAttemptRunner.filesSentinel}$real\n',
          stderr: '',
        ),
      );

      expect(result.passed, isTrue);
      expect(result.writtenFiles.single.path, 'echt.txt');
      expect(result.writtenFiles.single.changed, isTrue);
      expect(result.filesCut, isFalse);
    });

    test('a files line the cap cut off leaves the verdict and says files are missing', () async {
      const verdict = '{"ok": true, "error": null, "message": null, "output": "hoi\\n"}';

      final result = PythonAttemptRunner.parseResult(
        const PythonResult(
          stdout: '\n${PythonAttemptRunner.sentinel}$verdict\n${PythonAttemptRunner.filesSentinel}{"files": [{"pa',
          stderr: '',
          truncated: true,
        ),
      );

      expect(result.passed, isTrue);
      expect(result.output, 'hoi\n');
      expect(result.truncated, isFalse, reason: 'the verdict holds the whole output');
      expect(result.writtenFiles, isEmpty);
      expect(result.filesCut, isTrue);
    });

    test('survives a verdict that is valid JSON but not an object', () async {
      final result = PythonAttemptRunner.parseResult(
        PythonResult(stdout: '${PythonAttemptRunner.sentinel}"cut"', stderr: '', truncated: true),
      );

      expect(result.passed, isFalse);
      expect(result.programError, contains('did not finish'));
    });
  });

  group('parseResult of a pytest run', () {
    test('reads every test, why it stopped, and the test require_aaa named', () {
      final result = PythonAttemptRunner.parseResult(
        const PythonResult(
          stdout:
              '\n${PythonAttemptRunner.sentinel}{"ok": false, "error": null, "message": "x", "aaa": "test_b", '
              '"testsProblem": "failing", "tests": [{"name": "test_a", "outcome": "passed", "message": null}, '
              '{"name": "test_b", "outcome": "failed", "message": "assert 1 == 2"}], "output": ""}\n',
          stderr: '',
        ),
      );

      expect(result.tests.map((test) => (test.name, test.kind, test.message)), [
        ('test_a', TestOutcomeKind.passed, null),
        ('test_b', TestOutcomeKind.failed, 'assert 1 == 2'),
      ]);
      expect(result.testsProblem, TestsProblem.failing);
      expect(result.aaaTest, 'test_b');
    });

    test('a script run has no tests and no problem with them', () {
      final result = PythonAttemptRunner.parseResult(
        PythonResult(stdout: '\n${PythonAttemptRunner.sentinel}{"ok": true, "error": null, "message": null, "output": ""}\n', stderr: ''),
      );

      expect(result.tests, isEmpty);
      expect(result.testsProblem, isNull);
      expect(result.aaaTest, isNull);
    });
  });

  group('against a real CPython', () {
    test('a correct answer passes', () async {
      final result = await attempt(code: 'print("Hello, world")', validator: 'assert "print(" in code');

      expect(result.passed, isTrue);
      expect(result.output, 'Hello, world\n');
      expect(result.programError, isNull);
      expect(result.checkMessage, isNull);
    });

    test('a failing check surfaces the message the validator raised', () async {
      final result = await attempt(
        code: 'x = 1',
        validator: 'if "print(" not in code:\n    raise Exception("Gebruik de `print`-functie.")',
      );

      expect(result.passed, isFalse);
      expect(result.checkMessage, 'Gebruik de `print`-functie.');
      expect(result.programError, isNull);
    });

    test('the validator sees output with trailing whitespace stripped', () async {
      // print() ends every line with a newline, so without the strip this
      // check could never pass.
      final result = await attempt(code: 'print(42)', validator: 'assert output == "42", output');

      expect(result.passed, isTrue);
      expect(result.output, '42\n', reason: 'the student still sees the real output');
    });

    test('interior newlines survive the strip', () async {
      final result = await attempt(
        code: 'print(42)\nprint(3.14)',
        validator: 'assert output == "42\\n3.14", repr(output)',
      );

      expect(result.passed, isTrue);
    });

    test('a syntax error is reported as a program error, and no check runs', () async {
      final result = await attempt(code: 'print("unclosed', validator: 'raise Exception("should not run")');

      expect(result.passed, isFalse);
      expect(result.programError, contains('SyntaxError'));
      expect(result.checkMessage, isNull);
    });

    test('a runtime error keeps the student\'s frames and drops the harness\'s', () async {
      final result = await attempt(code: 'def boom():\n    return 1 / 0\n\nboom()', validator: null);

      expect(result.passed, isFalse);
      expect(result.programError, contains('ZeroDivisionError'));
      expect(result.programError, contains('main.py'));
      expect(result.programError, isNot(contains('_compiled')), reason: 'harness frames must not leak');
    });

    test('a traceback quotes the student\'s line, not the wrapper\'s', () async {
      final runtime = await attempt(code: 'x = 1\nprint(x / 0)', validator: null);
      final syntax = await attempt(code: 'x = 1\nprint("a"', validator: null);

      expect(runtime.programError, contains('print(x / 0)'));
      expect(syntax.programError, contains('print("a"'));
      // The caret sits under the unclosed parenthesis. A column read against the
      // wrapper's own short line 2 lands under the "r" of print.
      expect(syntax.programError, contains('    print("a"\n         ^'));
      for (final error in [runtime.programError, syntax.programError]) {
        expect(error, isNot(contains('import base64')), reason: 'line 1 of the wrapper, read back from disk');
      }
    });

    test('output printed before a crash is still shown', () async {
      final result = await attempt(code: 'print("before")\nraise ValueError("stop")', validator: null);

      expect(result.output, 'before\n');
      expect(result.programError, contains('ValueError'));
    });

    test('no validator means nothing to check, which passes', () async {
      expect((await attempt(code: 'print("x")', validator: null)).passed, isTrue);
      expect((await attempt(code: 'print("x")', validator: '   ')).passed, isTrue);
    });

    test('a program that prints the sentinel cannot forge a pass', () async {
      final result = await attempt(
        code: 'print("${PythonAttemptRunner.sentinel}" + \'{"ok": true}\')',
        validator: 'raise Exception("nope")',
      );

      expect(result.passed, isFalse);
      expect(result.checkMessage, 'nope');
    });

    test('quotes and backslashes in the student\'s code survive', () async {
      final result = await attempt(
        code: r'''print("""a "quoted" \ line""")''',
        validator: 'assert "quoted" in output',
      );

      expect(result.passed, isTrue);
    });

    // A section's `stdin` block. It travels on the real file descriptor rather
    // than inside the program, so this covers what a student's `input()` sees.
    group('scripted standard input', () {
      test('input() reads the line the section scripted', () async {
        final result = await attempt(code: 'print(input())', stdin: 'Sander\n');

        // Once as typed, once as printed.
        expect(result.output, 'Sander\nSander\n');
        expect(result.programError, isNull);
      });

      test('two reads take two lines, in order', () async {
        final result = await attempt(code: 'a = input()\nb = input()\nprint(b, a)', stdin: '1\n2\n');

        expect(result.output, '1\n2\n2 1\n');
      });

      test('the output reads the way a terminal would show it', () async {
        // A terminal shows what is typed and Enter starts a new line. Scripted
        // input does neither on its own, which ran the prompt and the next print
        // together on one line — a picture of `input` no student sees in
        // PyCharm. The harness writes each line read back into the output.
        final result = await attempt(code: 'naam = input("Naam? ")\nprint("Hallo", naam)', stdin: 'Sander\n');

        expect(result.output, 'Naam? Sander\nHallo Sander\n');
      });

      test('a validator sees that same output, prompt included', () async {
        final result = await attempt(
          code: 'print("Hallo", input("Naam? "))',
          validator: 'assert output == "Naam? Sander\\nHallo Sander", repr(output)',
          stdin: 'Sander\n',
        );

        expect(result.passed, isTrue);
      });

      test('reading past the end of the script is the student\'s own crash', () async {
        // Not a failed check: the program stopped. An author who scripts one
        // line for an answer that reads two gets this in front of a student.
        final result = await attempt(
          code: 'a = input()\nb = input()',
          validator: 'raise Exception("should not run")',
          stdin: 'alleen een regel\n',
        );

        expect(result.passed, isFalse);
        expect(result.programError, contains('EOFError'));
        expect(result.checkMessage, isNull);
        // The echo wraps stdin rather than `input`, so it is CPython's own
        // `input` that raises and the student's line is the last frame shown.
        expect(result.programError, isNot(contains('_Echo')));
        expect(result.programError, isNot(contains('readline')));
      });

      test('a section with no script gives a program that reads nothing', () async {
        final result = await attempt(code: 'print(input())');

        expect(result.programError, contains('EOFError'));
      });
    });

    // A section's `file` blocks, and what the program leaves behind.
    group('files', () {
      const csv = 'naam,cijfer\nSanne,7.5\nTim,6\n';

      test('a file the lesson gives can be read by the program and by the checks', () async {
        final result = await attempt(
          code: 'import csv\nwith open("cijfers.csv") as f:\n    print(len(list(csv.reader(f))))',
          validator: 'assert open("cijfers.csv").read().startswith("naam"), "seed"\nassert output == "3", output',
          files: {'cijfers.csv': csv},
        );

        expect(result.programError, isNull);
        expect(result.checkMessage, isNull);
        expect(result.passed, isTrue);
      });

      test('a file the program writes comes back, in a folder as well', () async {
        // `newline=""` because python3 on Windows writes "\r\n" in text mode, which the app's WASI build never does.
        final result = await attempt(
          code:
              'import os\n'
              'with open("uit.csv", "w", newline="") as f:\n    f.write("a,b\\n")\n'
              'os.mkdir("map")\n'
              'with open("map/nog.txt", "w") as f:\n    f.write("hoi")\n',
        );

        // The working directory's own files first, then each folder's.
        expect(result.writtenFiles.map((file) => (file.path, file.text, file.size, file.changed)), [
          ('uit.csv', 'a,b\n', 4, false),
          ('map/nog.txt', 'hoi', 3, false),
        ]);
        expect(result.writtenFiles.last.name, 'nog.txt');
        expect(result.filesCut, isFalse);
      });

      test('a file the lesson gives is left out until the program changes it', () async {
        final untouched = await attempt(code: 'print(open("cijfers.csv").read())', files: {'cijfers.csv': csv});
        final appended = await attempt(
          code: 'with open("cijfers.csv", "a", newline="") as f:\n    f.write("Jan,8\\n")',
          files: {'cijfers.csv': csv},
        );

        expect(untouched.writtenFiles, isEmpty);
        expect(appended.writtenFiles.single.path, 'cijfers.csv');
        expect(appended.writtenFiles.single.text, '${csv}Jan,8\n');
        expect(appended.writtenFiles.single.changed, isTrue);
      });

      test('the harness\'s own main.py is never among them', () async {
        final result = await attempt(code: 'print(1)');

        expect(result.writtenFiles, isEmpty);
      });

      test('a file the program never closed is read back whole', () async {
        // `python main.py` flushes it on the way out, so a student's own
        // machine shows the text; an empty file here would contradict that.
        final result = await attempt(
          code: 'f = open("open.txt", "w")\nf.write("nog open")\n',
          validator: 'assert open("open.txt").read() == "nog open", "the checks see it whole too"',
        );

        expect(result.writtenFiles.single.text, 'nog open');
        expect(result.passed, isTrue);
      });

      test('a file only the checks write is not the program\'s', () async {
        final result = await attempt(code: 'print(1)', validator: 'open("check.txt", "w").write("x")');

        expect(result.writtenFiles, isEmpty);
      });

      test('a file that is not text comes back without any', () async {
        final result = await attempt(code: 'open("data.bin", "wb").write(bytes([0, 159, 146, 150]))');

        expect(result.writtenFiles.single.text, isNull);
        expect(result.writtenFiles.single.size, 4);
      });

      test('a large file is cut short, and says so', () async {
        final result = await attempt(code: 'open("groot.txt", "w").write("x" * 300000)');
        final file = result.writtenFiles.single;

        expect(file.size, 300000);
        expect(file.truncated, isTrue);
        expect(file.text!.length, lessThanOrEqualTo(64 * 1024));
        expect(file.text, isNotEmpty);
      });

      test('a program that changes directory does not hide what it wrote', () async {
        final result = await attempt(
          code: 'import os\nos.mkdir("sub")\nos.chdir("sub")\nopen("hier.txt", "w").write("1")',
          validator: 'assert open("sub/hier.txt").read() == "1", "the checks start where the program did"',
        );

        expect(result.writtenFiles.single.path, 'sub/hier.txt');
        expect(result.passed, isTrue);
      });

      test('importing a module from the working directory leaves no bytecode', () async {
        final result = await attempt(
          code: 'open("helper.py", "w").write("X = 1\\n")\nimport helper\nprint(helper.X)',
        );

        expect(result.output, '1\n');
        expect(result.writtenFiles.map((file) => file.path), ['helper.py']);
      });

      test('more files than are listed says so', () async {
        final result = await attempt(code: 'for i in range(60):\n    open(f"f{i:02}.txt", "w").write("x")');

        expect(result.writtenFiles, hasLength(50));
        expect(result.filesCut, isTrue);
      });

      test('a cap that falls in the files costs the files, never the verdict', () async {
        // Close to the cap already, the way a long run's output would be.
        final raw = await runOnHost(
          PythonAttemptRunner.buildProgram(
            code: 'print("y" * 200000)\nopen("uit.txt", "w").write("z" * 60000)',
            validator: 'assert len(output) == 200000',
          ),
        );
        final bytes = utf8.encode(raw.stdout);
        final capped = utf8.decode(bytes.take(PythonAttemptRunner.outputCap).toList(), allowMalformed: true);
        final result = PythonAttemptRunner.parseResult(
          PythonResult(stdout: capped, stderr: raw.stderr, truncated: bytes.length > PythonAttemptRunner.outputCap),
        );

        expect(result.passed, isTrue);
        expect(result.output, hasLength(200001));
        expect(result.truncated, isFalse, reason: 'the verdict holds the whole output');
        expect(bytes.length, lessThanOrEqualTo(PythonAttemptRunner.outputCap), reason: 'the files fit the room left');
        expect(result.writtenFiles.single.truncated, isTrue);
      });
    });

    // `program` reads the source as a tree. See docs/lesson-format.md.
    group('the check library', () {
      test('finds a call anywhere, and is not fooled by the name in a string', () async {
        expect(
          (await attempt(
            code: 'def groet():\n    print("hoi")\n\ngroet()',
            validator: 'assert program.calls("print")',
          )).passed,
          isTrue,
          reason: 'a call in a function body is still a call',
        );
        expect(
          (await attempt(
            code: 's = "print(42)"',
            validator: 'assert program.calls("print"), "geen print"',
          )).checkMessage,
          'geen print',
          reason: 'the substring check the library replaces would have passed this',
        );
      });

      test('with_args is exact, so it separates 42 from "42" and from 42.0', () async {
        const validator = 'assert program.calls("print").with_args(42), "print 42"';

        expect((await attempt(code: 'print(42)', validator: validator)).passed, isTrue);
        expect((await attempt(code: 'print("42")', validator: validator)).checkMessage, 'print 42');
        expect((await attempt(code: 'print(42.0)', validator: validator)).checkMessage, 'print 42');
      });

      test('with_args(anything) counts arguments, it does not count arguments seen', () async {
        // The trap in every pattern language that matches one argument at a
        // time: `print("a", b)` must not read as a call with one thing.
        const validator = 'assert program.calls("print").with_args(anything).times(1), "een ding"';

        expect((await attempt(code: 'print("a")', validator: validator)).passed, isTrue);
        expect((await attempt(code: 'print("a", "b")', validator: validator)).checkMessage, 'een ding');
      });

      test('the matchers cover text, numbers, names and nested calls', () async {
        const validator = 'assert program.calls("print").with_args(a_string, a_variable("naam")), "groet"\n'
            'assert program.calls("print").with_args(a_string, a_call(".upper")), "in hoofdletters"\n'
            'assert program.calls("print").with_args(a_call("round")), "rond af"\n'
            'assert program.calls("round").with_args(a_number, 2), "twee decimalen"\n'
            'assert program.assigns("naam").to(a_string), "bewaar een naam"\n'
            'assert not program.uses("for"), "geen lus nodig"\n';
        final result = await attempt(
          code: 'naam = "sander"\n'
              'print("Hallo", naam)\n'
              'print("Hallo", naam.upper())\n'
              'print(round(3.14159, 2))',
          validator: validator,
        );

        expect(result.passed, isTrue, reason: result.checkMessage ?? result.programError ?? '');
      });

      test('a negative literal is a number, not a unary minus over one', () async {
        final result = await attempt(
          code: 'print(-1)',
          validator: 'assert program.calls("print").with_args(-1)',
        );

        expect(result.passed, isTrue);
      });

      test('the tree sees a branch the run never took', () async {
        // The whole reason this is not another check on `output`. `input()`
        // stands in a branch that never runs because attempt() feeds no stdin,
        // which is exactly the kind of code only the tree can reach.
        final result = await attempt(
          code: 'if False:\n    naam = input("Naam? ")\nprint("wel")',
          validator: 'assert program.calls("print").times(1), "een print"\n'
              'assert program.calls("input").with_args(a_string), "vraag iets"\n',
        );

        expect(result.passed, isTrue, reason: result.checkMessage ?? result.programError ?? '');
      });

      test('an unknown construct names itself instead of quietly failing', () async {
        final result = await attempt(code: 'x = 1', validator: 'program.uses("forr")');

        expect(result.checkMessage, contains("No such construct 'forr'"));
        expect(result.checkMessage, contains('Known:'));
      });

      test('allow_only refuses everything the step has not taught', () async {
        // What an early print step wants: calls, and nothing else.
        const validator = 'program.allow_only("call")';

        expect((await attempt(code: 'print(42)\nprint(3.14)', validator: validator)).passed, isTrue);
        expect(
          (await attempt(code: '"""My program."""\nprint(42)', validator: validator)).passed,
          isTrue,
          reason: 'a docstring is not a construct a lesson teaches',
        );

        for (final entry in {
          'if True:\n    print(1)': '`if` is not allowed',
          'while False:\n    print(1)': '`while` is not allowed',
          'for i in range(3):\n    print(i)': '`for` is not allowed',
          'def f():\n    print(1)\n\nf()': '`def` is not allowed',
          'import math\nprint(1)': '`import` is not allowed',
          'x = 1\nprint(x)': 'an assignment is not allowed',
          'print(1 if True else 2)': '`if` is not allowed',
        }.entries) {
          expect(
            (await attempt(code: entry.key, validator: validator)).checkMessage,
            contains(entry.value),
            reason: entry.key,
          );
        }
      });

      test('allow_only widens by naming more, and a nested call stays a detail', () async {
        const validator = 'program.allow_only("call", "assignment")';

        expect((await attempt(code: 'x = round(3.14159, 2)\nprint(x)', validator: validator)).passed, isTrue);
        expect(
          (await attempt(code: 'x = 1\nif x:\n    print(x)', validator: validator)).checkMessage,
          contains('`if` is not allowed'),
        );
      });

      test('disallow bans a group, and names the earliest one written', () async {
        expect(
          (await attempt(
            code: 'while False:\n    pass\nif True:\n    pass',
            validator: 'program.disallow("control-flow")',
          )).checkMessage,
          contains('`while` is not allowed'),
          reason: 'ast.walk is breadth-first, so the message must sort by position',
        );
        expect((await attempt(code: 'print(1)', validator: 'program.disallow("loops")')).passed, isTrue);
      });

      test('a construct is found however deep it is buried', () async {
        // ast.walk is iterative, so depth costs nothing and hides nothing.
        const depth = 20;
        final buried = StringBuffer('def f():\n');
        for (var i = 0; i < depth; i++) {
          buried.write('${'    ' * (i + 1)}if True:\n');
        }
        buried.write('${'    ' * (depth + 1)}while True:\n${'    ' * (depth + 2)}pass\n');

        final result = await attempt(
          code: '${buried}print(1)',
          validator: 'program.disallow("loops")',
        );

        expect(result.checkMessage, contains('`while` is not allowed'));
      });

      test('the author\'s own message replaces the English placeholder', () async {
        final result = await attempt(
          code: 'for i in range(3):\n    print(i)',
          validator: 'program.allow_only("call", message="Los dit op zonder lus.")',
        );

        expect(result.checkMessage, 'Los dit op zonder lus.');
        expect(
          result.disallowedConstruct,
          isNull,
          reason: 'an authored message is already in the lesson\'s language',
        );
      });

      test('an unmessaged refusal travels as a name for Dart to say', () async {
        final refused = await attempt(code: 'x = 1', validator: 'program.allow_only("call")');

        expect(refused.disallowedConstruct, 'assignment');
        expect(
          refused.checkMessage,
          contains('an assignment is not allowed'),
          reason: 'the English sentence stays, for try_lesson and any other '
              'reader with no localizations',
        );

        expect(
          (await attempt(code: 'if 1:\n    print(1)', validator: 'program.disallow("if")'))
              .disallowedConstruct,
          'if',
        );
      });

      test('an ordinary failed check carries no construct', () async {
        final result = await attempt(code: 'print(1)', validator: 'raise Exception("nee")');

        expect(result.checkMessage, 'nee');
        expect(result.disallowedConstruct, isNull);
      });

      test('the library binds nothing beyond its own __all__', () async {
        // `ast` is the library's business, not a name lesson authors may lean on.
        final result = await attempt(code: 'x = 1', validator: 'ast.parse("x")');

        expect(result.checkMessage, contains('ast'));
      });
    });

    // Real validators, written the way an author writes them, against the
    // answers they expect. The suite's own lesson rather than a shipped one, so
    // the course can change without this breaking.
    group('the fixture lesson', () {
      late Lesson lesson;

      setUp(() {
        lesson = Lesson.parse(File('test/fixtures/lesson.md').readAsStringSync());
      });

      test('"Print it yourself" accepts a print and rejects an empty program', () async {
        final section = lesson.sections[1];

        expect((await attempt(code: 'print("hoi")', validator: section.validator)).passed, isTrue);
        expect((await attempt(code: '', validator: section.validator)).checkMessage, contains('print'));
        expect((await attempt(code: 'print("")', validator: section.validator)).checkMessage, contains('non-empty'));
      });

      test('"Printing different values" accepts 42 then 3.14', () async {
        final section = lesson.sections[2];

        expect((await attempt(code: 'print(42)\nprint(3.14)', validator: section.validator)).passed, isTrue);
        expect((await attempt(code: 'print(3.14)\nprint(42)', validator: section.validator)).passed, isFalse);
      });

      test('"Printing different values" rejects quoted numbers', () async {
        // The output is identical, so only reading the source catches this.
        final section = lesson.sections[2];

        for (final code in ['print("42")\nprint("3.14")', "print('42')\nprint(3.14)"]) {
          final result = await attempt(code: code, validator: section.validator);
          expect(result.passed, isFalse, reason: code);
          expect(result.checkMessage, contains('quotes'), reason: code);
        }
      });

      test('"Printing different values" rejects a comma as the decimal separator', () async {
        final section = lesson.sections[2];

        // print(3,14) is legal Python and prints "3 14", so it needs its own
        // check rather than a generic output mismatch.
        for (final code in ['print(42)\nprint(3,14)', 'print(42)\nprint(3, 14)']) {
          final result = await attempt(code: code, validator: section.validator);
          expect(result.passed, isFalse, reason: code);
          expect(result.checkMessage, contains('decimal'), reason: code);
        }
      });

      test('"Print it yourself" fences the step off at function calls', () async {
        final section = lesson.sections[1];

        // The substring check this replaced passed on the first of these and
        // could not see the second at all.
        for (final code in ['s = "print(42)"', 'naam = "Sander"\nprint(naam)']) {
          final result = await attempt(code: code, validator: section.validator);
          expect(result.passed, isFalse, reason: code);
          expect(
            result.disallowedConstruct,
            'assignment',
            reason: 'travels as a name so the app says it in the reader\'s language',
          );
        }

        expect(
          (await attempt(code: 'if True:\n    print("hoi")', validator: section.validator))
              .disallowedConstruct,
          'if',
        );
      });

      test('"Print it yourself" asks for text, which a number is not', () async {
        final section = lesson.sections[1];

        expect((await attempt(code: 'print("hoi")', validator: section.validator)).passed, isTrue);
        expect(
          (await attempt(code: 'print(42)', validator: section.validator)).checkMessage,
          contains('quotes'),
        );
      });

      test('"Printing different values" reads the quotes as a tree, not a substring', () async {
        final section = lesson.sections[2];

        // A number in a comment, or a string that merely mentions one, is not a
        // quoted number. The old `'"42"' in code` check called both mistakes.
        expect(
          (await attempt(code: 'print(42)  # not "42"\nprint(3.14)', validator: section.validator)).passed,
          isTrue,
        );
        expect(
          (await attempt(code: 'print(42)\nprint(round(3.14159, 2))', validator: section.validator)).passed,
          isTrue,
          reason: 'the value is what is asked for; how it was reached is not',
        );
      });

      test('the fixture\'s starter code does not yet pass', () async {
        final section = lesson.sections[2];
        final result = await attempt(code: section.starter!, validator: section.validator);

        expect(result.passed, isFalse, reason: 'print(...) is a placeholder the student must replace');
      });
    });
  }, skip: hasPython3 ? false : 'python3 is not on PATH');
}
