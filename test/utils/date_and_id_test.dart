import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/utils/date_utils.dart';
import 'package:voiceledger/utils/id_generator.dart';

void main() {
  group('DbDate', () {
    test('always writes the same length, so text order = date order', () {
      final String a = DbDate.format(
        DateTime.utc(2026, 11, 30, 8, 0, 0, 0, 123), // has microseconds
      );
      final String b = DbDate.format(DateTime.utc(2026, 11, 30, 8, 0, 0, 1));
      expect(a.length, b.length);
      expect(a.compareTo(b), lessThan(0)); // a is earlier than b
      expect(a, '2026-11-30T08:00:00.000Z');
    });

    test('parse(format(x)) gives the same moment back', () {
      final DateTime local = DateTime(2026, 2, 28, 23, 59, 59, 999);
      expect(DbDate.parse(DbDate.format(local)), local);
    });
  });

  group('CalendarUtils', () {
    test('month keys are zero-padded', () {
      expect(CalendarUtils.monthKey(DateTime(2026, 3, 9)), '2026-03');
    });

    test('daysInMonth handles leap years and 30/31-day months', () {
      expect(CalendarUtils.daysInMonth(DateTime(2024, 2)), 29); // leap
      expect(CalendarUtils.daysInMonth(DateTime(2026, 2)), 28);
      expect(CalendarUtils.daysInMonth(DateTime(2000, 2)), 29); // ÷400
      expect(CalendarUtils.daysInMonth(DateTime(2100, 2)), 28); // ÷100
      expect(CalendarUtils.daysInMonth(DateTime(2026, 4)), 30);
      expect(CalendarUtils.daysInMonth(DateTime(2026, 12)), 31);
    });

    test('day and month boundaries (end is exclusive)', () {
      final DateTime d = DateTime(2026, 12, 31, 18);
      expect(CalendarUtils.startOfDay(d), DateTime(2026, 12, 31));
      expect(CalendarUtils.endOfDay(d), DateTime(2027));
      expect(CalendarUtils.startOfMonth(d), DateTime(2026, 12));
      expect(CalendarUtils.endOfMonth(d), DateTime(2027));
    });
  });

  group('IdGenerator', () {
    final RegExp v4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    test('creates valid version-4 UUIDs', () {
      final IdGenerator ids = IdGenerator();
      for (int i = 0; i < 100; i++) {
        expect(ids.uuidV4(), matches(v4));
      }
    });

    test('1000 UUIDs are all different', () {
      final IdGenerator ids = IdGenerator();
      final Set<String> seen = <String>{
        for (int i = 0; i < 1000; i++) ids.uuidV4(),
      };
      expect(seen, hasLength(1000));
    });

    test('a seeded Random gives repeatable ids (useful in tests)', () {
      expect(
        IdGenerator(random: Random(1)).uuidV4(),
        IdGenerator(random: Random(1)).uuidV4(),
      );
    });
  });
}
