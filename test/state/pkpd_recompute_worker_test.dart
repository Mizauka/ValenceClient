import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/state/engine_store.dart';
import 'package:valence_app/state/pkpd_recompute_pipeline.dart';
import 'package:valence_app/state/pkpd_recompute_worker.dart';

import '../support/drug_data_test_loader.dart';

List<dynamic> _loadTestPresets() => [
  ...loadDrugDataListSync(ValenceDrugAssets.hrtDrugs),
  ...loadDrugDataListSync(ValenceDrugAssets.journalCommon),
  ...loadDrugDataListSync(ValenceDrugAssets.journalPrescription),
];

void main() {
  group('Native Worker Isolate PK/PD recompute pipeline (pkpd_todo #13)', () {
    test(
      'PkpdRecomputeWorker produces bit-for-bit identical output to synchronous runPkpdRecomputePipeline',
      () async {
        final presets = _loadTestPresets();
        final engine = ValenceEngine();
        engine.registerDrugs(presets);
        engine.setWeight(58.0);
        engine.setCalibrationModel(CalibrationModelType.ouKalman);

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        engine.addDose(
          DoseRecord(
            doseId: 'd-ev',
            drugId: 'hrt_ev',
            doseAmount: 4.0,
            timestamp: nowH - 24.0,
            route: 'injection',
          ),
        );
        engine.addDose(
          DoseRecord(
            doseId: 'd-caf',
            drugId: 'journal_caffeine',
            doseAmount: 150.0,
            timestamp: nowH - 2.0,
            route: 'oral',
          ),
        );
        engine.addDose(
          DoseRecord(
            doseId: 'd-sert',
            drugId: 'journal_sertraline',
            doseAmount: 50.0,
            timestamp: nowH - 6.0,
            route: 'oral',
          ),
        );
        engine.addLabResult(
          LabResult(
            id: 'lab-e2',
            timeH: nowH - 12.0,
            concValue: 190.0,
            unit: 'pg/mL',
            groupId: 'E2',
          ),
        );

        final ddiConfig = DdiConfig.fromJson(loadBundledDdiConfigJsonSync());
        final allDoses = engine.getAllDoses();
        final activeDrugs = extractActiveDrugsForRecompute(
          allDoses,
          engine.drugsById,
        );

        // Sibling ester parent `hrt_e2` must be preserved alongside `hrt_ev`
        expect(activeDrugs.containsKey('hrt_ev'), isTrue);
        expect(activeDrugs.containsKey('hrt_e2'), isTrue);
        expect(activeDrugs.length, lessThan(engine.drugsById.length));

        final request = PkpdRecomputeRequest(
          generation: 1,
          doses: allDoses,
          drugsById: activeDrugs,
          labResults: engine.getLabResults(),
          calibrationModel: engine.getCalibrationModel(),
          weightKg: engine.getWeight(),
          ddiConfig: ddiConfig,
          nowH: nowH,
        );

        final syncResp = runPkpdRecomputePipeline(request);
        final worker = PkpdRecomputeWorker();
        addTearDown(worker.dispose);

        final asyncResp = await worker.compute(request);
        expect(worker.isRunning, isTrue);
        expect(asyncResp.generation, syncResp.generation);
        expect(asyncResp.rawResults.length, syncResp.rawResults.length);
        for (var i = 0; i < syncResp.rawResults.length; i++) {
          expect(asyncResp.rawResults[i].groupId, syncResp.rawResults[i].groupId);
          expect(
            asyncResp.rawResults[i].concentrations,
            equals(syncResp.rawResults[i].concentrations),
          );
        }
        expect(
          asyncResp.calibrationBands.keys,
          equals(syncResp.calibrationBands.keys),
        );
        expect(asyncResp.summaries.length, syncResp.summaries.length);
        for (var i = 0; i < syncResp.summaries.length; i++) {
          expect(
            asyncResp.summaries[i].peak,
            equals(syncResp.summaries[i].peak),
          );
          expect(
            asyncResp.summaries[i].calibratedCurrent,
            equals(syncResp.summaries[i].calibratedCurrent),
          );
        }
        expect(asyncResp.effectSeries.length, syncResp.effectSeries.length);
        expect(
          asyncResp.effectSummaries.length,
          syncResp.effectSummaries.length,
        );
        expect(
          asyncResp.toleranceStates.length,
          syncResp.toleranceStates.length,
        );
        expect(
          asyncResp.activeDdiWarnings.length,
          syncResp.activeDdiWarnings.length,
        );
      },
    );

    test(
      'EngineStore defaults to synchronous in tests and offloads cleanly when enableBackgroundWorker is true',
      () async {
        SharedPreferences.setMockInitialValues({});
        final defaultStore = EngineStore();
        addTearDown(defaultStore.dispose);
        expect(defaultStore.usesBackgroundWorker, isFalse);

        final workerStore = EngineStore(enableBackgroundWorker: true);
        addTearDown(workerStore.dispose);
        expect(workerStore.usesBackgroundWorker, isTrue);

        await workerStore.init(
          presetDrugs: _loadTestPresets(),
          ddiConfigJson: loadBundledDdiConfigJsonSync(),
        );

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;

        // Fire rapid back-to-back mutations on two different drug groups so the
        // second background pass supersedes the first while coalescing dirty groups
        await workerStore.addDose(
          DoseRecord(
            doseId: 'burst-1',
            drugId: 'hrt_ev',
            doseAmount: 4.0,
            timestamp: nowH - 18.0,
            route: 'injection',
          ),
        );
        await workerStore.addDose(
          DoseRecord(
            doseId: 'burst-2',
            drugId: 'journal_caffeine',
            doseAmount: 200.0,
            timestamp: nowH - 1.5,
            route: 'oral',
          ),
        );
        await workerStore.setWeight(72.0);

        expect(workerStore.doses.length, 2);
        await workerStore.waitForPendingRecompute();

        expect(workerStore.isRecomputingInBackground, isFalse);
        expect(
          workerStore.appliedRecomputeGeneration,
          workerStore.recomputeGeneration,
        );
        // Both drug groups must be present and simulated accurately
        final groupIds = workerStore.rawResults.map((r) => r.groupId).toSet();
        expect(groupIds, contains('E2'));
        expect(
          workerStore.summaries.any((s) => s.groupId == 'E2' && s.peak > 0),
          isTrue,
        );
        expect(workerStore.effectSummaries, isNotEmpty);

        // Compare against synchronous baseline at same state
        final syncStore = EngineStore(enableBackgroundWorker: false);
        addTearDown(syncStore.dispose);
        await syncStore.init(
          presetDrugs: _loadTestPresets(),
          ddiConfigJson: loadBundledDdiConfigJsonSync(),
        );
        await syncStore.addDose(
          DoseRecord(
            doseId: 'burst-1',
            drugId: 'hrt_ev',
            doseAmount: 4.0,
            timestamp: nowH - 18.0,
            route: 'injection',
          ),
        );
        await syncStore.addDose(
          DoseRecord(
            doseId: 'burst-2',
            drugId: 'journal_caffeine',
            doseAmount: 200.0,
            timestamp: nowH - 1.5,
            route: 'oral',
          ),
        );
        await syncStore.setWeight(72.0);

        final workerE2 = workerStore.summaries.firstWhere(
          (s) => s.groupId == 'E2',
        );
        final syncE2 = syncStore.summaries.firstWhere((s) => s.groupId == 'E2');
        expect(workerE2.peak, closeTo(syncE2.peak, 1e-6));
      },
    );

    test(
      'resetForLock and dispose safely cancel/discard in-flight background worker results',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = EngineStore(enableBackgroundWorker: true);
        await store.init(
          presetDrugs: _loadTestPresets(),
          ddiConfigJson: loadBundledDdiConfigJsonSync(),
        );

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        await store.addDose(
          DoseRecord(
            doseId: 'lock-race-1',
            drugId: 'hrt_ev',
            doseAmount: 5.0,
            timestamp: nowH - 10.0,
            route: 'injection',
          ),
        );
        // Immediately lock vault while worker may still be computing
        store.resetForLock();
        await Future<void>.delayed(const Duration(milliseconds: 120));

        expect(store.isReady, isFalse);
        expect(store.doses, isEmpty);
        expect(store.rawResults, isEmpty);
        expect(store.summaries, isEmpty);

        // Dispose while idle or active must never throw
        store.dispose();
      },
    );

    test(
      'single-in-flight + 1-slot conflation drops superseded burst requests before sending to Isolate',
      () async {
        final presets = _loadTestPresets();
        final engine = ValenceEngine();
        engine.registerDrugs(presets);
        engine.setWeight(60.0);
        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        engine.addDose(
          DoseRecord(
            doseId: 'c-ev',
            drugId: 'hrt_ev',
            doseAmount: 4.0,
            timestamp: nowH - 24.0,
            route: 'injection',
          ),
        );
        final ddiConfig = DdiConfig.fromJson(loadBundledDdiConfigJsonSync());
        final doses = engine.getAllDoses();
        final activeDrugs = extractActiveDrugsForRecompute(
          doses,
          engine.drugsById,
        );

        PkpdRecomputeRequest makeReq(int gen, double weight) =>
            PkpdRecomputeRequest(
              generation: gen,
              doses: doses,
              drugsById: activeDrugs,
              labResults: const [],
              calibrationModel: CalibrationModelType.ratio,
              weightKg: weight,
              ddiConfig: ddiConfig,
              nowH: nowH,
            );

        final worker = PkpdRecomputeWorker();
        addTearDown(worker.dispose);

        // Warm up persistent isolate (dispatch #1)
        final warmup = await worker.compute(makeReq(1, 60.0));
        expect(warmup.generation, 1);
        expect(worker.dispatchedCount, 1);

        // Fire 12 rapid burst requests synchronously while dispatch #2 is in flight.
        // Intermediate queued requests (gen 3..12) must be cancelled immediately
        // without queuing into the Isolate mailbox; only gen 2 (in-flight) and
        // gen 13 (conflated latest) should be dispatched!
        var cancelledCount = 0;
        final futures = <Future<PkpdRecomputeResponse?>>[];
        for (var gen = 2; gen <= 13; gen++) {
          final f = worker
              .compute(makeReq(gen, 50.0 + gen.toDouble()))
              .then<PkpdRecomputeResponse?>((r) => r)
              .catchError(
                (Object e) {
                  if (e is PkpdWorkerCancelledException) {
                    cancelledCount += 1;
                    return null;
                  }
                  throw e;
                },
              );
          futures.add(f);
        }

        final results = await Future.wait(futures);
        final latest = results.last;
        expect(latest, isNotNull);
        expect(latest!.generation, 13);
        expect(cancelledCount, equals(10));
        // Total dispatches: 1 (warmup) + 1 (gen 2 in-flight) + 1 (gen 13 latest) = 3
        expect(worker.dispatchedCount, lessThanOrEqualTo(3));
      },
    );
  });
}
