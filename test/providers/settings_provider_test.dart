import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/providers/settings_provider.dart';

import '../fakes/memory_settings_store.dart';

void main() {
  test('defaults when nothing has been saved yet', () {
    final SettingsProvider s = SettingsProvider(MemorySettingsStore());
    expect(s.themeMode, ThemeMode.system);
    expect(s.currency, 'NPR');
    expect(s.defaultBudget, isNull);
    expect(s.shakeToLog, isFalse);
    expect(s.reminderEnabled, isFalse);
    expect(s.reminderTime, const TimeOfDay(hour: 20, minute: 0));
    expect(s.uiStyle, UiStyle.material);
  });

  test('every setter saves, and a new provider reads it back', () async {
    final MemorySettingsStore store = MemorySettingsStore();
    final SettingsProvider s = SettingsProvider(store);
    int notified = 0;
    s.addListener(() => notified++);

    await s.setThemeMode(ThemeMode.dark);
    await s.setCurrency('USD');
    await s.setDefaultBudget(const Money(250000, currency: 'USD'));
    await s.setShakeToLog(true);
    await s.setReminderEnabled(true);
    await s.setReminderTime(const TimeOfDay(hour: 21, minute: 30));
    await s.setUiStyle(UiStyle.cupertino);
    expect(notified, 7);

    // "Restart the app": a fresh provider on the same saved data.
    final SettingsProvider again = SettingsProvider(store);
    expect(again.themeMode, ThemeMode.dark);
    expect(again.currency, 'USD');
    expect(again.defaultBudget, const Money(250000, currency: 'USD'));
    expect(again.shakeToLog, isTrue);
    expect(again.reminderEnabled, isTrue);
    expect(again.reminderTime, const TimeOfDay(hour: 21, minute: 30));
    expect(again.uiStyle, UiStyle.cupertino);
    expect(store.values['reminder_minutes'], 21 * 60 + 30);
  });

  test('speech language: default en-IN, saved, unknown tags refused',
      () async {
    final MemorySettingsStore store = MemorySettingsStore();
    final SettingsProvider s = SettingsProvider(store);
    expect(s.speechLocale, 'en-IN');
    await s.setSpeechLocale('en-GB');
    expect(SettingsProvider(store).speechLocale, 'en-GB');
    expect(() => s.setSpeechLocale('xx-XX'), throwsArgumentError);
    // A bad saved value falls back to the default.
    expect(
      SettingsProvider(
        MemorySettingsStore(<String, Object>{'speech_locale': 'zz'}),
      ).speechLocale,
      'en-IN',
    );
  });

  test('clearing the default budget removes the saved value', () async {
    final MemorySettingsStore store = MemorySettingsStore(<String, Object>{
      'default_budget_minor': 100,
    });
    final SettingsProvider s = SettingsProvider(store);
    await s.setDefaultBudget(null);
    expect(store.values.containsKey('default_budget_minor'), isFalse);
  });

  test('bad saved values fall back to defaults; bad currency is refused',
      () async {
    final SettingsProvider s = SettingsProvider(
      MemorySettingsStore(<String, Object>{
        'theme_mode': 'purple',
        'ui_style': 'windows',
      }),
    );
    expect(s.themeMode, ThemeMode.system);
    expect(s.uiStyle, UiStyle.material);
    expect(() => s.setCurrency('XYZ'), throwsArgumentError);
  });
}
