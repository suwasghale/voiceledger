import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/money.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sync_provider.dart';
import '../../routes.dart';
import '../../services/home_widget_service.dart';
import '../../services/location_service.dart';
import '../../services/reminder_service.dart';
import '../../services/sync_session.dart';
import '../../utils/money_format.dart';
import '../../widgets/budget_dialog.dart';

/// Settings, saved with SharedPreferences (see `SettingsProvider`).
///
/// Every control reads its value with `context.watch` and changes it by
/// calling a setter on the provider – the screen itself keeps no state.
class SettingsScreen extends StatelessWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  Future<void> _editBudget(BuildContext context) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    final Money? amount = await showBudgetDialog(
      context,
      title: 'Default monthly budget',
      current: settings.defaultBudget,
      currency: settings.currency,
    );
    if (amount != null) await settings.setDefaultBudget(amount);
  }

  Future<void> _pickCurrency(BuildContext context) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    // A SimpleDialog returns the option the user tapped (or null).
    final String? chosen = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('Currency'),
        children: <Widget>[
          for (final String code in SettingsProvider.currencies)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, code),
              child: Text('${MoneyFormat.symbol(code)}  ·  $code'),
            ),
        ],
      ),
    );
    if (chosen != null) await settings.setCurrency(chosen);
  }

  Future<void> _pickSpeechLanguage(BuildContext context) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    final String? tag = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text('Speech language'),
        children: <Widget>[
          for (final MapEntry<String, String> e
              in SettingsProvider.speechLocales.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, e.key),
              child: Text(e.value),
            ),
        ],
      ),
    );
    if (tag != null) await settings.setSpeechLocale(tag);
  }

  /// Turning the reminder ON first asks Android for permission to show
  /// notifications (only needed on Android 13+). The alarm itself is set by
  /// AppTriggers, which follows this setting.
  Future<void> _setReminder(BuildContext context, bool on) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (on && !await context.read<ReminderService>().requestPermission()) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Notifications are blocked for VoiceLedger.'),
        ),
      );
      return;
    }
    await settings.setReminderEnabled(on);
  }

  /// Turning location ON first asks Android for location permission.
  Future<void> _setSaveLocation(BuildContext context, bool on) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (on && !await context.read<LocationService>().requestPermission()) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Location permission was not given.')),
      );
      return;
    }
    await settings.setSaveLocation(on);
  }

  Future<void> _pickReminderTime(BuildContext context) async {
    final SettingsProvider settings = context.read<SettingsProvider>();
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: settings.reminderTime,
      helpText: 'Daily reminder time',
    );
    if (time != null) await settings.setReminderTime(time);
  }

  /// Asks the launcher to place the widget; if it cannot, explains how to
  /// add it by hand.
  Future<void> _addWidget(BuildContext context) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool asked = await context.read<HomeWidgetService>().requestPin();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            asked
                ? 'Confirm on the home screen to add the widget.'
                : 'Long-press an empty spot on your home screen, choose '
                      'Widgets, then VoiceLedger.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final SettingsProvider s = context.watch<SettingsProvider>();
    final Money? budget = s.defaultBudget;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            children: <Widget>[
              if (SyncSession.enabled) ...[
                const _Section('Account'),
                const _SyncTile(),
              ],
              const _Section('Money'),
              ListTile(
                leading: const Icon(Icons.savings_outlined),
                title: const Text('Default monthly budget'),
                subtitle: Text(
                  budget == null
                      ? 'Not set – used when a month has no budget'
                      : '${MoneyFormat.format(budget)} per month',
                ),
                onTap: () => unawaited(_editBudget(context)),
              ),
              ListTile(
                leading: const Icon(Icons.currency_exchange),
                title: const Text('Currency'),
                subtitle: Text(
                  '${s.currency} (${MoneyFormat.symbol(s.currency)}) – '
                  'for new expenses and totals',
                ),
                onTap: () => unawaited(_pickCurrency(context)),
              ),
              const _Section('Voice and input'),
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: const Text('Speech language'),
                subtitle: Text(SettingsProvider.speechLocales[s.speechLocale]!),
                onTap: () => unawaited(_pickSpeechLanguage(context)),
              ),
              ListTile(
                leading: const Icon(Icons.label_outline),
                title: const Text('Category keywords'),
                subtitle: const Text('Words that pick a category, e.g. taxi'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, Routes.keywords),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.vibration),
                title: const Text('Shake to log'),
                subtitle: const Text('Shake the phone to start voice capture'),
                value: s.shakeToLog,
                onChanged: (bool v) => unawaited(s.setShakeToLog(v)),
              ),
              const _Section('Reminders'),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_outlined),
                title: const Text('Daily reminder'),
                subtitle: const Text('"Did you log today\'s spending?"'),
                value: s.reminderEnabled,
                onChanged: (bool v) => unawaited(_setReminder(context, v)),
              ),
              ListTile(
                enabled: s.reminderEnabled,
                leading: const Icon(Icons.schedule),
                title: const Text('Reminder time'),
                subtitle: Text(s.reminderTime.format(context)),
                onTap: () => unawaited(_pickReminderTime(context)),
              ),
              ListTile(
                enabled: s.reminderEnabled,
                leading: const Icon(Icons.notification_add_outlined),
                title: const Text('Send a test reminder now'),
                onTap: () =>
                    unawaited(context.read<ReminderService>().showNow()),
              ),
              const _Section('Home-screen widget'),
              ListTile(
                leading: const Icon(Icons.widgets_outlined),
                title: const Text('Add "Safe to spend" widget'),
                subtitle: const Text(
                  "See today's budget and log by voice from the home screen",
                ),
                onTap: () => unawaited(_addWidget(context)),
              ),
              const _Section('Location'),
              SwitchListTile(
                secondary: const Icon(Icons.place_outlined),
                title: const Text('Save location with expenses'),
                subtitle: const Text('Shows your spending on the Map tab'),
                value: s.saveLocation,
                onChanged: (bool v) => unawaited(_setSaveLocation(context, v)),
              ),
              const _Section('Appearance'),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                // SegmentedButton: pick exactly one of three options.
                child: SegmentedButton<ThemeMode>(
                  segments: const <ButtonSegment<ThemeMode>>[
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: <ThemeMode>{s.themeMode},
                  onSelectionChanged: (Set<ThemeMode> v) =>
                      unawaited(s.setThemeMode(v.first)),
                ),
              ),
              if (kDebugMode)
                ListTile(
                  leading: const Icon(Icons.phone_iphone),
                  title: const Text('Material vs Cupertino demo'),
                  subtitle: Text(
                    'Currently showing: ${s.uiStyle == UiStyle.material ? 'Material (Android)' : 'Cupertino (iOS)'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pushNamed(context, Routes.styleDemo),
                ),
              const _Section('About'),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                onTap: () async {
                  final policy = await rootBundle.loadString('docs/PRIVACY.md');
                  if (context.mounted) {
                    await Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('Privacy policy')),
                          body: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: SelectableText(policy),
                          ),
                        ),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('About VoiceLedger'),
                subtitle: const Text('Version, licences'),
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'VoiceLedger',
                  applicationVersion: '1.0.0',
                  applicationIcon: Image.asset(
                    'assets/images/logo.png',
                    width: 48,
                    excludeFromSemantics: true,
                  ),
                  applicationLegalese:
                      'Spoken expense and bill-split tracker.\n'
                      'Font: Poppins (SIL Open Font License).',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small coloured heading between groups of settings.
class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

/// "Account & sync" row: who is logged in and how many changes wait.
class _SyncTile extends StatelessWidget {
  const _SyncTile();

  @override
  Widget build(BuildContext context) {
    final SyncProvider sync = context.watch<SyncProvider>();
    final String status = sync.isLoggedIn
        ? 'Signed in as ${sync.username}'
              '${sync.pending > 0 ? ' · ${sync.pending} waiting to sync' : ''}'
        : 'Not signed in · works offline';
    return ListTile(
      leading: Icon(
        sync.isLoggedIn ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
      ),
      title: const Text('Account & sync'),
      subtitle: Text(status),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.pushNamed(context, Routes.sync),
    );
  }
}
