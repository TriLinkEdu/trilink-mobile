import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/di/injection_container.dart';
import 'core/database/app_database.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/sync_queue_service.dart';
import 'core/services/sqlite_sync_service.dart';
import 'core/services/telemetry_service.dart';
import 'core/routes/route_names.dart';
import 'features/auth/cubit/auth_cubit.dart';
import 'app.dart';

Future<void> main() async {
  // Release builds must not write request payloads to the device log.
  await runZoned(
    _start,
    zoneSpecification: kReleaseMode
        ? ZoneSpecification(print: (self, parent, zone, line) {})
        : null,
  );
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Note: Syncfusion license registration is no longer required for community/trial use.
  
  await initDependencies();
  await AppDatabase.instance.database; // pre-warm SQLite
  ConnectivityService.instance.syncQueue = sl<SyncQueueService>();
  ConnectivityService.instance.init();
  ConnectivityService.instance.onConnected.listen(
    (_) => SqliteSyncService.instance.flush(),
  );

  final auth = sl<AuthCubit>();
  final restored = await auth.tryRestoreSession();
  runApp(
    App(
      initialRoute: restored
          ? auth.homeRouteForRole(auth.currentRole)
          : RouteNames.login,
    ),
  );

  // Record cold start time after first frame
  WidgetsBinding.instance.addPostFrameCallback((_) {
    sl<TelemetryService>().logColdStartComplete();
  });
}
