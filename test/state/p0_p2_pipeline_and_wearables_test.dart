import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/services/wearable_telemetry_bridge.dart';
import 'package:valence_app/state/engine_persistence.dart';
import 'package:valence_app/state/pkpd_recompute_pipeline.dart';

void main() {
  group('P0-P2 Client Persistence & Pipeline Wearable Integration', () {
    test('EnginePersistence round-trips DoseExtras meal_state and consumption_duration_h per §20.5', () {
      final drug = DrugRecord.fromRawJson({
        'drug_id': 'mph_client_test',
        'name': 'Methylphenidate',
        'ddi_class': 'stimulant',
        'model_type': 'one_compartment',
        'group_id': 'mph',
        'dose_unit': 'mg',
        'display_unit': 'ng/mL',
        'molecular_weight': 233.31,
        'meal_lag_scale': 1.1,
        'routes': [
          {'route': 'oral'},
        ],
        'parameters': {
          'ka': 1.6,
          'half_life': 3.5,
          'volume_of_distribution': 2.65,
          'bioavailability': 0.30,
        },
      }, strict: true);

      final engine = ValenceEngine();
      engine.registerDrugs([drug]);
      engine.setWeight(68.0);
      engine.addDose(
        const DoseRecord(
          doseId: 'dose_meal_1',
          drugId: 'mph_client_test',
          doseAmount: 20.0,
          timestamp: 8.5,
          route: 'oral',
          inputUnit: 'mg',
          extras: DoseExtras(
            mealState: MealState.full,
            consumptionDurationH: 0.75,
          ),
        ),
      );

      final exported = EnginePersistence.buildExportPayload(
        engine: engine,
        plans: const [],
        includeExtras: true,
      );
      final encoded = jsonEncode(exported);

      final restoredEngine = ValenceEngine();
      restoredEngine.registerDrugs([drug]);
      EnginePersistence.ingestDosesJson(encoded, restoredEngine);

      final restoredDoses = restoredEngine.getAllDoses();
      expect(restoredDoses, hasLength(1));
      expect(restoredDoses.single.extras?.mealState, MealState.full);
      expect(
        restoredDoses.single.extras?.consumptionDurationH,
        closeTo(0.75, 1e-9),
      );
    });

    test('runPkpdRecomputePipeline calibrates personal MAP, Sleep Horizon, IIV bands, and combined depression from wearable adapter bundle', () async {
      final mph = DrugRecord.fromRawJson({
        'drug_id': 'mph_pipe',
        'name': 'Methylphenidate',
        'ddi_class': 'stimulant',
        'journal_group': 'prescription',
        'tags': ['journal'],
        'model_type': 'one_compartment',
        'group_id': 'mph_pipe',
        'dose_unit': 'mg',
        'display_unit': 'ng/mL',
        'molecular_weight': 233.31,
        'routes': [
          {'route': 'oral'},
        ],
        'parameters': {
          'ka': 1.6,
          'half_life': 3.5,
          'volume_of_distribution': 2.65,
          'bioavailability': 0.30,
        },
        'dosage_tiers': {
          'unit': 'mg',
          'threshold': 5,
          'light': 10,
          'common': 20,
          'strong': 40,
          'danger': 60,
        },
        'sleep_pharmacology': {
          'wake_drive': 1.0,
          'hr_bpm_at_ec50': 15.0,
          'iiv': {'omega_cl': 0.30, 'omega_lag': 0.25, 'omega_ec50': 0.28},
        },
      }, strict: true);

      final doses = const [
        DoseRecord(
          doseId: 'd1',
          drugId: 'mph_pipe',
          doseAmount: 25.0,
          timestamp: 14.0,
          route: 'oral',
        ),
      ];

      final adapter = InMemoryWearableTelemetryAdapter(
        initialBundle: const WearableTelemetryBundle(
          restingHrBaselineBpm: 65.0,
          heartRates: [
            HeartRateSample(timestampH: 15.5, bpm: 88.0),
            HeartRateSample(timestampH: 17.5, bpm: 86.0),
            HeartRateSample(timestampH: 18.2, bpm: 162.0), // workout spike (masked)
            HeartRateSample(timestampH: 20.5, bpm: 83.0),
            HeartRateSample(timestampH: 22.0, bpm: 80.0),
          ],
          exercises: [
            ExerciseActivitySample(
              startTimeH: 18.0,
              endTimeH: 18.5,
              intensityMet: 7.5,
              activityType: 'cycling',
            ),
          ],
          sleepSessions: [
            SleepSessionSample(
              bedTimeH: 28.0,
              sleepOnsetTimeH: 28.5, // 04:30 AM delayed sleep onset (slow clearance)
              wakeTimeH: 34.5,
            ),
          ],
          checkIns: [
            SubjectiveCheckInSample(
              timestampH: 16.0,
              effectIntensity0To1: 0.72,
              focusSigned: 0.65,
              prompted: true,
            ),
          ],
        ),
      );

      final registry = WearableTelemetryRegistry(adapters: [adapter]);
      final telemetry = await registry.fetchMergedTelemetry(
        const WearableSyncWindow(startH: 0.0, endH: 36.0),
      );

      final resp = runPkpdRecomputePipeline(
        PkpdRecomputeRequest(
          generation: 1,
          doses: doses,
          drugsById: {'mph_pipe': mph},
          labResults: const [],
          calibrationModel: CalibrationModelType.ouKalman,
          weightKg: 70.0,
          ddiConfig: DdiConfig.empty,
          nowH: 18.0,
          wearableTelemetry: telemetry,
          sleepProfile: const SleepHorizonProfile(
            wakeClockHour: 7.0,
            habitualBedClockHour: 23.0,
            epochZeroClockHour: 0.0,
          ),
          computeIivBands: true,
        ),
      );

      expect(resp.personalMapPosterior, isNotNull);
      expect(resp.personalMapPosterior!.excludedExerciseHrSamples, 1);
      expect(resp.personalMapPosterior!.heartRateObservations, 4);
      expect(resp.personalMapPosterior!.sleepObservations, 1);
      expect(resp.personalMapPosterior!.individual.etaCl, lessThan(0.0));
      expect(resp.sleepHorizon, isNotNull);
      expect(resp.bandedSleepHorizon, isNotNull);
      expect(resp.bandedSleepHorizon!.median.delayHours, greaterThan(0.5));
      expect(resp.iivPkBands, hasLength(1));

      // Verify MAP posterior feeds back into primary calibratedPkResults & EffectSummary.
      final rawAt22 = interpolateConcentration(
        resp.rawResults.single.timeH,
        resp.rawResults.single.concentrations,
        22.0,
      )!;
      final mapAt22 = interpolateConcentration(
        resp.calibratedPkResults.single.timeH,
        resp.calibratedPkResults.single.concentrations,
        22.0,
      )!;
      expect(mapAt22, greaterThan(rawAt22));
      expect(resp.effectSummaries.single.layeredShiftFactor, isNotNull);
      expect(resp.effectSummaries.single.layeredShiftFactor!, greaterThan(1.0));
    });
  });
}
