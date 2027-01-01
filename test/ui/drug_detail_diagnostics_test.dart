import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/i18n/i18n.dart';
import 'package:valence_app/state/app_scope.dart';
import 'package:valence_app/state/date_time_utils.dart';
import 'package:valence_app/state/estimated_pk_detail.dart';
import 'package:valence_app/ui/views/drug_detail_view.dart';
import 'package:valence_app/ui/views/tools/tools_math.dart';

Map<String, dynamic> _twoCompDrug(
  String id, {
  required double halfLife,
  required double k21,
  Object? estimatedPk,
}) => {
  'drug_id': id,
  'name': id,
  'group_id': id,
  'model_type': 'two_compartment',
  'dose_unit': 'mg',
  'display_unit': 'ng/mL',
  'molecular_weight': 300.0,
  'routes': [
    {'route': 'oral', 'unit': 'mg'},
  ],
  'parameters': {
    'half_life': halfLife,
    'ka': 1.0,
    'k12': 0.1,
    'k21': k21,
    'volume_of_distribution': 1.0,
    'bioavailability': 0.9,
  },
  'estimated_pk': ?estimatedPk,
};

void main() {
  group('EstimatedPkDetail parsing (spec §30.13)', () {
    test('legacy bool form', () {
      final all = EstimatedPkDetail.fromRawValue(true);
      expect(all.all, isTrue);
      expect(all.anyEstimated, isTrue);
      expect(all.isEstimated('half_life'), isTrue);
      expect(EstimatedPkDetail.fromRawValue(false).anyEstimated, isFalse);
      expect(EstimatedPkDetail.fromRawValue(null).anyEstimated, isFalse);
    });

    test('per-parameter map form', () {
      final detail = EstimatedPkDetail.fromRawValue({
        'half_life': true,
        'ka': 'estimated',
        'volume_of_distribution': 'measured',
        'bioavailability': false,
      });
      expect(detail.all, isFalse);
      expect(detail.parameters, {'half_life', 'ka'});
      expect(detail.isEstimated('ka'), isTrue);
      expect(detail.isEstimated('volume_of_distribution'), isFalse);
    });

    test('list form and unknown shapes degrade safely', () {
      expect(
        EstimatedPkDetail.fromRawValue(['half_life']).parameters,
        {'half_life'},
      );
      expect(EstimatedPkDetail.fromRawValue('yes').anyEstimated, isFalse);
      expect(EstimatedPkDetail.fromRawValue(const {}).anyEstimated, isFalse);
    });

    test('fromRawDrug prefers granular estimated_params over legacy bool', () {
      final detail = EstimatedPkDetail.fromRawDrug({
        'drug_id': 'journal_test',
        'estimated_pk': true,
        'estimated_params': {
          'ka': true,
          'bioavailability': false,
          'volume_of_distribution': false,
          'half_life': false,
        },
      });
      expect(detail.all, isFalse);
      expect(detail.parameters, {'ka'});
      expect(detail.isEstimated('ka'), isTrue);
      expect(detail.isEstimated('half_life'), isFalse);

      final clean = EstimatedPkDetail.fromRawDrug({
        'drug_id': 'journal_measured',
        'estimated_params': {
          'ka': false,
          'bioavailability': false,
        },
      });
      expect(clean.anyEstimated, isFalse);
    });

    test('NET-primary TCAs report SERT as secondary target instead of duplicate NET', () {
      const nortriptyline = DrugRecord(
        drugId: 'journal_nortriptyline',
        name: 'Nortriptyline',
        groupId: 'journal_nortriptyline',
        modelType: ModelType.oneCompartment,
        doseUnit: 'mg',
        displayUnit: 'ng/mL',
        molecularWeight: 263.38,
        depotModel: false,
        source: DrugSource.journal,
        routes: [RouteInfo(route: 'oral', unit: 'mg')],
        parameters: {
          'half_life': 31.0,
          'volume_of_distribution': 18.0,
          'ka': 1.2,
          'bioavailability': 0.51,
        },
      );
      final nortProfile = classifyDrugReceptorProfile(nortriptyline);
      expect(nortProfile.systemIds, equals(['net', 'sert']));
      expect(nortProfile.secondaryTargetLabel, equals('SERT'));

      const venlafaxine = DrugRecord(
        drugId: 'journal_venlafaxine',
        name: 'Venlafaxine',
        groupId: 'journal_venlafaxine',
        modelType: ModelType.oneCompartment,
        doseUnit: 'mg',
        displayUnit: 'ng/mL',
        molecularWeight: 277.40,
        depotModel: false,
        source: DrugSource.journal,
        routes: [RouteInfo(route: 'oral', unit: 'mg')],
        parameters: {
          'half_life': 5.0,
          'volume_of_distribution': 7.5,
          'ka': 1.1,
          'bioavailability': 0.45,
        },
      );
      final venProfile = classifyDrugReceptorProfile(venlafaxine);
      expect(venProfile.systemIds, equals(['sert', 'net']));
      expect(venProfile.secondaryTargetLabel, equals('NET'));
    });

    test('estimated copy exists in all four locales', () {
      for (final locale in VlLocale.values) {
        final dd = getTvpMessages(locale).drugDetail;
        expect(dd.estimatedBadge, isNotEmpty, reason: '$locale');
        expect(dd.estimatedParamSuffix, isNotEmpty, reason: '$locale');
        expect(dd.estimatedParamsNotice('ka'), contains('ka'), reason: '$locale');
        expect(dd.estimatedAllNotice, isNotEmpty, reason: '$locale');
        expect(dd.betaTargetUnreachableBadge, isNotEmpty, reason: '$locale');
        expect(dd.betaTargetUnreachableNotice, isNotEmpty, reason: '$locale');
      }
    });
  });

  testWidgets(
    'DrugDetailView shows betaTargetUnreachable badge/notice and '
    'per-parameter estimated PK, and hides both when clean',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({
        'valence-app-preferences-v1': jsonEncode({
          'disclaimerAccepted': true,
          'onboardingCompletedVersion': 1,
        }),
      });
      final ctrl = ValenceAppController();
      addTearDown(ctrl.dispose);

      await tester.runAsync(() async {
        await ctrl.init(
          loadBundledAssets: false,
          presetDrugs: [
            // betaTarget = ln2/13.86 = 0.05 > k21 = 0.04: unreachable.
            _twoCompDrug(
              'tc_degraded',
              halfLife: 13.86,
              k21: 0.04,
              estimatedPk: {'half_life': true, 'ka': 'estimated'},
            ),
            // Reachable two-compartment parameters, no estimated flag.
            _twoCompDrug('tc_ok', halfLife: 43.89, k21: 0.04),
          ],
        );
        final nowH = dateTimeToEpochHours(DateTime.now());
        for (final id in ['tc_degraded', 'tc_ok']) {
          await ctrl.engine.addDose(
            DoseRecord(
              doseId: 'dose-$id',
              drugId: id,
              doseAmount: 10.0,
              timestamp: nowH - 2,
              route: 'oral',
              inputUnit: 'mg',
            ),
          );
        }
      });
      ctrl.locale.setLocale(VlLocalePreference.zhCN);
      final dd = getTvpMessages(VlLocale.zhCN).drugDetail;

      Future<void> pump(String drugId) async {
        await tester.pumpWidget(
          ValenceScope(
            controller: ctrl,
            child: MaterialApp(
              theme: ctrl.theme.materialTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: DrugDetailView(drugId: drugId),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pump('tc_degraded');
      expect(find.text(dd.betaTargetUnreachableBadge), findsOneWidget);
      expect(find.text(dd.betaTargetUnreachableNotice), findsOneWidget);
      expect(find.text(dd.estimatedBadge), findsOneWidget);
      expect(
        find.textContaining(dd.estimatedParamsNotice('').split('：').first),
        findsOneWidget,
      );
      // Estimated parameters carry the suffix in the PK table.
      expect(
        find.textContaining(dd.estimatedParamSuffix.trim()),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);

      await pump('tc_ok');
      expect(find.text(dd.betaTargetUnreachableBadge), findsNothing);
      expect(find.text(dd.betaTargetUnreachableNotice), findsNothing);
      expect(find.text(dd.estimatedBadge), findsNothing);
      expect(find.text(dd.estimatedAllNotice), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
