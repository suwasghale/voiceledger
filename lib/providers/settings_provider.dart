import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:material_ui/material_ui.dart' show ThemeMode, TimeOfDay;

import '../data/settings_store.dart';
import '../models/money.dart';

/// Which widget style the Material vs Cupertino demo screen shows.
enum UiStyle {
  /// Android / Google look.
  material,

  /// iOS / Apple look.
  cupertino,
}

/// App settings, saved with SharedPreferences so they survive restarts.
///
/// Every setter does three things: update the field, save it in the
/// [SettingsStore], and [notifyListeners] so the UI updates at once
/// (e.g. switching to dark mode recolours the whole app immediately).
class SettingsProvider extends ChangeNotifier {
  /// Creates the provider and reads the saved values from [_store].
  SettingsProvider(this._store) {
    _themeMode = ThemeMode.values.asNameMap()[_store.getString(_kTheme)] ??
        ThemeMode.system;
    _currency = _store.getString(_kCurrency) ?? Money.defaultCurrency;
    _defaultBudgetMinor = _store.getInt(_kBudget);
    _shakeToLog = _store.getBool(_kShake) ?? false;
    _reminderEnabled = _store.getBool(_kReminderOn) ?? false;
    _reminderMinutes = _store.getInt(_kReminderAt) ?? 20 * 60; // 8:00 PM
    _uiStyle = UiStyle.values.asNameMap()[_store.getString(_kStyle)] ??
        UiStyle.material;
    _saveLocation = _store.getBool(_kLocation) ?? false;
    final String? locale = _store.getString(_kSpeech);
    _speechLocale = speechLocales.containsKey(locale) ? locale! : 'en-IN';
  }

  // Keys (the names under which values are saved).
  static const String _kTheme = 'theme_mode';
  static const String _kCurrency = 'currency';
  static const String _kBudget = 'default_budget_minor';
  static const String _kShake = 'shake_to_log';
  static const String _kReminderOn = 'reminder_enabled';
  static const String _kReminderAt = 'reminder_minutes';
  static const String _kStyle = 'ui_style';
  static const String _kSpeech = 'speech_locale';
  static const String _kLocation = 'save_location';

  /// Every key this provider uses (SharedPreferencesWithCache needs the list).
  static const Set<String> keys = <String>{
    _kTheme, _kCurrency, _kBudget, _kShake, _kReminderOn, _kReminderAt,
    _kStyle, _kSpeech, _kLocation,
  };

  /// Languages for speech recognition: BCP-47 tag → label. English only,
  /// because the parser understands English words ("paid", "split with").
  static const Map<String, String> speechLocales = <String, String>{
    'en-IN': 'English (India / Nepal accent)',
    'en-US': 'English (US)',
    'en-GB': 'English (UK)',
  };

  /// Currencies the user can pick.
  static const List<String> currencies = <String>[
    'NPR', 'INR', 'USD', 'EUR', 'GBP', 'AUD',
  ];

  final SettingsStore _store;

  /// The underlying store (the sync session saves its values there too).
  SettingsStore get store => _store;

  late ThemeMode _themeMode;
  late String _currency;
  int? _defaultBudgetMinor;
  late bool _shakeToLog;
  late bool _reminderEnabled;
  late int _reminderMinutes;
  late UiStyle _uiStyle;
  late String _speechLocale;
  late bool _saveLocation;

  /// Save where each new expense was made (off until the user turns it on,
  /// which also asks for location permission).
  bool get saveLocation => _saveLocation;

  /// Turns location saving on or off.
  Future<void> setSaveLocation(bool value) async {
    _saveLocation = value;
    notifyListeners();
    await _store.setBool(_kLocation, value);
  }

  /// Speech recognition language tag, e.g. `en-IN`.
  String get speechLocale => _speechLocale;

  /// Changes the speech language.
  Future<void> setSpeechLocale(String tag) async {
    if (!speechLocales.containsKey(tag)) {
      throw ArgumentError.value(tag, 'tag', 'not supported');
    }
    _speechLocale = tag;
    notifyListeners();
    await _store.setString(_kSpeech, tag);
  }

  /// Light, dark or follow the phone.
  ThemeMode get themeMode => _themeMode;

  /// ISO code of the app currency, e.g. `NPR`.
  String get currency => _currency;

  /// The budget used for months that have no budget of their own.
  Money? get defaultBudget => _defaultBudgetMinor == null
      ? null
      : Money(_defaultBudgetMinor!, currency: _currency);

  /// Shake the phone to start voice capture (used in Phase 9).
  bool get shakeToLog => _shakeToLog;

  /// Daily "did you log your expenses?" reminder on/off (Phase 9).
  bool get reminderEnabled => _reminderEnabled;

  /// Time of the daily reminder.
  TimeOfDay get reminderTime =>
      TimeOfDay(hour: _reminderMinutes ~/ 60, minute: _reminderMinutes % 60);

  /// Style shown on the Material vs Cupertino demo screen.
  UiStyle get uiStyle => _uiStyle;

  /// Changes the theme.
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    await _store.setString(_kTheme, mode.name);
  }

  /// Changes the currency (used for new expenses and totals).
  Future<void> setCurrency(String currency) async {
    if (!currencies.contains(currency)) {
      throw ArgumentError.value(currency, 'currency', 'not supported');
    }
    _currency = currency;
    notifyListeners();
    await _store.setString(_kCurrency, currency);
  }

  /// Sets (or with null, clears) the default monthly budget.
  Future<void> setDefaultBudget(Money? amount) async {
    _defaultBudgetMinor = amount?.minor;
    notifyListeners();
    if (amount == null) {
      await _store.remove(_kBudget);
    } else {
      await _store.setInt(_kBudget, amount.minor);
    }
  }

  /// Turns shake-to-log on or off.
  Future<void> setShakeToLog(bool value) async {
    _shakeToLog = value;
    notifyListeners();
    await _store.setBool(_kShake, value);
  }

  /// Turns the daily reminder on or off.
  Future<void> setReminderEnabled(bool value) async {
    _reminderEnabled = value;
    notifyListeners();
    await _store.setBool(_kReminderOn, value);
  }

  /// Changes the reminder time (stored as minutes after midnight).
  Future<void> setReminderTime(TimeOfDay time) async {
    _reminderMinutes = time.hour * 60 + time.minute;
    notifyListeners();
    await _store.setInt(_kReminderAt, _reminderMinutes);
  }

  /// Changes the demo screen style.
  Future<void> setUiStyle(UiStyle style) async {
    _uiStyle = style;
    notifyListeners();
    await _store.setString(_kStyle, style.name);
  }
}
