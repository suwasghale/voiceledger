import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/seed_data.dart';
import 'package:voiceledger/models/category.dart';
import 'package:voiceledger/models/parsed_expense.dart';
import 'package:voiceledger/parser/expense_parser.dart';
import 'package:voiceledger/parser/text_normalizer.dart';

/// Parser tests: one sentence in, expected expenses out.
///
/// Every case is written as data in a table (`_Case`), so adding a new
/// sentence is one line. Rs amounts are written in rupees for readability
/// and compared in paisa.
void main() {
  // The seed categories with ids 1..9, like a fresh database.
  final List<Category> categories = <Category>[
    for (int i = 0; i < SeedData.categories.length; i++)
      SeedData.categories[i].copyWith(id: i + 1),
  ];
  final DateTime now = DateTime(2026, 11, 30, 14, 5);
  final ExpenseParser parser = ExpenseParser(
    categories: categories,
    clock: () => now,
  );

  /// Shortcut: parse and return the list.
  List<ParsedExpense> parse(String s) => parser.parse(s);

  test('an explicit zero before a multiplier stays zero', () {
    expect(TextNormalizer.normalize('0 thousand'), '0');
    expect(TextNormalizer.normalize('zero hundred'), '0');
  });

  group('the two examples from the brief', () {
    test('"Paid 850 for lunch and coffee, split with Aarav"', () {
      final ParsedExpense e = parse(
        'Paid 850 for lunch and coffee, split with Aarav',
      ).single;
      expect(e.amount.minor, 85000);
      expect(e.description, 'lunch and coffee');
      expect(e.category.name, 'Food');
      expect(e.splitWith, <String>['Aarav']);
      expect(e.paidBy, isNull);
      expect(e.isRecurring, isFalse);
      expect(e.date, now);
    });

    test('"Spent 1200 on groceries and 300 on taxi" → two expenses', () {
      final List<ParsedExpense> list = parse(
        'Spent 1200 on groceries and 300 on taxi',
      );
      expect(list, hasLength(2));
      expect(list[0].amount.minor, 120000);
      expect(list[0].description, 'groceries');
      expect(list[0].category.name, 'Groceries');
      expect(list[1].amount.minor, 30000);
      expect(list[1].description, 'taxi');
      expect(list[1].category.name, 'Transport');
    });
  });

  // ------------------------------------------------------------------
  // Table of single-item sentences:
  // sentence, amount in rupees, description, category name.
  // ------------------------------------------------------------------
  const List<_Case> singleItems = <_Case>[
    // amount formats
    _Case('12 thousand five hundred rent', 12500, 'rent', 'Rent'),
    _Case('12 hajar 5 saya taxi', 12500, 'taxi', 'Transport'),
    _Case('1.5 thousand fifty taxi', 1550, 'taxi', 'Transport'),
    _Case('1,200 for groceries', 1200, 'groceries', 'Groceries'),
    _Case('rs 300 taxi', 300, 'taxi', 'Transport'),
    _Case('Rs. 450 for momo', 450, 'momo', 'Food'),
    _Case('300 rupees on bus', 300, 'bus', 'Transport'),
    _Case('Rs300 coffee', 300, 'coffee', 'Food'),
    _Case('NPR 2500 electricity bill', 2500, 'electricity bill', 'Bills'),
    _Case('₨ 80 tea', 80, 'tea', 'Food'),
    _Case('paid 1,200.75 for groceries', 1200.75, 'groceries', 'Groceries'),
    _Case('spent rs 50.5 on tea', 50.5, 'tea', 'Food'),
    _Case('Paid 99.50 for Netflix', 99.5, 'netflix', 'Entertainment'),
    _Case('500/- for medicine', 500, 'medicine', 'Health'),
    // multipliers and number words
    _Case('1.5k on shoes', 1500, 'shoes', 'Shopping'),
    _Case('2k for the gym', 2000, 'gym', 'Health'),
    _Case('2 thousand for medicine', 2000, 'medicine', 'Health'),
    _Case('five hundred for movie tickets', 500, 'movie tickets',
        'Entertainment'),
    _Case('two hundred and fifty for tea', 250, 'tea', 'Food'),
    _Case('1,00,000 for a flight', 100000, 'flight', 'Transport'),
    _Case('1.5 lakh rent', 150000, 'rent', 'Rent'),
    // choosing the right number
    _Case('bought 2 coffees for 300', 300, '2 coffees', 'Food'),
    _Case('paid rs 80 for 200 grams of tea', 80, '200 grams of tea', 'Food'),
    // categories
    _Case('house rent 20000', 20000, 'house rent', 'Rent'),
    _Case('phone bill 800', 800, 'phone bill', 'Bills'),
    _Case('parking 100', 100, 'parking', 'Transport'),
    _Case('taxing work 100', 100, 'taxing work', 'Other'), // whole words only
    _Case('something random 250', 250, 'something random', 'Other'),
    _Case('250', 250, '', 'Other'),
    _Case('gave 1000 rupees', 1000, '', 'Other'),
    _Case('SPENT 1200 ON GROCERIES', 1200, 'groceries', 'Groceries'),
    // pieces without a number are glued to their neighbour
    _Case('lunch and coffee 850', 850, 'lunch and coffee', 'Food'),
    _Case('lunch 500 and dinner', 500, 'lunch and dinner', 'Food'),
    _Case('Paid 850 for lunch.', 850, 'lunch', 'Food'),
  ];

  group('single-item sentences', () {
    for (final _Case c in singleItems) {
      test('"${c.sentence}"', () {
        final List<ParsedExpense> list = parse(c.sentence);
        expect(list, hasLength(1), reason: 'parsed as $list');
        final ParsedExpense e = list.single;
        expect(e.amount.minor, (c.rupees * 100).round());
        expect(e.description, c.description);
        expect(e.category.name, c.category);
      });
    }
  });

  group('several items in one sentence', () {
    test('commas and semicolons separate items', () {
      final List<ParsedExpense> list = parse(
        'Spent 1200 on groceries, 300 on taxi; 80 on tea',
      );
      expect(
        list.map((ParsedExpense e) => e.amount.minor),
        <int>[120000, 30000, 8000],
      );
      expect(
        list.map((ParsedExpense e) => e.category.name),
        <String>['Groceries', 'Transport', 'Food'],
      );
    });

    test('"a coffee for 120 and a sandwich for 280"', () {
      final List<ParsedExpense> list = parse(
        'a coffee for 120 and a sandwich for 280',
      );
      expect(list.map((ParsedExpense e) => e.description),
          <String>['coffee', 'sandwich']);
      expect(list.first.category.name, 'Food');
    });

    test('"plus" also separates items', () {
      expect(parse('bus 25 plus snacks 60'), hasLength(2));
    });

    test('the split applies to every item', () {
      final List<ParsedExpense> list = parse(
        '300 on taxi and 1,200 on groceries split with Sita',
      );
      expect(list, hasLength(2));
      expect(list.every((ParsedExpense e) => e.splitWith.single == 'Sita'),
          isTrue);
    });
  });

  group('people', () {
    test('"split with Aarav and Sita" → two names', () {
      expect(parse('dinner 1200 split with Aarav and Sita').single.splitWith,
          <String>['Aarav', 'Sita']);
    });

    test('"split between A, B and C" → three names', () {
      expect(
        parse('taxi 600 split between Aarav, Sita and Ram').single.splitWith,
        <String>['Aarav', 'Sita', 'Ram'],
      );
    });

    test('"me" is not a person to split with', () {
      expect(parse('lunch 500 split with aarav and me').single.splitWith,
          <String>['Aarav']);
    });

    test('split clause before the amount', () {
      final ParsedExpense e = parse('split with Ram 400 for pizza').single;
      expect(e.splitWith, <String>['Ram']);
      expect(e.amount.minor, 40000);
      expect(e.description, 'pizza');
    });

    test('"Aarav paid 600 for dinner" → paid by Aarav', () {
      final ParsedExpense e = parse('Aarav paid 600 for dinner').single;
      expect(e.paidBy, 'Aarav');
      expect(e.description, 'dinner');
      expect(e.isShared, isTrue);
    });

    test('"I paid …" is me, not a person called I', () {
      expect(parse('I paid 600 for dinner').single.paidBy, isNull);
    });

    test('"paid by Sita" plus a split', () {
      final ParsedExpense e = parse(
        'paid 900 for dinner, paid by Sita, split with Ram',
      ).single;
      expect(e.paidBy, 'Sita');
      expect(e.splitWith, <String>['Ram']);
      expect(e.description, 'dinner');
    });

    test('the payer is not listed twice', () {
      final ParsedExpense e = parse('dinner 900 split with Sita paid by Sita')
          .single;
      expect(e.paidBy, 'Sita');
      expect(e.splitWith, isEmpty);
    });

    test('"with Aarav" alone is NOT a split (could be just company)', () {
      final ParsedExpense e = parse('dinner with Aarav 800').single;
      expect(e.splitWith, isEmpty);
      expect(e.description, 'dinner with aarav');
    });
  });

  group('recurring and dates', () {
    test('"every month" / "monthly" mark the expense as recurring', () {
      final ParsedExpense rent = parse('1,00,000 rent every month').single;
      expect(rent.isRecurring, isTrue);
      expect(rent.description, 'rent');
      expect(rent.amount.minor, 10000000);
      expect(parse('netflix 1200 monthly').single.isRecurring, isTrue);
      expect(parse('wifi 1500 per month').single.isRecurring, isTrue);
    });

    test('"yesterday" moves the date one day back (across a month end)', () {
      final ExpenseParser firstOfMonth = ExpenseParser(
        categories: categories,
        clock: () => DateTime(2026, 12, 1, 9),
      );
      final ParsedExpense e = firstOfMonth
          .parse('spent 500 yesterday on groceries')
          .single;
      expect(e.date, DateTime(2026, 11, 30, 9));
      expect(e.description, 'groceries');
    });

    test('"day before yesterday" moves it two days back', () {
      expect(parse('taxi 300 day before yesterday').single.date.day, 28);
    });
  });

  group('nothing to save', () {
    test('no amount → empty list', () {
      expect(parse('lunch and coffee'), isEmpty);
    });

    test('empty or blank text → empty list', () {
      expect(parse(''), isEmpty);
      expect(parse('   '), isEmpty);
    });

    test('zero is not an amount', () {
      expect(parse('0 for nothing'), isEmpty);
    });
  });

  test('keywords edited in Settings are used', () {
    final List<Category> custom = <Category>[
      categories.first.copyWith(
        keywords: <String>[...categories.first.keywords, 'chiya'],
      ),
      ...categories.skip(1),
    ];
    final ExpenseParser p = ExpenseParser(categories: custom, clock: () => now);
    expect(p.parse('chiya 40').single.category.name, 'Food');
  });

  test('ParsedExpense can be edited in the confirmation sheet (copyWith)', () {
    final ParsedExpense e = parse('Aarav paid 600 for dinner every month')
        .single;
    expect(e.toString(), contains('paid by Aarav'));
    final ParsedExpense edited = e.copyWith(
      description: 'team dinner',
      category: categories[7],
      splitWith: <String>['Ram'],
      clearPaidBy: true,
      isRecurring: false,
    );
    expect(edited.description, 'team dinner');
    expect(edited.category.name, 'Entertainment');
    expect(edited.paidBy, isNull);
    expect(edited.isShared, isTrue); // still shared with Ram
    expect(edited.isRecurring, isFalse);
    expect(edited.amount, e.amount); // unchanged fields are kept
  });

  test('the currency comes from the settings', () {
    final ExpenseParser usd = ExpenseParser(
      categories: categories,
      currency: 'USD',
      clock: () => now,
    );
    expect(usd.parse('coffee 4.5').single.amount.currency, 'USD');
  });

  group('TextNormalizer', () {
    test('removes thousands separators, unifies currency, applies k', () {
      expect(TextNormalizer.normalize('Rs. 1,200'), 'rs 1200');
      expect(TextNormalizer.normalize('rs1200'), 'rs 1200');
      expect(TextNormalizer.normalize('NPR:5,00,000'), 'rs 500000');
      expect(TextNormalizer.normalize('2.5k'), '2500');
    });

    test('number words become digits; the "and" inside a number is kept '
        'out of the item list', () {
      expect(NumberWords.replaceInText('two hundred and fifty'), '250');
      expect(NumberWords.replaceInText('one thousand five hundred'), '1500');
      expect(NumberWords.replaceInText('tea and twenty'), 'tea and 20');
      expect(NumberWords.replaceInText('3 lakh'), '300000');
    });
  });
}

/// One row of the single-item test table.
class _Case {
  const _Case(this.sentence, this.rupees, this.description, this.category);

  final String sentence;
  final num rupees;
  final String description;
  final String category;
}
