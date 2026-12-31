import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/i18n/i18n.dart';
import 'package:valence_app/state/engine_store.dart';
import 'package:valence_app/ui/views/curve/curve_card_builders.dart';

import '../support/drug_data_test_loader.dart';

List<dynamic> _loadPresets() => [
  ...loadDrugDataListSync(ValenceDrugAssets.hrtDrugs),
  ...loadDrugDataListSync(ValenceDrugAssets.journalCommon),
  ...loadDrugDataListSync(ValenceDrugAssets.journalPrescription),
  ...loadDrugDataListSync(ValenceDrugAssets.journalChinaClass2),
];

void main() {
  group('PK Calibration -> PD / Tolerance / DDI Integration (pkpd_todo #5)', () {
    test(
      'lab calibration feeds calibrated PK into PD occupancy, acute effect, and tolerance with [0.25x, 4.0x] physiological clamping',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = EngineStore(enableBackgroundWorker: false);
        addTearDown(store.dispose);

        await store.init(
          presetDrugs: _loadPresets(),
          ddiConfigJson: loadBundledDdiConfigJsonSync(),
        );
        await store.setWeight(60.0);

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        // 5 days of low-dose Sertraline (25mg/d) so occupancy sits below ceiling
        for (var day = 4; day >= 0; day--) {
          await store.addDose(
            DoseRecord(
              doseId: 'sert-$day',
              drugId: 'journal_sertraline',
              doseAmount: 25.0,
              timestamp: nowH - day * 24.0 - 4.0,
              route: 'oral',
            ),
          );
        }
        // Recent Alprazolam dose (0.5mg) for acute PD + GABA_A tolerance
        await store.addDose(
          DoseRecord(
            doseId: 'alp-1',
            drugId: 'journal_alprazolam',
            doseAmount: 0.5,
            timestamp: nowH - 2.0,
            route: 'oral',
          ),
        );

        expect(store.isDrugLabCalibrated('journal_sertraline'), isFalse);
        expect(store.isDrugLabCalibrated('journal_alprazolam'), isFalse);

        final rawSertSim = store.rawResults.firstWhere(
          (r) => r.groupId == 'journal_sertraline',
        );
        final rawAlpSim = store.rawResults.firstWhere(
          (r) => r.groupId == 'journal_alprazolam',
        );
        final rawSertConc = interpolateConcentration(
          rawSertSim.timeH,
          rawSertSim.concentrations,
          nowH - 1.0,
        )!;
        final rawAlpConc = interpolateConcentration(
          rawAlpSim.timeH,
          rawAlpSim.concentrations,
          nowH - 1.0,
        )!;
        expect(rawSertConc, greaterThan(0));
        expect(rawAlpConc, greaterThan(0));

        final baseSertOcc = store.effectSummaries
            .firstWhere((e) => e.drugId == 'journal_sertraline')
            .currentIntensity;
        final baseAlpEff = store.effectSummaries
            .firstWhere((e) => e.drugId == 'journal_alprazolam')
            .rawCurrentIntensity!;
        final baseAlpTol = store
            .toleranceStateFor('journal_alprazolam')!
            .currentTolerance;

        // Add lab results showing ~2.5x higher systemic exposure
        await store.addLabResult(
          LabResult(
            id: 'lab-sert-high',
            timeH: nowH - 1.0,
            concValue: rawSertConc * 2.5,
            unit: rawSertSim.displayUnit,
            groupId: rawSertSim.groupId,
          ),
        );
        await store.addLabResult(
          LabResult(
            id: 'lab-alp-high',
            timeH: nowH - 1.0,
            concValue: rawAlpConc * 2.5,
            unit: rawAlpSim.displayUnit,
            groupId: rawAlpSim.groupId,
          ),
        );

        expect(store.isDrugLabCalibrated('journal_sertraline'), isTrue);
        expect(store.isDrugLabCalibrated('journal_alprazolam'), isTrue);

        final calSertSummary = store.effectSummaries.firstWhere(
          (e) => e.drugId == 'journal_sertraline',
        );
        final calAlpSummary = store.effectSummaries.firstWhere(
          (e) => e.drugId == 'journal_alprazolam',
        );
        expect(calSertSummary.isLabCalibrated, isTrue);
        expect(calAlpSummary.isLabCalibrated, isTrue);

        // Raw baseline PK stays untouched while calibrated PK drives higher PD & tolerance
        final rawSertAfter = store.rawResults.firstWhere(
          (r) => r.groupId == 'journal_sertraline',
        );
        expect(
          interpolateConcentration(
            rawSertAfter.timeH,
            rawSertAfter.concentrations,
            nowH - 1.0,
          ),
          closeTo(rawSertConc, 1e-6),
        );
        expect(calSertSummary.currentIntensity, greaterThan(baseSertOcc));
        expect(calAlpSummary.rawCurrentIntensity!, greaterThan(baseAlpEff));
        final calAlpTol = store
            .toleranceStateFor('journal_alprazolam')!
            .currentTolerance;
        expect(calAlpTol, greaterThan(baseAlpTol));

        // Extreme outlier lab (50x) must be clamped to <= 4.0x in calibratedPkResults
        await store.removeLabResult('lab-alp-high');
        await store.addLabResult(
          LabResult(
            id: 'lab-alp-outlier',
            timeH: nowH - 1.0,
            concValue: rawAlpConc * 50.0,
            unit: rawAlpSim.displayUnit,
            groupId: rawAlpSim.groupId,
          ),
        );
        final clampedAlpSim = store.calibratedPkResults.firstWhere(
          (r) => r.groupId == 'journal_alprazolam',
        );
        final rawAlpSimAgain = store.rawResults.firstWhere(
          (r) => r.groupId == 'journal_alprazolam',
        );
        for (var i = 0; i < clampedAlpSim.concentrations.length; i++) {
          final rawC = rawAlpSimAgain.concentrations[i];
          if (rawC > 1e-9) {
            expect(
              clampedAlpSim.concentrations[i] / rawC,
              lessThanOrEqualTo(kDefaultCalibratedPdMaxRatio + 1e-6),
            );
          }
        }
      },
    );

    test(
      '4-locale labCalibratedPdBadge, PdTargetGroup.net meta, and MW-safe molar home filtering work cleanly',
      () {
        for (final loc in VlLocale.values) {
          final clinical = getTvpMessages(loc).clinical;
          expect(clinical.labCalibratedPdBadge, isNotEmpty);
          expect(clinical.targetGroupLabel(PdTargetGroup.net), 'NE / NET');
        }

        final netMeta = buildOccupancyHeaderMeta([
          const EffectSummary(
            drugId: 'journal_nortriptyline',
            name: 'Nortriptyline',
            hasExactDuration: false,
            doseCount: 1,
            currentIntensity: 0.75,
            peakIntensity: 0.80,
            peakTimeH: 100.0,
            overTimeH: 200.0,
            phase: EffectPhase.peak,
            latestRoute: 'oral',
            pdMode: PdMode.occupancy,
            targetGroup: PdTargetGroup.net,
            therapeuticLow: 0.60,
            therapeuticHigh: 0.85,
          ),
        ]);
        expect(netMeta, contains('NET'));

        // Molar summary with known MW (Lithium) and missing MW (custom drug) never throw
        final liActive = isPkSummaryActiveForHome(
          const SubstanceSummary(
            name: 'Lithium',
            groupId: 'journal_lithium_carbonate',
            unit: 'mmol/L',
            molecularWeight: 6.94,
            peak: 0.9,
            peakTimeH: 100.0,
            current: 0.8,
            hasCalibration: false,
          ),
          doses: const [],
          allDrugs: const [],
          nowH: 105.0,
        );
        expect(liActive, isTrue);

        final customMolarActive = isPkSummaryActiveForHome(
          const SubstanceSummary(
            name: 'CustomMolar',
            groupId: 'custom_molar',
            unit: 'mmol/L',
            molecularWeight: null,
            peak: 0.5,
            peakTimeH: 100.0,
            current: 0.4,
            hasCalibration: false,
          ),
          doses: const [],
          allDrugs: const [],
          nowH: 105.0,
        );
        expect(customMolarActive, isTrue);
      },
    );

    test(
      'EngineStore passes PK tails and ddi_washout_h into active DDI evaluation',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = EngineStore(enableBackgroundWorker: false);
        addTearDown(store.dispose);

        await store.init(
          presetDrugs: _loadPresets(),
          ddiConfigJson: loadBundledDdiConfigJsonSync(),
        );

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        // Irreversible MAOI phenelzine stopped 7 days ago is still inside its 14-day washout (336h)
        // when paired with an SSRI sertraline taken today!
        await store.addDose(
          DoseRecord(
            doseId: 'maoi-1',
            drugId: 'journal_phenelzine',
            doseAmount: 30.0,
            timestamp: nowH - 7 * 24.0,
            route: 'oral',
          ),
        );
        await store.addDose(
          DoseRecord(
            doseId: 'ssri-1',
            drugId: 'journal_sertraline',
            doseAmount: 50.0,
            timestamp: nowH - 2.0,
            route: 'oral',
          ),
        );

        expect(
          store.activeDdiWarnings,
          isNotEmpty,
          reason:
              'Phenelzine 14-day ddi_washout_h (336h) + Sertraline must trigger active serotonin DDI warning',
        );
        expect(
          store.activeDdiWarnings.any((w) => w.severity == DdiSeverity.danger),
          isTrue,
        );

        // Snapshot DDI warnings must stay aligned with EngineStore calibrated PK pipeline
        final snap = store.snapshotAt(nowH);
        expect(
          snap.activeDdiWarnings.map((w) => w.id).toList(),
          equals(store.activeDdiWarnings.map((w) => w.id).toList()),
        );
      },
    );
  });
}
