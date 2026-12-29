import '../constants/api_constants.dart';

/// Feature flags for controlling app behavior
///
/// Use these flags to toggle between mock data and real API calls
/// without changing UI code.
class FeatureFlags {
  FeatureFlags._();

  /// Source of truth lives in [ApiConstants.useRealApi]
  static const bool useRealApi = ApiConstants.useRealApi;

  /// Set to true to show debug  info in UI (like data source indicator)
  static const bool showDebugInfo = true;

  /// Set to true to enable verbose logging
  static const bool verboseLogging = false;

  /// Set to true to simulate slow network (adds delay to API calls)
  static const bool simulateSlowNetwork = false;

  /// Network delay in milliseconds (only if simulateSlowNetwork is true)
  static const int networkDelayMs = 1000;

  /// Set to true to enable offline mode testing
  static const bool offlineMode = false;
}
