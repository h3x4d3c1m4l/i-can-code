// Runs one section of a lesson file through the real validation harness, so a
// lesson can be written and checked without the app.
//
// Uses the machine's own `python3`, not the `wasm32-wasi` CPython the app ships.
// The harness program is identical; only the interpreter version differs, so
// check `python3 --version` before trusting a result that turns on a language
// feature.
//
//   dart run tool/try_lesson.dart <lesson.md>
//   dart run tool/try_lesson.dart <lesson.md> <section>
//   dart run tool/try_lesson.dart <lesson.md> <section> --code 'print(42)'
//   dart run tool/try_lesson.dart <lesson.md> <section> --answer answer.py
//
// With no `--code` or `--answer`, the section's own starter block is run.
import 'dart:convert';
import 'dart:io';

import 'package:i_can_code/services/lessons/includes.dart';
import 'package:i_can_code/services/lessons/lesson.dart';
import 'package:i_can_code/services/python/python_attempt_runner.dart';
import 'package:i_can_code/services/python/python_runtime.dart';
import 'package:i_can_code/services/python/section_attempt.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    _bail('usage: dart run tool/try_lesson.dart <lesson.md> [section] [--code <src> | --answer <file>]');
    return;
  }

  final file = File(args.first);
  if (!file.existsSync()) {
    _bail('No such lesson: ${args.first}', code: 66);
    return;
  }

  final Lesson lesson;
  try {
    lesson = Lesson.parse(
      resolveIncludes(
        file.readAsStringSync(),
        // Absolute, so an include that climbs has a directory to climb into.
        path: file.absolute.path.replaceAll(r'\', '/'),
        read: (path) => File(path).existsSync() ? File(path).readAsStringSync() : null,
      ),
    );
  } on FormatException catch (error) {
    _bail('${args.first} does not parse: ${error.message}', code: 65);
    return;
  }

  final positional = args.skip(1).where((a) => !a.startsWith('--')).toList();
  if (positional.isEmpty) {
    _listSections(lesson);
    return;
  }

  final index = int.tryParse(positional.first);
  if (index == null || index < 0 || index >= lesson.sections.length) {
    _listSections(lesson);
    _bail('Section must be 0..${lesson.sections.length - 1}.');
    return;
  }

  final section = lesson.sections[index];
  // Two more kinds run, and neither has a starter block. A predict-output step
  // runs the lesson's own program — its output is the answer key, and the file
  // states none. An order-lines step runs the author's own order, which is what
  // proves the intended answer actually passes the validator beside it.
  if (!section.kind.runsCode) {
    _bail('Section $index ("${section.title}") is ${section.kind.name} — there is nothing to run.');
    return;
  }

  if (section.run == SectionRun.pytest &&
      Process.runSync('python3', ['-c', 'import pytest']).exitCode != 0) {
    _bail('Section $index runs pytest, which python3 cannot import. Install it with: pip install pytest==9.1.1');
    return;
  }

  final code = _readCode(args) ?? section.starter ?? section.program ?? section.lines.join('\n');
  await _report(section, code, args);
}

void _listSections(Lesson lesson) {
  stdout
    ..writeln('${lesson.title}  (id: ${lesson.id})')
    ..writeln();
  for (final (index, section) in lesson.sections.indexed) {
    // A match-pairs board has no validator to run but is still work, so it is
    // reported by what it holds rather than by what it lacks.
    final runnable = switch (section.kind) {
      final kind when kind.isAssignment => '',
      SectionKind.matchPairs => '   (${section.pairs.length} pairs)',
      SectionKind.predictOutput => '   (predict its output)',
      SectionKind.orderLines =>
        '   (${section.lines.length} lines'
            '${section.distractors.isEmpty ? '' : ' + ${section.distractors.length} distractors'})',
      _ => '   (nothing to run)',
    };
    final optional = section.optional ? '  [verdieping]' : '';
    final files = section.files.isEmpty ? '' : '   [${section.files.keys.join(', ')}]';
    stdout.writeln('  $index  ${section.kind.name.padRight(16)} ${section.title}$optional$runnable$files');
  }
  if (lesson.hasQuiz) {
    stdout
      ..writeln()
      ..writeln('End quiz:');
    for (final question in lesson.quiz) {
      final right = switch (question.kind) {
        QuizKind.choice => question.choices[question.rightChoice!],
        QuizKind.answer => question.accepted.join(' | '),
      };
      final about = question.about == null ? '' : '   (about ${question.about})';
      stdout
        ..writeln('  ${question.id}  ${question.kind.type.padRight(12)} ${question.title}$about')
        ..writeln('      right: $right');
    }
  }
  stdout
    ..writeln()
    ..writeln('Run one with:  dart run tool/try_lesson.dart <lesson.md> <section> --code \'print("hi")\'');
}

String? _readCode(List<String> args) {
  for (final (flag, isPath) in const [('--code', false), ('--answer', true)]) {
    final at = args.indexOf(flag);
    if (at == -1) continue;
    if (at + 1 >= args.length) {
      _bail('$flag needs a value.');
      throw StateError('unreachable');
    }
    final value = args[at + 1];
    return isPath ? File(value).readAsStringSync() : value.replaceAll(r'\n', '\n');
  }
  return null;
}

Future<void> _report(LessonSection section, String code, List<String> args) async {
  // `Process.start` rather than `runSync`, which cannot redirect standard input
  // at all. Both pipes are drained concurrently so a program that fills one
  // while nothing reads the other cannot deadlock.
  // Run as main.py in its own directory, the way the browser worker does, so a
  // traceback here quotes the same lines the student will see.
  final dir = Directory.systemTemp.createTempSync('try_lesson_');
  File('${dir.path}/main.py').writeAsStringSync(
    PythonAttemptRunner.buildProgram(
      code: code,
      validator: section.validator,
      files: section.files,
      mode: section.runMode,
      fileName: section.fileName,
    ),
  );
  final process = await Process.start('python3', ['main.py'], workingDirectory: dir.path);
  process.stdin.write(section.stdin ?? '');
  await process.stdin.close();
  final streams = await Future.wait([
    process.stdout.transform(utf8.decoder).join(),
    process.stderr.transform(utf8.decoder).join(),
  ]);
  final result = PythonAttemptRunner.parseResult(
    PythonResult(stdout: streams[0], stderr: streams[1], exitCode: await process.exitCode),
  );
  dir.deleteSync(recursive: true);

  stdout.writeln('── ${section.title}  [${section.kind.name}]');
  if (section.stdin case final String scripted) {
    // The line count, because scripting two lines for a program that reads three
    // is the mistake that reaches a student as an EOFError.
    final lines = scripted.trimRight().split('\n');
    stdout
      ..writeln()
      ..writeln('stdin (${lines.length} line${lines.length == 1 ? '' : 's'}):')
      ..writeln(_indent(scripted.trimRight()));
  }
  for (final MapEntry(key: name, value: text) in section.files.entries) {
    final lines = text.isEmpty ? 0 : text.trimRight().split('\n').length;
    stdout
      ..writeln()
      ..writeln('file $name ($lines line${lines == 1 ? '' : 's'}):')
      ..writeln(_indent(text.trimRight().isEmpty ? '(empty)' : text.trimRight()));
  }
  stdout
    ..writeln()
    ..writeln('code:')
    ..writeln(_indent(code.trimRight().isEmpty ? '(empty)' : code.trimRight()))
    ..writeln()
    ..writeln('output:')
    ..writeln(_indent(result.output.trimRight().isEmpty ? '(nothing)' : result.output.trimRight()))
    ..writeln();
  for (final file in result.writtenFiles) {
    // What the student finds under the output, so an author can see a step that
    // writes a file did write the one the prose asks for.
    final flags = [
      if (file.changed) 'changed' else 'new',
      '${file.size} bytes',
      if (file.truncated) 'cut short',
      if (file.text == null) 'not text',
    ];
    stdout
      ..writeln('wrote ${file.path} (${flags.join(', ')}):')
      ..writeln(_indent(file.text?.trimRight() ?? '(not shown)'))
      ..writeln();
  }
  if (result.filesCut) stdout.writeln('(more files were written than are listed)\n');

  if (result.tests.isNotEmpty) {
    stdout.writeln('tests:');
    for (final test in result.tests) {
      stdout.writeln('  ${test.kind.name.padRight(8)} ${test.name}${test.message == null ? '' : '  — ${test.message}'}');
    }
    stdout.writeln();
  }

  if (result.programError case final String error) {
    stdout
      ..writeln('CRASHED — the student sees their own traceback:')
      ..writeln(_indent(error.trimRight()));
  } else if (result.testsProblem case final TestsProblem problem) {
    stdout.writeln('FAILED  — ${problem == TestsProblem.none ? 'pytest collected no tests' : 'not every test passes'}');
  } else if (result.checkMessage case final String message) {
    stdout.writeln('FAILED  — "$message"');
  } else if (section.kind == SectionKind.orderLines && _readCode(args) == null) {
    stdout.writeln('PASSED  — the author\'s own order, which is what the student has to rebuild');
  } else if (section.kind == SectionKind.predictOutput) {
    // There is no validator here, so "passed" only means the program ran. What
    // an author is checking is the output above: it is what the student's
    // prediction gets held against, and nothing else states it.
    stdout.writeln('RAN     — the output above is what the prediction is matched against');
  } else {
    stdout.writeln('PASSED');
  }

  exitCode = result.passed ? 0 : 1;
}

/// Reports a usage problem. Sets [exitCode] rather than calling `exit`, which
/// can kill the process before buffered output is flushed.
void _bail(String message, {int code = 64}) {
  stderr.writeln(message);
  exitCode = code;
}

String _indent(String text) => text.split('\n').map((line) => '    $line').join('\n');
