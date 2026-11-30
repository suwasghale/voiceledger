import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/app_repositories.dart';
import '../../models/category.dart';
import '../../models/money.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes.dart';
import '../../utils/category_style.dart';
import '../../utils/date_utils.dart';
import '../../utils/money_format.dart';

/// Categories tab: a grid of tiles with each category's total for a month.
///
/// Tapping a tile opens that category's History with a **named route and
/// an argument**: `pushNamed(context, Routes.history, arguments: category)`.
class CategoriesScreen extends StatefulWidget {
  /// Creates the tab.
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late DateTime _month;
  Future<Map<int, Money>>? _totals;
  String _loadedKey = '';

  @override
  void initState() {
    super.initState();
    _month = CalendarUtils.startOfMonth(context.read<ExpenseProvider>().clock());
  }

  bool get _isCurrentMonth =>
      _month == CalendarUtils.startOfMonth(context.read<ExpenseProvider>().clock());

  void _changeMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final int revision = context.watch<ExpenseProvider>().revision;
    final String currency = context.watch<SettingsProvider>().currency;
    final List<Category> categories = context.watch<CategoryProvider>().categories;

    // Start a new query only when something it depends on changed.
    final String key = '$revision|$currency|$_month';
    if (key != _loadedKey) {
      _loadedKey = key;
      _totals = context.read<AppRepositories>().expenses.totalsByCategory(
        from: _month,
        to: CalendarUtils.endOfMonth(_month),
        currency: currency,
      );
    }

    return Column(
      children: <Widget>[
        _MonthSwitcher(
          month: _month,
          onPrevious: () => _changeMonth(-1),
          onNext: _isCurrentMonth ? null : () => _changeMonth(1),
        ),
        Expanded(
          child: FutureBuilder<Map<int, Money>>(
            future: _totals,
            builder: (BuildContext context, AsyncSnapshot<Map<int, Money>> snap) {
              if (snap.hasError) {
                return const Center(child: Text('Could not load totals.'));
              }
              final Map<int, Money>? totals = snap.data;
              if (totals == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return _CategoryGrid(
                categories: categories,
                totals: totals,
                // While a new query runs, FutureBuilder still shows the
                // *previous* result – maybe in the previous currency. Use
                // the currency of the data we actually have, so rupees are
                // never added to dollars.
                currency: totals.values.firstOrNull?.currency ?? currency,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.totals,
    required this.currency,
  });

  final List<Category> categories;
  final Map<int, Money> totals;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final Money zero = Money.zero(currency: currency);
    final Money monthTotal = totals.values.fold(zero, (Money a, Money b) => a + b);
    // Biggest spending first; categories with nothing spent at the end.
    final List<Category> sorted = <Category>[...categories]
      ..sort((Category a, Category b) =>
          (totals[b.id] ?? zero).compareTo(totals[a.id] ?? zero));

    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              '${MoneyFormat.format(monthTotal)} spent',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          // GridView in sliver form. "MaxCrossAxisExtent" = each tile is
          // at most 200 dp wide, so a phone shows 2 columns and a tablet 5–6
          // automatically – responsive without any if/else.
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 200,
              mainAxisExtent: 150,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: sorted.length,
            itemBuilder: (BuildContext context, int i) {
              final Category c = sorted[i];
              final Money total = totals[c.id] ?? zero;
              return CategoryTile(
                category: c,
                total: total,
                share: monthTotal.isZero ? 0 : total.minor / monthTotal.minor,
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One tile of the grid.
class CategoryTile extends StatelessWidget {
  /// Creates a tile.
  const CategoryTile({
    required this.category,
    required this.total,
    required this.share,
    super.key,
  });

  /// The category.
  final Category category;

  /// Spent in the month.
  final Money total;

  /// Part of the month's spending, 0.0–1.0 (for the bar).
  final double share;

  @override
  Widget build(BuildContext context) {
    final Color color = CategoryStyle.color(category);
    final TextTheme text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => unawaited(
          Navigator.pushNamed(context, Routes.history, arguments: category),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.18),
                child: Icon(CategoryStyle.icon(category), color: color),
              ),
              const Spacer(),
              Text(category.name, style: text.titleSmall, maxLines: 1),
              Text(
                MoneyFormat.format(total),
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              // Implicit animation: the bar grows from 0 to its share.
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: share),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (BuildContext context, double value, Widget? _) =>
                    LinearProgressIndicator(
                      value: value,
                      color: color,
                      backgroundColor: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      semanticsLabel: '${category.name} share of spending',
                      semanticsValue: '${(share * 100).round()}%',
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback? onNext; // null = disabled (no future months)

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left),
            onPressed: onPrevious,
          ),
          Expanded(
            child: Text(
              DateFormat('MMMM yyyy').format(month),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}
