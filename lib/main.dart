import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_core/core.dart';
import 'core/di/injection_container.dart';
import 'core/database/app_database.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/sqlite_sync_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Register Syncfusion license
  // Get your free license at: https://www.syncfusion.com/account/register
  SyncfusionLicense.registerLicense('YOUR_SYNCFUSION_LICENSE_KEY_HERE');

  await initDependencies();
  await AppDatabase.instance.database; // pre-warm SQLite
  
  // Initialize connectivity service (checks initial state + sets up listeners)
  await ConnectivityService.instance.init();
  
  // Listen for reconnection events and flush pending mutations
  ConnectivityService.instance.onConnected.listen(
    (_) {
      print('[Main] Connectivity restored → flushing sync queue');
      SqliteSyncService.instance.flush();
    },
  );

  // Also flush on startup if already online (catches pending mutations from crashes)
  if (ConnectivityService.instance.isOnlineCached) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 500)); // Allow UI to settle
      print('[Main] App started while online → flushing pending mutations');
      await SqliteSyncService.instance.flush();
    });
  }

  runApp(const App());
}
