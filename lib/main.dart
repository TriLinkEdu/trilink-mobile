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
  ConnectivityService.instance.init();
  ConnectivityService.instance.onConnected.listen(
    (_) => SqliteSyncService.instance.flush(),
  );
  runApp(const App());
}
