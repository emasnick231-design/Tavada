import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

/// Reports device connectivity (used by the offline banner).
class NetworkInfo {
  NetworkInfo(this._connectivity);

  final Connectivity _connectivity;

  Future<bool> get isConnected async =>
      _isOnline(await _connectivity.checkConnectivity());

  /// Connectivity changes, plus a fresh check every time the app returns to
  /// the foreground: iOS drops connectivity updates while the app is in the
  /// background, so a change made meanwhile (e.g. Wi-Fi turned on in
  /// Settings) would otherwise never arrive.
  Stream<bool> get onStatusChange {
    late final StreamController<bool> controller;
    StreamSubscription<List<ConnectivityResult>>? changes;
    AppLifecycleListener? lifecycle;

    Future<void> recheck() async {
      try {
        final online = await isConnected;
        if (!controller.isClosed) controller.add(online);
      } on Object {
        // Keep the last known status.
      }
    }

    controller = StreamController<bool>(
      onListen: () {
        changes = _connectivity.onConnectivityChanged.listen(
          (results) => controller.add(_isOnline(results)),
          onError: controller.addError,
        );
        lifecycle = AppLifecycleListener(onResume: () => unawaited(recheck()));
      },
      onCancel: () async {
        lifecycle?.dispose();
        await changes?.cancel();
      },
    );
    return controller.stream.distinct();
  }

  static bool _isOnline(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);
}
