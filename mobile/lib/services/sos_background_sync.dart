import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import 'sos_local_store.dart';
import 'sos_sync_coordinator.dart';

/// WorkManager entry point. This runs in a separate Flutter isolate even when
/// the app process was terminated.
@pragma('vm:entry-point')
void sosSyncCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();
      final store = SosLocalStore.instance;
      await store.initialize();
      await store.migrateLegacyOutbox();
      await SosSyncCoordinator.instance.syncPending(force: true);
      await store.purgeSynced();
      return true;
    } catch (_) {
      return false;
    }
  });
}

class SosBackgroundSync {
  SosBackgroundSync._();

  static const periodicUniqueName = 'zelda_sos_sync_periodic';
  static const immediateUniqueName = 'zelda_sos_sync_now';
  static const taskName = 'zelda_sos_sync';

  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      await Workmanager().initialize(sosSyncCallbackDispatcher);
      await Workmanager().registerPeriodicTask(
        periodicUniqueName,
        taskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
      _initialized = true;
    } catch (_) {
      // WorkManager is unavailable on some test/desktop environments. The
      // foreground service and app-start sync still work.
    }
  }

  /// Ask Android to run a sync as soon as a network is available.
  static Future<void> requestImmediateSync() async {
    try {
      await Workmanager().registerOneOffTask(
        immediateUniqueName,
        taskName,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } catch (_) {}
  }
}
