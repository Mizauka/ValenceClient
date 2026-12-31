import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/main.dart';
import 'package:valence_app/state/app_scope.dart';
import 'package:valence_app/ui/views/insights/insights_models.dart';
import 'package:valence_app/ui/views/tools/tools_math.dart';

import '../support/drug_data_test_loader.dart';

void main() {
  group('computeSteadyState with optional Bateman absorption rate ka', () {
    test('preserves IV bolus exact formulas when absorptionRateKa is omitted', () {
      final iv = computeSteadyState(
        doseMg: 20,
        intervalH: 24,
        halfLifeH: 24,
        bioavailability: 1.0,
      );
      expect(iv.ka, isNull);
      expect(iv.tMaxSteadyH, isNull);
      expect(iv.accumulationR, closeTo(2.0, 1e-6));
      expect(iv.peakBodyMg, closeTo(40.0, 1e-6));
      expect(iv.troughBodyMg, closeTo(20.0, 1e-6));
      expect(iv.peakTroughRatio, closeTo(2.0, 1e-6));
    });

    test('extravascular Bateman model lowers peak/trough ratio while conserving mean body amount', () {
      const dose = 100.0;
      const tau = 12.0;
      const hl = 8.0;
      const f = 0.8;

      final iv = computeSteadyState(
        doseMg: dose,
        intervalH: tau,
        halfLifeH: hl,
        bioavailability: f,
      );
      final oralIr = computeSteadyState(
        doseMg: dose,
        intervalH: tau,
        halfLifeH: hl,
        bioavailability: f,
        absorptionRateKa: 1.0,
      );
      final oralEr = computeSteadyState(
        doseMg: dose,
        intervalH: tau,
        halfLifeH: hl,
        bioavailability: f,
        absorptionRateKa: 0.15,
      );

      // Mass conservation: steady-state mean body load is invariant to ka.
      expect(oralIr.avgBodyMg, closeTo(iv.avgBodyMg, 1e-6));
      expect(oralEr.avgBodyMg, closeTo(iv.avgBodyMg, 1e-6));

      // Slower absorption reduces peak-trough fluctuation relative to IV bolus.
      expect(oralIr.peakTroughRatio, lessThan(iv.peakTroughRatio));
      expect(oralEr.peakTroughRatio, lessThan(oralIr.peakTroughRatio));
      expect(oralIr.peakBodyMg, lessThan(iv.peakBodyMg));
      expect(oralIr.troughBodyMg, greaterThan(iv.troughBodyMg));

      // Steady-state Tmax lies strictly inside (0, tau) and increases for slower ka.
      expect(oralIr.tMaxSteadyH, isNotNull);
      expect(oralIr.tMaxSteadyH!, greaterThan(0));
      expect(oralIr.tMaxSteadyH!, lessThan(tau));
      expect(oralEr.tMaxSteadyH!, greaterThan(oralIr.tMaxSteadyH!));
    });

    test('handles confluent limit ka == ke and flip-flop dominant half-life smoothly', () {
      const hl = 10.0;
      final ke = math.ln2 / hl;

      final confluent = computeSteadyState(
        doseMg: 50,
        intervalH: 12,
        halfLifeH: hl,
        bioavailability: 1.0,
        absorptionRateKa: ke,
      );
      expect(confluent.peakBodyMg.isFinite, isTrue);
      expect(confluent.peakBodyMg, greaterThan(confluent.troughBodyMg));
      expect(confluent.tMaxSteadyH, greaterThan(0));
      expect(confluent.tMaxSteadyH, lessThan(12));
      expect(confluent.trajectory.every((p) => p.amount.isFinite && p.amount >= 0), isTrue);

      // Flip-flop: ka < ke => steady-state time governed by absorption half-life ln(2)/ka.
      const slowKa = 0.02; // absorption t1/2 ≈ 34.66h > elimination t1/2 = 10h
      final flipFlop = computeSteadyState(
        doseMg: 50,
        intervalH: 24,
        halfLifeH: hl,
        bioavailability: 1.0,
        absorptionRateKa: slowKa,
      );
      expect(flipFlop.timeTo97H, closeTo(5.0 * math.ln2 / slowKa, 1e-4));
      expect(flipFlop.timeTo97H, greaterThan(5.0 * hl));
    });
  });

  group('estimateClearanceEtaFromCurve & computeInBodySnapshot curve scan', () {
    test('accurately scans zero-order linear decay (alcohol / Widmark)', () {
      // Linearly decays from 100 mg/dL at t=0 to 0 at t=10 h.
      final times = [for (var i = 0; i <= 20; i++) i * 0.5];
      final concs = [for (final t in times) math.max(0.0, 100.0 - 10.0 * t)];

      // At nowH = 2.0 (conc = 80), threshold = 2.0 is crossed at t = 9.8 -> ETA = 7.8 h.
      final eta = estimateClearanceEtaFromCurve(
        timeH: times,
        concentrations: concs,
        nowH: 2.0,
        threshold: 2.0,
        fallbackHalfLifeH: 1.5, // intentionally wrong exponential t1/2 must NOT be used
      );
      expect(eta, isNotNull);
      expect(eta!, closeTo(7.8, 1e-6));
    });

    test('waits past future absorption peak before reporting post-peak clearance crossing', () {
      // Simulates freshly dosed depot/patch: rises from 10 at t=0 to peak 100 at t=24,
      // then decays to 0 at t=124.
      final times = <double>[0, 12, 24, 74, 124];
      final concs = <double>[10, 60, 100, 50, 0];

      // At nowH = 6 (still rising, conc = 35), threshold = 2.0 is crossed at t = 122 -> ETA = 116 h.
      final eta = estimateClearanceEtaFromCurve(
        timeH: times,
        concentrations: concs,
        nowH: 6.0,
        threshold: 2.0,
      );
      expect(eta, isNotNull);
      expect(eta!, closeTo(116.0, 1e-6));
    });

    test('extrapolates cleanly when simulated horizon ends before threshold crossing', () {
      // Pure exponential decay with t1/2 = 24h, truncated at t = 48h (conc = 25 > threshold = 2).
      const hl = 24.0;
      final ke = math.ln2 / hl;
      final times = [for (var i = 0; i <= 48; i++) i.toDouble()];
      final concs = [for (final t in times) 100.0 * math.exp(-ke * t)];

      final eta = estimateClearanceEtaFromCurve(
        timeH: times,
        concentrations: concs,
        nowH: 0.0,
        threshold: 2.0,
        fallbackHalfLifeH: hl,
      );
      // Exact analytical time from 100 to 2 with t1/2 = 24h is 24 * log2(50) ≈ 135.45 h.
      expect(eta, isNotNull);
      expect(eta!, closeTo(hl * math.log(50.0) / math.ln2, 0.05));
    });

    test('computeInBodySnapshot uses simulated depot curve for IM Estradiol Valerate', () async {
      SharedPreferences.setMockInitialValues({});
      final hrt = loadDrugDataListSync(ValenceDrugAssets.hrtDrugs);
      final ctrl = ValenceAppController();
      addTearDown(ctrl.dispose);

      await ctrl.init(presetDrugs: hrt, loadBundledAssets: false);
      final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
      // Inject 5 mg IM Estradiol Valerate 12 hours ago (still rising toward peak!)
      await ctrl.engine.addDose(
        DoseRecord(
          doseId: 'd-ev-im-eta',
          drugId: 'hrt_ev',
          doseAmount: 5.0,
          timestamp: nowH - 12.0,
          route: 'injection',
        ),
      );

      final snap = computeInBodySnapshot(
        ctrl: ctrl,
        nowH: nowH,
        loc: VlLocale.en,
      );
      expect(snap.pkItems, isNotEmpty);
      final evItem = snap.pkItems.first;
      expect(evItem.clearanceEtaH, isNotNull);
      // Depot IM EV takes multi-day release + elimination (well over 100 h).
      expect(evItem.clearanceEtaH!, greaterThan(100.0));
    });
  });

  group('SteadyStateCalculatorView widget', () {
    testWidgets('accepts optional ka input and reveals steady-state Tmax row', (t) async {
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);

      SharedPreferences.setMockInitialValues({
        'valence-app-preferences-v1': jsonEncode({
          'disclaimerAccepted': true,
          'onboardingCompletedVersion': 1,
        }),
      });
      final ctrl = ValenceAppController();
      addTearDown(ctrl.dispose);
      await t.runAsync(() => ctrl.init(loadBundledAssets: false));
      ctrl.locale.setLocale(VlLocalePreference.zhCN);

      await t.pumpWidget(ValenceRootApp(controller: ctrl));
      await t.pump(const Duration(milliseconds: 300));

      ctrl.workbench.openToolSteadyState(VlLocale.zhCN);
      await t.pump(const Duration(milliseconds: 400));

      final kaInput = find.byKey(const ValueKey('tool-ss-ka-input'));
      expect(kaInput, findsOneWidget);
      // Without ka, Tmax row is hidden
      expect(find.text('稳态达峰时间 Tmax'), findsNothing);

      await t.enterText(kaInput, '0.8');
      await t.pump(const Duration(milliseconds: 200));

      // Entering ka activates Bateman model and shows steady-state Tmax
      expect(find.text('稳态达峰时间 Tmax'), findsOneWidget);
    });
  });
}
