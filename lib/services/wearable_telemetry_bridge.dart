import '../engine/index.dart';
import 'app_log.dart';

/// Biometric / activity stream categories supported by wearable adapters
/// (`spec/10` §10.11).
enum WearableDataCategory {
  heartRate('heart_rate'),
  restingHeartRate('resting_heart_rate'),
  sleepSession('sleep_session'),
  exerciseActivity('exercise_activity'),
  stepCount('step_count'),
  activeCalories('active_calories');

  const WearableDataCategory(this.id);
  final String id;
}

/// Lifecycle / authorization status of a [WearableTelemetryAdapter].
enum WearableAdapterAvailability {
  /// Native / cloud provider is connected and authorized to read telemetry.
  available('available'),

  /// Adapter interface is registered, awaiting platform plugin wiring (e.g.
  /// future HealthKit / Health Connect / Garmin / Oura native bridge).
  adapterNotInstalled('adapter_not_installed'),

  /// Current host OS does not support this provider (e.g. HealthKit on Windows).
  unsupportedPlatform('unsupported_platform'),

  /// Provider exists on this OS, awaiting user permission grant.
  permissionRequired('permission_required'),

  /// User explicitly declined or revoked read permissions.
  permissionDenied('permission_denied');

  const WearableAdapterAvailability(this.id);
  final String id;
}

/// Time window specification mapping wall-clock UTC timestamps onto Valence's
/// continuous engine hour axis (`timeH`) relative to [epochAnchorUtc].
class WearableSyncWindow {
  const WearableSyncWindow({
    required this.startH,
    required this.endH,
    this.epochAnchorUtc,
    this.categories = const {
      WearableDataCategory.heartRate,
      WearableDataCategory.restingHeartRate,
      WearableDataCategory.sleepSession,
      WearableDataCategory.exerciseActivity,
      WearableDataCategory.stepCount,
      WearableDataCategory.activeCalories,
    },
  });

  /// Constructs a [WearableSyncWindow] from wall-clock [start] and [end]
  /// anchored to [epochAnchor] (`timeH == 0.0`).
  factory WearableSyncWindow.fromDateTimes({
    required DateTime start,
    required DateTime end,
    required DateTime epochAnchor,
    Set<WearableDataCategory>? categories,
  }) {
    final anchorUtc = epochAnchor.toUtc();
    return WearableSyncWindow(
      startH: dateTimeToEngineHour(start, epochAnchor: anchorUtc),
      endH: dateTimeToEngineHour(end, epochAnchor: anchorUtc),
      epochAnchorUtc: anchorUtc,
      categories:
          categories ??
          const {
            WearableDataCategory.heartRate,
            WearableDataCategory.restingHeartRate,
            WearableDataCategory.sleepSession,
            WearableDataCategory.exerciseActivity,
            WearableDataCategory.stepCount,
            WearableDataCategory.activeCalories,
          },
    );
  }

  final double startH;
  final double endH;
  final DateTime? epochAnchorUtc;
  final Set<WearableDataCategory> categories;

  static double dateTimeToEngineHour(
    DateTime timestamp, {
    required DateTime epochAnchor,
  }) {
    final diffMs =
        timestamp.toUtc().millisecondsSinceEpoch -
        epochAnchor.toUtc().millisecondsSinceEpoch;
    return diffMs / 3600000.0;
  }

  static DateTime engineHourToDateTime(
    double timeH, {
    required DateTime epochAnchor,
  }) {
    final offsetMs = (timeH * 3600000.0).round();
    return DateTime.fromMillisecondsSinceEpoch(
      epochAnchor.toUtc().millisecondsSinceEpoch + offsetMs,
      isUtc: true,
    );
  }
}

/// Optional low-level delegate signature allowing future native plugins
/// (Apple HealthKit, Android Health Connect, Garmin, Oura, etc.) to supply
/// raw records without coupling `state/` or `ui/` to platform channels.
typedef WearableNativeFetchDelegate =
    Future<WearableTelemetryBundle> Function(WearableSyncWindow window);

typedef WearableNativeAuthDelegate =
    Future<bool> Function(Set<WearableDataCategory> categories);

typedef WearableNativeAvailabilityDelegate =
    Future<WearableAdapterAvailability> Function();

/// Provider-agnostic adapter contract for reading heart rate, sleep, and
/// exercise/movement telemetry into Valence's local-only PK/PD calibration
/// engine (`spec/10` §10.11).
abstract class WearableTelemetryAdapter {
  const WearableTelemetryAdapter();

  /// Stable unique identifier (e.g. `'apple_healthkit'`, `'health_connect'`).
  String get adapterId;

  /// Canonical engine provider tag attached to emitted samples.
  WearableProviderKind get providerKind;

  /// Categories supported by this adapter implementation.
  Set<WearableDataCategory> get supportedCategories;

  /// Probes whether this adapter is available and authorized on the host OS.
  Future<WearableAdapterAvailability> checkAvailability();

  /// Requests read-only user authorization for [categories] (defaults to
  /// [supportedCategories]). Never requests write access unless explicitly
  /// opted in by a future exporter.
  Future<bool> requestAuthorization({Set<WearableDataCategory>? categories});

  /// Fetches normalized heart-rate, exercise, and sleep telemetry inside
  /// [window].
  Future<WearableTelemetryBundle> fetchTelemetry(WearableSyncWindow window);
}

/// Deterministic in-memory / JSON-fixture adapter for automated tests, offline
/// JSON imports, and synthetic physiological replay.
class InMemoryWearableTelemetryAdapter extends WearableTelemetryAdapter {
  InMemoryWearableTelemetryAdapter({
    this.adapterId = 'in_memory_fixture',
    this.providerKind = WearableProviderKind.syntheticTest,
    WearableTelemetryBundle initialBundle = WearableTelemetryBundle.empty,
    this.availability = WearableAdapterAvailability.available,
  }) : _bundle = initialBundle;

  @override
  final String adapterId;

  @override
  final WearableProviderKind providerKind;

  WearableAdapterAvailability availability;
  WearableTelemetryBundle _bundle;

  WearableTelemetryBundle get bundle => _bundle;

  void setBundle(WearableTelemetryBundle next) {
    _bundle = next;
  }

  @override
  Set<WearableDataCategory> get supportedCategories =>
      WearableDataCategory.values.toSet();

  @override
  Future<WearableAdapterAvailability> checkAvailability() async => availability;

  @override
  Future<bool> requestAuthorization({
    Set<WearableDataCategory>? categories,
  }) async {
    if (availability == WearableAdapterAvailability.permissionRequired) {
      availability = WearableAdapterAvailability.available;
    }
    return availability == WearableAdapterAvailability.available;
  }

  @override
  Future<WearableTelemetryBundle> fetchTelemetry(
    WearableSyncWindow window,
  ) async {
    if (availability != WearableAdapterAvailability.available) {
      return WearableTelemetryBundle.empty;
    }
    final wantHr =
        window.categories.contains(WearableDataCategory.heartRate) ||
        window.categories.contains(WearableDataCategory.restingHeartRate);
    final wantEx =
        window.categories.contains(WearableDataCategory.exerciseActivity) ||
        window.categories.contains(WearableDataCategory.stepCount) ||
        window.categories.contains(WearableDataCategory.activeCalories);
    final wantSleep = window.categories.contains(
      WearableDataCategory.sleepSession,
    );

    return WearableTelemetryBundle(
      restingHrBaselineBpm: _bundle.restingHrBaselineBpm,
      heartRates: !wantHr
          ? const []
          : [
              for (final hr in _bundle.heartRates)
                if (hr.timestampH >= window.startH &&
                    hr.timestampH <= window.endH)
                  hr,
            ],
      exercises: !wantEx
          ? const []
          : [
              for (final ex in _bundle.exercises)
                if (ex.endTimeH >= window.startH &&
                    ex.startTimeH <= window.endH)
                  ex,
            ],
      sleepSessions: !wantSleep
          ? const []
          : [
              for (final s in _bundle.sleepSessions)
                if (s.wakeTimeH >= window.startH &&
                    (s.bedTimeH ?? s.sleepOnsetTimeH) <= window.endH)
                  s,
            ],
      checkIns: [
        for (final ci in _bundle.checkIns)
          if (ci.timestampH >= window.startH && ci.timestampH <= window.endH)
            ci,
      ],
    );
  }
}

/// Extension point for Apple HealthKit (`HKHealthStore` on iOS / macOS).
///
/// Defaults cleanly to [WearableAdapterAvailability.adapterNotInstalled] until
/// a native `MethodChannel` / HealthKit delegate is injected at app bootstrap.
class AppleHealthKitWearableAdapter extends WearableTelemetryAdapter {
  const AppleHealthKitWearableAdapter({
    this.availabilityDelegate,
    this.authDelegate,
    this.fetchDelegate,
  });

  final WearableNativeAvailabilityDelegate? availabilityDelegate;
  final WearableNativeAuthDelegate? authDelegate;
  final WearableNativeFetchDelegate? fetchDelegate;

  @override
  String get adapterId => 'apple_healthkit';

  @override
  WearableProviderKind get providerKind => WearableProviderKind.appleHealthKit;

  @override
  Set<WearableDataCategory> get supportedCategories => const {
    WearableDataCategory.heartRate,
    WearableDataCategory.restingHeartRate,
    WearableDataCategory.sleepSession,
    WearableDataCategory.exerciseActivity,
    WearableDataCategory.stepCount,
    WearableDataCategory.activeCalories,
  };

  @override
  Future<WearableAdapterAvailability> checkAvailability() async {
    if (availabilityDelegate != null) return availabilityDelegate!();
    if (fetchDelegate != null) return WearableAdapterAvailability.available;
    return WearableAdapterAvailability.adapterNotInstalled;
  }

  @override
  Future<bool> requestAuthorization({
    Set<WearableDataCategory>? categories,
  }) async {
    if (authDelegate != null) {
      return authDelegate!(categories ?? supportedCategories);
    }
    return fetchDelegate != null;
  }

  @override
  Future<WearableTelemetryBundle> fetchTelemetry(
    WearableSyncWindow window,
  ) async {
    if (fetchDelegate == null) return WearableTelemetryBundle.empty;
    return fetchDelegate!(window);
  }
}

/// Extension point for Android Health Connect (`androidx.health.connect`).
///
/// Defaults cleanly to [WearableAdapterAvailability.adapterNotInstalled] until
/// an Android Health Connect delegate is injected at app bootstrap.
class AndroidHealthConnectWearableAdapter extends WearableTelemetryAdapter {
  const AndroidHealthConnectWearableAdapter({
    this.availabilityDelegate,
    this.authDelegate,
    this.fetchDelegate,
  });

  final WearableNativeAvailabilityDelegate? availabilityDelegate;
  final WearableNativeAuthDelegate? authDelegate;
  final WearableNativeFetchDelegate? fetchDelegate;

  @override
  String get adapterId => 'android_health_connect';

  @override
  WearableProviderKind get providerKind =>
      WearableProviderKind.androidHealthConnect;

  @override
  Set<WearableDataCategory> get supportedCategories => const {
    WearableDataCategory.heartRate,
    WearableDataCategory.restingHeartRate,
    WearableDataCategory.sleepSession,
    WearableDataCategory.exerciseActivity,
    WearableDataCategory.stepCount,
    WearableDataCategory.activeCalories,
  };

  @override
  Future<WearableAdapterAvailability> checkAvailability() async {
    if (availabilityDelegate != null) return availabilityDelegate!();
    if (fetchDelegate != null) return WearableAdapterAvailability.available;
    return WearableAdapterAvailability.adapterNotInstalled;
  }

  @override
  Future<bool> requestAuthorization({
    Set<WearableDataCategory>? categories,
  }) async {
    if (authDelegate != null) {
      return authDelegate!(categories ?? supportedCategories);
    }
    return fetchDelegate != null;
  }

  @override
  Future<WearableTelemetryBundle> fetchTelemetry(
    WearableSyncWindow window,
  ) async {
    if (fetchDelegate == null) return WearableTelemetryBundle.empty;
    return fetchDelegate!(window);
  }
}

/// Generic pluggable vendor adapter slot for Garmin, Oura, Fitbit, Whoop, or
/// local CSV/JSON watch exports.
class VendorWearableTelemetryAdapter extends WearableTelemetryAdapter {
  const VendorWearableTelemetryAdapter({
    required this.adapterId,
    required this.providerKind,
    this.supportedCategories = const {
      WearableDataCategory.heartRate,
      WearableDataCategory.restingHeartRate,
      WearableDataCategory.sleepSession,
      WearableDataCategory.exerciseActivity,
    },
    this.availabilityDelegate,
    this.authDelegate,
    this.fetchDelegate,
  });

  @override
  final String adapterId;

  @override
  final WearableProviderKind providerKind;

  @override
  final Set<WearableDataCategory> supportedCategories;

  final WearableNativeAvailabilityDelegate? availabilityDelegate;
  final WearableNativeAuthDelegate? authDelegate;
  final WearableNativeFetchDelegate? fetchDelegate;

  @override
  Future<WearableAdapterAvailability> checkAvailability() async {
    if (availabilityDelegate != null) return availabilityDelegate!();
    if (fetchDelegate != null) return WearableAdapterAvailability.available;
    return WearableAdapterAvailability.adapterNotInstalled;
  }

  @override
  Future<bool> requestAuthorization({
    Set<WearableDataCategory>? categories,
  }) async {
    if (authDelegate != null) {
      return authDelegate!(categories ?? supportedCategories);
    }
    return fetchDelegate != null;
  }

  @override
  Future<WearableTelemetryBundle> fetchTelemetry(
    WearableSyncWindow window,
  ) async {
    if (fetchDelegate == null) return WearableTelemetryBundle.empty;
    return fetchDelegate!(window);
  }
}

/// Multi-provider registry aggregating and deduplicating telemetry across
/// registered wearable adapters (Apple HealthKit, Android Health Connect,
/// Garmin, Oura, Fitbit, Whoop, or test fixtures).
class WearableTelemetryRegistry {
  WearableTelemetryRegistry({List<WearableTelemetryAdapter>? adapters}) {
    if (adapters != null) {
      for (final a in adapters) {
        register(a);
      }
    }
  }

  /// Default client registry pre-populated with HealthKit & Health Connect
  /// adapter slots ready for native delegate wiring.
  factory WearableTelemetryRegistry.withDefaultPlatformSlots() =>
      WearableTelemetryRegistry(
        adapters: const [
          AppleHealthKitWearableAdapter(),
          AndroidHealthConnectWearableAdapter(),
        ],
      );

  final Map<String, WearableTelemetryAdapter> _adapters = {};

  List<WearableTelemetryAdapter> get adapters =>
      List.unmodifiable(_adapters.values);

  WearableTelemetryAdapter? operator [](String adapterId) =>
      _adapters[adapterId];

  void register(WearableTelemetryAdapter adapter) {
    _adapters[adapter.adapterId] = adapter;
  }

  bool unregister(String adapterId) => _adapters.remove(adapterId) != null;

  /// Queries availability for every registered adapter.
  Future<Map<String, WearableAdapterAvailability>> checkAllAvailabilities() async {
    final out = <String, WearableAdapterAvailability>{};
    for (final entry in _adapters.entries) {
      try {
        out[entry.key] = await entry.value.checkAvailability();
      } on Object catch (e) {
        appLog('WearableTelemetryRegistry.checkAvailability(${entry.key}) failed: $e');
        out[entry.key] = WearableAdapterAvailability.adapterNotInstalled;
      }
    }
    return out;
  }

  /// Fetches and merges telemetry across all currently [available] adapters
  /// (or a specific subset [onlyAdapterIds]), isolating individual provider
  /// errors so one failing watch sync never blocks the rest.
  Future<WearableTelemetryBundle> fetchMergedTelemetry(
    WearableSyncWindow window, {
    Set<String>? onlyAdapterIds,
  }) async {
    var merged = WearableTelemetryBundle.empty;
    for (final entry in _adapters.entries) {
      if (onlyAdapterIds != null && !onlyAdapterIds.contains(entry.key)) {
        continue;
      }
      try {
        final status = await entry.value.checkAvailability();
        if (status != WearableAdapterAvailability.available) continue;
        final slice = await entry.value.fetchTelemetry(window);
        if (!slice.isEmpty) {
          merged = merged.merge(slice);
        }
      } on Object catch (e) {
        appLog('WearableTelemetryRegistry.fetchTelemetry(${entry.key}) failed: $e');
      }
    }
    return merged;
  }
}
