import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/models/money.dart';

void main() {
  group('Money', () {
    test('stores minor units and converts from major units with rounding',
        () {
      expect(Money.fromMajor(850.5).minor, 85050);
      // 0.1 + 0.2 is not exactly 0.3 as a double; Money rounds it correctly.
      expect(Money.fromMajor(0.1 + 0.2).minor, 30);
      expect(Money.fromMajor(19.999).minor, 2000);
      expect(const Money(85050).major, 850.5);
    });

    test('operators +, -, unary - and * work like normal arithmetic', () {
      const Money a = Money(1000);
      const Money b = Money(250);
      expect(a + b, const Money(1250));
      expect(a - b, const Money(750));
      expect(-a, const Money(-1000));
      expect(b * 3, const Money(750));
      expect((b - a).isNegative, isTrue);
      expect(const Money.zero().isZero, isTrue);
    });

    test('mixing currencies throws', () {
      expect(
        () => const Money(100) + const Money(100, currency: 'USD'),
        throwsArgumentError,
      );
    });

    test('allocate() never loses or invents a paisa', () {
      final List<Money> parts = const Money(10000).allocate(3);
      expect(parts.map((Money m) => m.minor), <int>[3334, 3333, 3333]);
      expect(parts.fold<int>(0, (int s, Money m) => s + m.minor), 10000);

      final List<Money> negative = const Money(-100).allocate(3);
      expect(negative.fold<int>(0, (int s, Money m) => s + m.minor), -100);

      expect(() => const Money(100).allocate(0), throwsArgumentError);
    });

    test('value equality, ordering and toString', () {
      expect(const Money(500), const Money(500));
      expect(const Money(500) == const Money(500, currency: 'USD'), isFalse);
      expect(const Money(100).compareTo(const Money(200)), lessThan(0));
      expect(const Money(200) > const Money(100), isTrue);
      expect(const Money(100) < const Money(200), isTrue);
      expect(const Money(100) >= const Money(100), isTrue);
      expect(const Money(100) <= const Money(99), isFalse);
      expect(const Money(85050).toString(), 'NPR 850.50');
      expect(const Money(-5).toString(), 'NPR -0.05');
    });
  });
}
