import 'dart:async';
import 'package:flutter/material.dart';

import 'core/di/injection_container.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/local_cache_service.dart';
import 'core/services/telemetry_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Note: Syncfusion license registration is no longer required for community/trial use.
  
  try {
    await initDependencies();
    print('✓ Dependencies initialized');

    // Cleanup old cache entries on app startup
    unawaited(sl<LocalCacheService>().cleanupOldEntries());
    print('✓ Cache cleanup scheduled');

    // Start real connectivity monitoring (updates OfflineBanner + flushes sync queue)
    await sl<ConnectivityService>().init();
    print('✓ Connectivity service initialized');

    runApp(const App());
    print('✓ App widget created');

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
