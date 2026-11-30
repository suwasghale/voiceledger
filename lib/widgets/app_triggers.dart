import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../services/accelerometer_service.dart';
import '../services/launch_actions.dart';
import '../services/reminder_service.dart';
import '../utils/shake_detector.dart';
import 'capture_sheet.dart';

/// An invisible widget around the main screen that connects the phone's
/// "outside world" to the app:
///
/// * **Shake to log** – while the setting is on AND the app is in the
///   foreground, accelerometer readings go through a [ShakeDetector]; a
///   shake opens voice capture. In the background the stream is cancelled,
///   which switches the sensor off (battery).
/// * **Launch actions** – tapping the reminder notification (or, later, the
///   home-screen widget) opens voice capture.
/// * **Reminder sync** – whenever the reminder setting or time changes, the
///   Android alarm is set or cancelled to match.
///
/// `WidgetsBindingObserver` gives us app lifecycle events (paused/resumed).
class AppTriggers extends StatefulWidget {
  /// Wraps [child] (the main screen).
  const AppTriggers({required this.child, super.key});

  /// The screen underneath.
  final Widget child;

  @override
  State<AppTriggers> createState() => _AppTriggersState();
}

class _AppTriggersState extends State<AppTriggers> with WidgetsBindingObserver {
  late final SettingsProvider _settings;
  StreamSubscription<AccelSample>? _accel;
  StreamSubscription<String>? _actions;
  ShakeDetector _detector = ShakeDetector();
  bool _inForeground = true;
  bool _sheetOpen = false;
  String? _syncedReminder; // what the alarm was last set to

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = context.read<SettingsProvider>()..addListener(_onSettings);
    final LaunchActions launch = context.read<LaunchActions>();
    _actions = launch.actions.listen(_onAction);
    // After the first frame: was the app opened by a notification tap?
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final String? first = await launch.initialAction();
      if (first != null) _onAction(first);
    });
    _onSettings();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_onSettings);
    unawaited(_accel?.cancel());
    unawaited(_actions?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
    _updateShakeListening();
  }

  void _onSettings() {
    _updateShakeListening();
    _syncReminder();
  }

  // ------------------------------------------------------------- shake ---

  void _updateShakeListening() {
    final bool wanted = _settings.shakeToLog && _inForeground;
    if (wanted && _accel == null) {
      _detector = ShakeDetector(); // fresh state each time
      _accel = context.read<AccelerometerService>().samples.listen(
        (AccelSample s) {
          if (_detector.add(s)) unawaited(_openVoice());
        },
        onError: (Object _) {}, // e.g. no accelerometer: just ignore
      );
    } else if (!wanted && _accel != null) {
      unawaited(_accel!.cancel()); // Kotlin onCancel → sensor off
      _accel = null;
    }
  }

  // ------------------------------------------------------ launch action ---

  void _onAction(String action) {
    if (action == 'voice') unawaited(_openVoice(fromUser: true));
  }

  /// Opens voice capture unless it is already open.
  ///
  /// * A **shake** (`fromUser: false`) may be accidental, so it does nothing
  ///   while another page or dialog is on top.
  /// * A **notification tap** (`fromUser: true`) is a clear request: we go
  ///   back to the main screen first, then open voice capture.
  Future<void> _openVoice({bool fromUser = false}) async {
    if (!mounted || _sheetOpen) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      if (!fromUser) return;
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
    }
    _sheetOpen = true;
    try {
      await showCaptureSheet(context);
    } finally {
      _sheetOpen = false;
    }
  }

  // ---------------------------------------------------------- reminder ---

  void _syncReminder() {
    final TimeOfDay t = _settings.reminderTime;
    final String wanted = _settings.reminderEnabled
        ? '${t.hour}:${t.minute}'
        : 'off';
    if (wanted == _syncedReminder) return;
    _syncedReminder = wanted;
    final ReminderService reminders = context.read<ReminderService>();
    unawaited(
      _settings.reminderEnabled
          ? reminders.schedule(hour: t.hour, minute: t.minute)
          : reminders.cancel(),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
