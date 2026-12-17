import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/money.dart';
import '../../providers/budget_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/settings_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/budget_calculator.dart';
import '../../utils/money_format.dart';
import '../../widgets/budget_dialog.dart';
import '../../widgets/capture_sheet.dart';
import '../../widgets/safe_to_spend_ring.dart';

/// The top card of the dashboard: the ring and three small totals.
///
/// A [StatefulWidget] because it remembers one UI choice: whether the
/// ring shows *today* or the *whole month* (tap the ring to toggle).
class DashboardHeader extends StatefulWidget {
  /// Creates the header.
  const DashboardHeader({super.key});

  @override
  State<DashboardHeader> createState() => _DashboardHeaderState();
}

class _DashboardHeaderState extends State<DashboardHeader> {
  bool _showMonth = false;

  Future<void> _editBudget() async {
    final BudgetProvider budgets = context.read<BudgetProvider>();
    final Money? amount = await showBudgetDialog(
      context,
      title: 'Budget for this month',
      current: budgets.budget,
      currency: context.read<SettingsProvider>().currency,
    );
    if (amount != null) await budgets.setBudget(amount);
  }

  @override
  Widget build(BuildContext context) {
    // watch = "rebuild me when this provider notifies".
    final BudgetProvider budgets = context.watch<BudgetProvider>();
    final ExpenseProvider expenses = context.watch<ExpenseProvider>();
    final SafeToSpend? safe = budgets.safeToSpend;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            if (safe == null)
              _NoBudget(onSetBudget: _editBudget)
            else
              _buildRing(context, safe),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                _Stat(label: 'Spent today', value: expenses.todaySpent),
                _Stat(label: 'This month', value: expenses.monthSpent),
                _Stat(
                  label: budgets.usesDefault ? 'Budget (default)' : 'Budget',
                  value: budgets.budget,
                  onTap: () => unawaited(_editBudget()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRing(BuildContext context, SafeToSpend safe) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    final double progress;
    final String title;
    final Money value;
    final String subtitle;
    if (_showMonth) {
      progress = safe.budget.minor == 0
          ? 1
          : (safe.spentThisMonth.minor / safe.budget.minor).clamp(0.0, 1.0);
      title = safe.isOverBudget ? 'Over budget by' : 'Left this month';
      value = safe.remainingBudget;
      subtitle = '${safe.daysLeft} day${safe.daysLeft == 1 ? '' : 's'} left';
    } else {
      progress = safe.todayProgress;
      title = safe.isOverToday ? 'Over today by' : 'Safe to spend today';
      value = safe.safeToday;
      subtitle = 'of ${MoneyFormat.format(safe.dailyAllowance)} today';
    }

    final Color color = progress >= 1 || value.isNegative
        ? colors.error
        : progress >= 0.75
        ? Colors.orange.shade700
        : AppTheme.brandGreen;

    return Column(
      children: <Widget>[
        SafeToSpendRing(
          progress: progress,
          color: color,
          centerTitle: title,
          centerValue: MoneyFormat.format(value.isNegative ? -value : value),
          centerSubtitle: subtitle,
          // setState flips the toggle; the ring animates to the new value.
          onTap: () => setState(() => _showMonth = !_showMonth),
        ),
        const SizedBox(height: 4),
        Text(
          'Tap the ring to see ${_showMonth ? 'today' : 'the month'}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Shown instead of the ring until a budget is set.
class _NoBudget extends StatelessWidget {
  const _NoBudget({required this.onSetBudget});

  final Future<void> Function() onSetBudget;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: <Widget>[
          if (context.watch<ExpenseProvider>().monthSpent.isZero)
            FilledButton.icon(
              onPressed: () =>
                  unawaited(showCaptureSheet(context, voice: false)),
              icon: const Icon(Icons.keyboard_outlined),
              label: const Text('Type or try an example'),
            )
          else
            const Icon(Icons.savings_outlined, size: 40),
          const SizedBox(height: 12),
          Text(
            context.watch<ExpenseProvider>().monthSpent.isZero
                ? 'Log an expense in English or Nepali. You can set a budget later.'
                : 'Set a monthly budget to see what is safe to spend each day.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => unawaited(onSetBudget()),
            icon: const Icon(Icons.savings_outlined),
            label: const Text('Set budget'),
          ),
        ],
      ),
    );
  }
}

/// A small label + amount; tappable when [onTap] is given.
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.onTap});

  final String label;
  final Money? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final Money? v = value;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: <Widget>[
              Text(label, style: text.labelMedium, textAlign: TextAlign.center),
              const SizedBox(height: 2),
              Text(
                v == null ? '—' : MoneyFormat.compact(v),
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
