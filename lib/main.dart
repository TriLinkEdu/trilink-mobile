import 'dart:async';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_core/core.dart';
import 'core/di/injection_container.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/local_cache_service.dart';
import 'core/services/telemetry_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Register Syncfusion license
  // Get your free license at: https://www.syncfusion.com/account/register
  SyncfusionLicense.registerLicense('YOUR_SYNCFUSION_LICENSE_KEY_HERE');
  
  await initDependencies();

  // Cleanup old cache entries on app startup
  unawaited(sl<LocalCacheService>().cleanupOldEntries());

  // Start real connectivity monitoring (updates OfflineBanner + flushes sync queue)
  await sl<ConnectivityService>().init();

  runApp(const App());

  // Record cold start time after first frame
  WidgetsBinding.instance.addPostFrameCallback((_) {
    sl<TelemetryService>().logColdStartComplete();
  });
}
