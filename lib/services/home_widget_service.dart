import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

import '../models/money.dart';
import '../utils/budget_calculator.dart';
import '../utils/date_utils.dart';
import '../utils/money_format.dart';

/// Colour of the big number on the widget (same rules as the dashboard
/// ring): green, orange from 75 % of today's allowance, red when over.
enum WidgetLevel {
  /// Plenty left today.
  ok,

  /// 75 % or more of today's allowance used.
  warning,

  /// Over today's allowance or over the month's budget.
  over,

  /// No budget set yet.
  none,
}

/// Exactly what the home-screen widget shows. Dart prepares the texts, so
/// the Kotlin side has no money maths and cannot disagree with the app.
@immutable
class HomeWidgetData {
  /// Creates the data.
  const HomeWidgetData({
    required this.title,
    required this.amount,
    required this.subtitle,
    required this.progress,
    required this.level,
    required this.day,
  });

  /// Builds the widget texts from the dashboard calculation ([safe] is null
  /// when no budget is set). [now] decides which day the figure is for.
  factory HomeWidgetData.from(SafeToSpend? safe, {required DateTime now}) {
    final String day = CalendarUtils.dayKey(now);
    if (safe == null) {
      return HomeWidgetData(
        title: 'Safe to spend today',
        amount: 'No budget',
        subtitle: 'Tap to set your monthly budget',
        progress: 0,
        level: WidgetLevel.none,
        day: day,
      );
    }
    final double used = safe.todayProgress;
    final Money value = safe.safeToday;
    return HomeWidgetData(
      title: safe.isOverToday ? 'Over today by' : 'Safe to spend today',
      amount: MoneyFormat.format(value.isNegative ? -value : value),
      subtitle: safe.isOverBudget
          ? 'Over the monthly budget by ${MoneyFormat.format(-safe.remainingBudget)}'
          : 'of ${MoneyFormat.format(safe.dailyAllowance)} today · '
                '${safe.daysLeft} day${safe.daysLeft == 1 ? '' : 's'} left',
      progress: (used * 100).round(),
      level: safe.isOverToday || safe.isOverBudget || used >= 1
          ? WidgetLevel.over
          : used >= 0.75
          ? WidgetLevel.warning
          : WidgetLevel.ok,
      day: day,
    );
  }

  /// Small grey line above the number.
  final String title;

  /// The big number, e.g. `Rs 850`.
  final String amount;

  /// Line under the progress bar.
  final String subtitle;

  /// Percentage of today's allowance used (0–100).
  final int progress;

  /// Colour of the number.
  final WidgetLevel level;

  /// The day these figures are for, `yyyy-MM-dd` (the widget warns when
  /// they are from an earlier day).
  final String day;

  /// What travels over the platform channel.
  Map<String, Object?> toMap() => <String, Object?>{
    'title': title,
    'amount': amount,
    'subtitle': subtitle,
    'progress': progress,
    'level': level.name,
    'day': day,
  };

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetData &&
      other.title == title &&
      other.amount == amount &&
      other.subtitle == subtitle &&
      other.progress == progress &&
      other.level == level &&
      other.day == day;

  @override
  int get hashCode =>
      Object.hash(title, amount, subtitle, progress, level, day);

  @override
  String toString() => 'HomeWidgetData($title $amount, $subtitle)';
}

/// The Android home-screen widget. An interface so tests can fake it.
abstract interface class HomeWidgetService {
  /// Sends new figures to the widget (saved natively, so the widget shows
  /// them even when the app is closed).
  Future<void> update(HomeWidgetData data);

  /// Asks the launcher to add the widget to the home screen; false when
  /// the launcher cannot (the user then adds it by hand).
  Future<bool> requestPin();

  /// How many VoiceLedger widgets are on the home screen.
  Future<int> count();
}

/// [HomeWidgetService] backed by `WidgetChannel.kt`.
class PlatformHomeWidgetService implements HomeWidgetService {
  /// Creates the service.
  const PlatformHomeWidgetService();

  /// Channel name (`WidgetChannel.NAME` in Kotlin).
  static const MethodChannel channel = MethodChannel(
    'com.suwasghale.voiceledger/widget',
  );

  @override
  Future<void> update(HomeWidgetData data) =>
      channel.invokeMethod<void>('update', data.toMap());

  @override
  Future<bool> requestPin() async =>
      await channel.invokeMethod<bool>('requestPin') ?? false;

  @override
  Future<int> count() async => await channel.invokeMethod<int>('count') ?? 0;
}

/// Keeps the widget in step with the budget: called whenever the budget
/// provider changes, it sends new figures only when they are different
/// from the last ones sent (no needless channel calls).
class HomeWidgetUpdater {
  /// Creates the updater.
  HomeWidgetUpdater(
    this._service, {
    required this._clock, // callers write `clock:`
  });

  final HomeWidgetService _service;
  final DateTime Function() _clock;
  HomeWidgetData? _lastSent;

  /// The last figures sent (for tests and debugging).
  HomeWidgetData? get lastSent => _lastSent;

  /// Recalculates the texts from [safe] and sends them if they changed.
  Future<void> budgetChanged(SafeToSpend? safe) async {
    final HomeWidgetData data = HomeWidgetData.from(safe, now: _clock());
    if (data == _lastSent) return;
    _lastSent = data;
    try {
      await _service.update(data);
    } on PlatformException {
      // No widget support (should not happen on Android): ignore.
    } on MissingPluginException {
      // Not on Android (e.g. a desktop test run): ignore.
    }
  }
}
