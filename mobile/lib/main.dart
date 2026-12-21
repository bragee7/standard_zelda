import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/connectivity_service.dart';
import 'core/recording_policy.dart';
import 'core/theme.dart';
import 'screens/login_screen.dart';
import 'screens/police_stations_screen.dart';
import 'screens/register_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/user_dashboard_screen.dart';
import 'services/sos_background_sync.dart';
import 'services/sos_local_store.dart';
import 'services/voice_guard_service.dart';
import 'state/auth_provider.dart';
import 'state/ble_relay_controller.dart';
import 'state/contacts_provider.dart';
import 'state/police_stations_provider.dart';
import 'state/sos_controller.dart';
import 'widgets/protected_route.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Resolve the evidence clip length before anything can record, and write it
  // back so the native recorder reads the same number.
  try {
    await RecordingPolicy.load();
  } catch (e) {
    await VoiceGuardService.flog('main-boot', 'recording policy load failed: $e');
  }
  await VoiceGuardService.flog('main-boot', 'main() entered, calling initialize');
  try {
    await VoiceGuardService.initialize()
        .timeout(const Duration(seconds: 20), onTimeout: () {
      throw StateError('VoiceGuardService.initialize() timed out after 20s');
    });
  } catch (e) {
    await VoiceGuardService.flog('main-boot', 'initialize FAILED (app continues): $e');
  }
  await VoiceGuardService.flog('main-boot', 'initialize done, preparing SOS sync');

  // Durable offline SOS queue + real reachability. These must be ready before
  // the UI so a restored record can sync on the first connectivity event.
  try {
    await SosLocalStore.instance.initialize();
    await SosLocalStore.instance.migrateLegacyOutbox();
    await SosLocalStore.instance.purgeSynced();
  } catch (e) {
    await VoiceGuardService.flog('main-boot', 'local SOS store failed: $e');
  }
  // BLE multi-hop relay (additive): own packet store + transport. Failure
  // here must never block the direct SOS path, so it is fully guarded.
  try {
    await BleRelayController.instance.bootstrap();
  } catch (e) {
    await VoiceGuardService.flog('main-boot', 'BLE relay bootstrap failed: $e');
  }
  try {
    await ConnectivityService.instance.start();
  } catch (e) {
    await VoiceGuardService.flog('main-boot', 'connectivity failed: $e');
  }
  await SosBackgroundSync.initialize();
  await VoiceGuardService.flog('main-boot', 'SOS sync ready, runApp now');
  runApp(const ZeldApp());
}

class ZeldApp extends StatelessWidget {
  const ZeldApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ContactsProvider()),
        ChangeNotifierProvider(create: (_) => SosController()),
        ChangeNotifierProvider<BleRelayController>.value(
          value: BleRelayController.instance,
        ),
        ChangeNotifierProvider(create: (_) => PoliceStationsProvider()),
      ],
      child: MaterialApp(
        title: 'ZELDA - Women Safety Guardian',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const SplashScreen(),
        routes: {
          '/login': (_) => const LoginScreen(),
          '/register': (_) => const RegisterScreen(),
          '/dashboard': (_) => const UserDashboardScreen(),
          // The police-station directory is for signed-in users only.
          '/police-stations': (_) => ProtectedRoute(
                child: const PoliceStationsScreen(),
              ),
        },
      ),
    );
  }
}
