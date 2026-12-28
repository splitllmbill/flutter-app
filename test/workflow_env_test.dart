import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `.env` is a bundled pubspec asset and is git-ignored, so a CI job that runs
/// `flutter build` without writing one first dies with "No file or variants
/// found for asset: .env" — three minutes into a Gradle build, which is a long
/// way to go to learn that. This walks the workflows and checks every build job
/// creates it.
void main() {
  final workflows = Directory('.github/workflows')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.yml') || f.path.endsWith('.yaml'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('there are workflows to check', () {
    expect(workflows, isNotEmpty);
  });

  for (final file in workflows) {
    final jobs = _jobs(file.readAsStringSync());

    for (final job in jobs.entries) {
      if (!job.value.contains('flutter build')) continue;

      test('${file.uri.pathSegments.last}: job "${job.key}" writes .env before '
          'it builds', () {
        final buildAt = job.value.indexOf('flutter build');
        final before = job.value.substring(0, buildAt);
        expect(
          before.contains('> .env') || before.contains('.env.example .env') ||
              before.contains('scripts/write_ci_env.py'),
          isTrue,
          reason: 'Add a step that writes .env (from repo variables, falling '
              'back to .env.example) before the build step.',
        );
      });
    }
  }
}

/// Splits a workflow into `{job id: job body}`. Enough of a parser for the one
/// question above; it relies on the two-space indent that job ids sit at.
Map<String, String> _jobs(String yaml) {
  final lines = yaml.split('\n');
  final jobsAt = lines.indexWhere((l) => l.startsWith('jobs:'));
  if (jobsAt < 0) return {};

  final jobs = <String, String>{};
  final jobId = RegExp(r'^  ([A-Za-z0-9_-]+):\s*$');
  String? current;
  final body = StringBuffer();

  void flush() {
    final id = current;
    if (id != null) jobs[id] = body.toString();
    body.clear();
  }

  for (final line in lines.skip(jobsAt + 1)) {
    // A non-indented line ends the jobs: block.
    if (line.trim().isNotEmpty && !line.startsWith(' ')) break;
    final match = jobId.firstMatch(line);
    if (match != null) {
      flush();
      current = match.group(1);
    } else if (current != null) {
      body.writeln(line);
    }
  }
  flush();
  return jobs;
}
