import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/services/drug_library_loader.dart';
import 'package:valence_app/state/app_scope.dart';
import 'package:valence_app/state/package_insert_repository.dart';
import 'package:valence_app/ui/views/drug_detail_view.dart';
import 'package:valence_app/ui/views/drug_insert_section.dart';

import '../support/drug_data_test_loader.dart';

void main() {
  testWidgets(
    'DrugDetailView renders calibrated Reference Dosage Tiers and Package Insert card from installed drug library',
    (tester) async {
      tester.view.physicalSize = const Size(430, 920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      PackageInsertRepository.instance.clearCache();

      SharedPreferences.setMockInitialValues({
        'valence-app-preferences-v1': jsonEncode({
          'disclaimerAccepted': true,
          'onboardingCompletedVersion': 1,
        }),
      });
      final ctrl = ValenceAppController();
      addTearDown(ctrl.dispose);

      await tester.runAsync(() async {
        await ctrl.init();
        // Fresh install starts empty (§10.9)
        expect(ctrl.engine.allDrugs, isEmpty);

        // Install HRT dataset + insert shard as an external drug library
        final hrtRaw = loadDrugDataListSync(ValenceDrugAssets.hrtDrugs)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final insertsRaw = Map<String, dynamic>.from(
          jsonDecode(readDrugDataTextSync(ValenceDrugAssets.insertHrt)) as Map,
        );
        final insertsTyped = <String, Map<String, dynamic>>{
          for (final entry in insertsRaw.entries)
            if (entry.value is Map)
              entry.key: Map<String, dynamic>.from(entry.value as Map),
        };
        const dsManifest = DrugLibraryDatasetManifest(
          id: 'hrt',
          name: 'HRT',
          path: 'assets/data/hrtDrugs.json',
          kind: 'hrt',
          defaultEnabled: true,
        );
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        await ctrl.engine.installLibrary(
          InstalledDrugLibrary(
            manifest: const DrugLibraryManifest(
              schemaVersion: 1,
              id: 'test-hrt-library',
              name: 'Test HRT Library',
              version: '1.0.0',
              datasets: [dsManifest],
            ),
            sourceKind: DrugLibrarySourceKind.zip,
            enabled: true,
            enabledDatasetIds: const {'hrt'},
            datasets: [
              LoadedDrugLibraryDataset(
                manifest: dsManifest,
                rawDrugs: hrtRaw,
              ),
            ],
            inserts: insertsTyped,
            installedAtMs: nowMs,
            updatedAtMs: nowMs,
          ),
        );
      });
      ctrl.locale.setLocale(VlLocalePreference.zhCN);

      await tester.pumpWidget(
        ValenceScope(
          controller: ctrl,
          child: MaterialApp(
            theme: ctrl.theme.materialTheme,
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(12),
                child: DrugDetailView(drugId: 'hrt_cpa'),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // Reference Dosage Tiers card shows calibrated CPA tiers (6.25 / 12.5 / 25 / 100 mg)
      expect(find.byType(DrugDosageTiersCard), findsOneWidget);
      expect(find.text('参考用药区间'), findsOneWidget);
      expect(find.text('12.5 mg'), findsOneWidget);

      // Package Insert card renders EMA PRAC guideline & Boxed Warning from installed library
      expect(find.byType(DrugPackageInsertCard), findsOneWidget);
      expect(find.text('药品说明书与用药参考'), findsOneWidget);
      expect(find.text('黑框警告 (Boxed Warning)'), findsOneWidget);
      expect(find.text('查看官方原文'), findsOneWidget);
      expect(find.textContaining('meningioma'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
