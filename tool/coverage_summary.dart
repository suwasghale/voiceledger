// Prints a readable summary of `coverage/lcov.info` (made by
// `flutter test --coverage`): total line coverage, coverage per folder,
// and the least-covered files. Windows has no `genhtml`, so this small
// script replaces it.
//
//   dart run tool/coverage_summary.dart            # summary
//   dart run tool/coverage_summary.dart --min 90   # exit code 1 below 90 %
//
// The lcov format: `SF:<file>` starts a file, `LF:` = lines found,
// `LH:` = lines hit, `end_of_record` ends the file.
// https://github.com/linux-test-project/lcov/blob/master/man/geninfo.1
import 'dart:io';

void main(List<String> args) {
  final int minIndex = args.indexOf('--min');
  final double? minimum = minIndex >= 0 && minIndex + 1 < args.length
      ? double.tryParse(args[minIndex + 1])
      : null;

  final File file = File('coverage/lcov.info');
  if (!file.existsSync()) {
    stderr.writeln(
      'No coverage/lcov.info – run `flutter test --coverage` first.',
    );
    exit(2);
  }

  // file path → (found, hit)
  final Map<String, ({int found, int hit})> files =
      <String, ({int found, int hit})>{};
  String? current;
  int found = 0, hit = 0;
  for (final String line in file.readAsLinesSync()) {
    if (line.startsWith('SF:')) {
      current = line.substring(3).replaceAll(r'\', '/');
    } else if (line.startsWith('LF:')) {
      found = int.parse(line.substring(3));
    } else if (line.startsWith('LH:')) {
      hit = int.parse(line.substring(3));
    } else if (line == 'end_of_record' && current != null) {
      files[current] = (found: found, hit: hit);
      current = null;
    }
  }

  String pct(int h, int f) =>
      f == 0 ? '  -  ' : '${(100 * h / f).toStringAsFixed(1)}%';

  // Totals per top folder under lib/, e.g. lib/screens, lib/data.
  final Map<String, ({int found, int hit})> folders =
      <String, ({int found, int hit})>{};
  int totalFound = 0, totalHit = 0;
  for (final MapEntry<String, ({int found, int hit})> e in files.entries) {
    final List<String> parts = e.key.split('/');
    final String folder = parts.length > 2
        ? '${parts[0]}/${parts[1]}'
        : parts[0];
    final ({int found, int hit}) old = folders[folder] ?? (found: 0, hit: 0);
    folders[folder] = (
      found: old.found + e.value.found,
      hit: old.hit + e.value.hit,
    );
    totalFound += e.value.found;
    totalHit += e.value.hit;
  }

  stdout.writeln('Line coverage per folder');
  for (final String folder in folders.keys.toList()..sort()) {
    final ({int found, int hit}) f = folders[folder]!;
    stdout.writeln(
      '  ${pct(f.hit, f.found).padLeft(6)}  ${'${f.hit}/${f.found}'.padLeft(9)}  $folder',
    );
  }

  stdout.writeln('\nLeast covered files');
  final List<MapEntry<String, ({int found, int hit})>> sorted =
      files.entries
          .where(
            (MapEntry<String, ({int found, int hit})> e) => e.value.found > 0,
          )
          .toList()
        ..sort(
          (
            MapEntry<String, ({int found, int hit})> a,
            MapEntry<String, ({int found, int hit})> b,
          ) => (a.value.hit / a.value.found).compareTo(
            b.value.hit / b.value.found,
          ),
        );
  for (final MapEntry<String, ({int found, int hit})> e in sorted.take(8)) {
    stdout.writeln('  ${pct(e.value.hit, e.value.found).padLeft(6)}  ${e.key}');
  }

  final double total = totalFound == 0 ? 0 : 100 * totalHit / totalFound;
  stdout.writeln(
    '\nTOTAL ${total.toStringAsFixed(1)}% ($totalHit of $totalFound lines, '
    '${files.length} files)',
  );

  if (minimum != null && total < minimum) {
    stderr.writeln(
      'Coverage ${total.toStringAsFixed(1)}% is below --min $minimum%',
    );
    exit(1);
  }
}
