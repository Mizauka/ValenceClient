import 'package:flutter_test/flutter_test.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/services/wearable_telemetry_bridge.dart';

void main() {
  group('WearableTelemetryBridge & Multi-Provider Adapter Registry', () {
    test('default platform slots report adapterNotInstalled until native delegates are wired', () async {
      final registry = WearableTelemetryRegistry.withDefaultPlatformSlots();
      final statuses = await registry.checkAllAvailabilities();

      expect(
        statuses['apple_healthkit'],
        WearableAdapterAvailability.adapterNotInstalled,
      );
      expect(
        statuses['android_health_connect'],
        WearableAdapterAvailability.adapterNotInstalled,
      );

      final empty = await registry.fetchMergedTelemetry(
        const WearableSyncWindow(startH: 0.0, endH: 48.0),
      );
      expect(empty.isEmpty, isTrue);
    });

    test('WearableSyncWindow converts wall-clock DateTime and engine timeH losslessly', () {
      final anchor = DateTime.utc(2027, 1, 1, 0, 0);
      final start = DateTime.utc(2027, 1, 1, 7, 30);
      final end = DateTime.utc(2027, 1, 2, 8, 15);

      final win = WearableSyncWindow.fromDateTimes(
        start: start,
        end: end,
        epochAnchor: anchor,
      );
      expect(win.startH, closeTo(7.5, 1e-9));
      expect(win.endH, closeTo(32.25, 1e-9));
      expect(
        WearableSyncWindow.engineHourToDateTime(win.endH, epochAnchor: anchor),
        equals(end),
      );
    });

    test('merges and deduplicates Apple HealthKit, Android Health Connect, and Oura mock delegates', () async {
      final healthKit = AppleHealthKitWearableAdapter(
        fetchDelegate: (window) async => const WearableTelemetryBundle(
          restingHrBaselineBpm: 64.0,
          heartRates: [
            HeartRateSample(
              timestampH: 10.0,
              bpm: 78.0,
              source: WearableProviderKind.appleHealthKit,
            ),
            HeartRateSample(
              timestampH: 12.2,
              bpm: 166.0,
              source: WearableProviderKind.appleHealthKit,
            ),
          ],
          exercises: [
            ExerciseActivitySample(
              startTimeH: 12.0,
              endTimeH: 12.6,
              intensityMet: 7.8,
              steps: 5400,
              activeKcal: 410.0,
              activityType: 'running',
              source: WearableProviderKind.appleHealthKit,
            ),
          ],
        ),
      );

      final healthConnect = AndroidHealthConnectWearableAdapter(
        availabilityDelegate: () async =>
            WearableAdapterAvailability.permissionDenied,
        fetchDelegate: (_) async => throw StateError('must not fetch when denied'),
      );

      final ouraRing = VendorWearableTelemetryAdapter(
        adapterId: 'oura_ring',
        providerKind: WearableProviderKind.oura,
        fetchDelegate: (window) async => const WearableTelemetryBundle(
          sleepSessions: [
            SleepSessionSample(
              bedTimeH: 23.2,
              sleepOnsetTimeH: 23.6,
              wakeTimeH: 31.1,
              deepSleepH: 1.5,
              remSleepH: 1.8,
              restingHrDuringSleepBpm: 56.0,
              source: WearableProviderKind.oura,
            ),
          ],
        ),
      );

      final fixture = InMemoryWearableTelemetryAdapter(
        initialBundle: const WearableTelemetryBundle(
          heartRates: [
            // Out-of-window sample at -5 h must be filtered out.
            HeartRateSample(
              timestampH: -5.0,
              bpm: 65.0,
              source: WearableProviderKind.syntheticTest,
            ),
            HeartRateSample(
              timestampH: 15.0,
              bpm: 74.0,
              source: WearableProviderKind.syntheticTest,
            ),
          ],
        ),
      );

      final registry = WearableTelemetryRegistry(
        adapters: [healthKit, healthConnect, ouraRing, fixture],
      );

      final merged = await registry.fetchMergedTelemetry(
        const WearableSyncWindow(startH: 0.0, endH: 36.0),
      );

      expect(merged.restingHrBaselineBpm, 64.0);
      expect(merged.heartRates, hasLength(3));
      expect(merged.exercises, hasLength(1));
      expect(merged.sleepSessions, hasLength(1));

      // Verify workout HR at 12.2 h is automatically excluded while 10.0 h and
      // 15.0 h remain clean delta-HR observations.
      final clean = merged.extractCleanDeltaHeartRates();
      expect(clean.excludedExerciseCount, 1);
      expect(clean.points, hasLength(2));
      expect(clean.points.first.deltaBpm, closeTo(14.0, 1e-6));
    });
  });
}
