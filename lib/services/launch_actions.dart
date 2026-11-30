import 'dart:async';

import 'package:flutter/services.dart';

/// Things that can open the app with a request, e.g. `voice` from the
/// reminder notification (and, in Phase 12, the home-screen widget).
abstract interface class LaunchActions {
  /// The action that STARTED the app, or null (asked once at start-up).
  Future<String?> initialAction();

  /// Actions that arrive while the app is already running.
  Stream<String> get actions;
}

/// [LaunchActions] backed by `AppChannel.kt`.
///
/// This channel also works in the *other* direction: Kotlin calls the Dart
/// method `onAction`, which we handle with `setMethodCallHandler`.
class PlatformLaunchActions implements LaunchActions {
  /// Creates the service and starts listening for calls from Kotlin.
  PlatformLaunchActions() {
    channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onAction' && call.arguments is String) {
        _actions.add(call.arguments as String);
      }
      return null;
    });
  }

  /// Must match `AppChannel.NAME` in Kotlin.
  static const MethodChannel channel = MethodChannel(
    'com.suwasghale.voiceledger/app',
  );

  final StreamController<String> _actions =
      StreamController<String>.broadcast();

  @override
  Future<String?> initialAction() =>
      channel.invokeMethod<String>('getInitialAction');

  @override
  Stream<String> get actions => _actions.stream;
}
