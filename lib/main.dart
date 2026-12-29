import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'core/di/injection_container.dart';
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
  await initDependencies();

  final auth = sl<AuthCubit>();
  final restored = await auth.tryRestoreSession();
  final initialRoute = restored
      ? auth.homeRouteForRole(auth.currentRole)
      : RouteNames.login;

  runApp(App(initialRoute: initialRoute));
}
