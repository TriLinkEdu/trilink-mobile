import 'dart:async';
import 'package:flutter/material.dart';

import 'core/di/injection_container.dart';
import 'core/database/app_database.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/local_cache_service.dart';
import 'core/services/sqlite_sync_service.dart';
import 'core/services/telemetry_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Note: Syncfusion license registration is no longer required for community/trial use.
  
  await initDependencies();
  await AppDatabase.instance.database; // pre-warm SQLite
  ConnectivityService.instance.init();
  ConnectivityService.instance.onConnected.listen(
    (_) => SqliteSyncService.instance.flush(),
  );
  runApp(const App());

    // Record cold start time after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      sl<TelemetryService>().logColdStartComplete();
    });
  } catch (e, stackTrace) {
    print('✗ Error during app initialization: $e');
    print('Stacktrace: $stackTrace');
    runApp(MaterialApp(
      home: Scaffold(
        body: Center(
          child: Text('Initialization Error:\n$e'),
        ),
      ),
    ));
  }
}
