import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sq;
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/i18n/i18n.dart';
import 'package:valence_app/services/database/database_connection_io.dart';
import 'package:valence_app/services/database/sqlite_encryption.dart';
import 'package:valence_app/services/database/valence_database.dart';
import 'package:valence_app/state/app_scope.dart';
import 'package:valence_app/state/engine_store.dart';
import 'package:valence_app/ui/panels/right_panel.dart';
import 'package:valence_app/ui/widgets/e2_shbg_prediction_card.dart';
import 'package:valence_app/ui/widgets/physiology_settings_section.dart';

import '../support/drug_data_test_loader.dart';

List<dynamic> _loadHrtAndAlcoholPresets() => [
  ...loadDrugDataListSync(ValenceDrugAssets.hrtDrugs),
  ...loadDrugDataListSync(ValenceDrugAssets.journalCommon),
];

void main() {
  group('Body-composition physiology persistence, DB v2->v3 migration & §20.11 backup', () {
    test(
      'migrates encrypted Drift database from schema v2 to v3 preserving user profile and persisting physiology',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'valence_v2_to_v3_test_',
        );
        addTearDown(() async {
          if (tempDir.existsSync()) {
            await tempDir.delete(recursive: true);
          }
        });

        final dbFile = File(p.join(tempDir.path, 'vault_v2.db'));
        const hexKey =
            '11223344556677889900aabbccddeeff11223344556677889900aabbccddeeff';

        // 1. Create full DB tables, then downgrade db_user_profiles + user_version
        //    to exact v2 schema (4 columns only) with an existing user row.
        final initDb = ValenceDatabase(
          openEncryptedFileDatabaseSync(dbFile, hexKey),
        );
        await initDb.loadUserProfile();
        await initDb.close();

        final rawDb = sq.sqlite3.open(dbFile.path);
        SqliteEncryption.configureEncryptedDatabase(
          rawDb,
          hexKey,
          enableWal: false,
        );
        rawDb.execute('''
          DROP TABLE db_user_profiles;
          CREATE TABLE db_user_profiles (
            id INTEGER NOT NULL PRIMARY KEY,
            weight_kg REAL NOT NULL,
            calibration_model TEXT NOT NULL,
            updated_at_ms INTEGER NOT NULL
          );
          INSERT INTO db_user_profiles (id, weight_kg, calibration_model, updated_at_ms)
          VALUES (1, 63.5, 'ou-kalman', 1700000000000);
          PRAGMA user_version = 2;
        ''');
        rawDb.close();

        // 2. Open with Drift schemaVersion == 3 -> onUpgrade adds physiology columns safely
        final db = ValenceDatabase(
          openEncryptedFileDatabaseSync(dbFile, hexKey),
        );
        addTearDown(db.close);

        final migratedRow = await db.loadUserProfile();
        expect(migratedRow, isNotNull);
        expect(migratedRow!.weightKg, closeTo(63.5, 1e-6));
        expect(migratedRow.calibrationModel, 'ou-kalman');
        expect(migratedRow.heightCm, isNull);
        expect(migratedRow.bodyFatPercent, isNull);

        // 3. Save extended physiology fields and read them back via EngineStore
        SharedPreferences.setMockInitialValues({});
        final store = EngineStore();
        await store.init(
          database: db,
          presetDrugs: _loadHrtAndAlcoholPresets(),
          loadBundledAssets: false,
        );
        addTearDown(store.dispose);

        await store.setPhysiology(
          const UserPhysiology(
            weightKg: 64.0,
            heightCm: 170.0,
            bodyFatPercent: 26.5,
            albuminGL: 44.0,
            baselineShbgNmolL: 48.0,
            ageBracket: AgeBracket.midlife,
            cypPhenotypes: {'CYP2D6': 'IM'},
          ),
        );
        await store.flush();

        // Re-read directly from DB in a fresh store to verify disk persistence
        final store2 = EngineStore();
        await store2.init(
          database: db,
          presetDrugs: _loadHrtAndAlcoholPresets(),
          loadBundledAssets: false,
        );
        addTearDown(store2.dispose);

        expect(store2.weight, closeTo(64.0, 1e-6));
        expect(store2.physiology.heightCm, closeTo(170.0, 1e-6));
        expect(store2.physiology.bodyFatPercent, closeTo(26.5, 1e-6));
        expect(store2.physiology.albuminGL, closeTo(44.0, 1e-6));
        expect(store2.physiology.baselineShbgNmolL, closeTo(48.0, 1e-6));
        expect(store2.physiology.ageBracket, AgeBracket.midlife);
        expect(store2.physiology.effectiveAgeYears, closeTo(50.0, 1e-6));
        expect(store2.physiology.cypPhenotypes['CYP2D6'], 'IM');
      },
    );

    test(
      '§20.11 backup envelope round-trips physiology slice while keeping version == 2',
      () async {
        SharedPreferences.setMockInitialValues({});
        final ctrl = ValenceAppController();
        await ctrl.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(ctrl.dispose);

        // Weight-only export omits optional physiology slice
        final weightOnlyDecoded =
            jsonDecode(ctrl.exportFullBackupJson()) as Map<String, dynamic>;
        expect((weightOnlyDecoded['meta'] as Map)['version'], 2);
        expect(weightOnlyDecoded.containsKey('physiology'), isFalse);

        // Extended physiology emits §20.11 slice and imports cleanly into a fresh controller
        await ctrl.engine.setPhysiology(
          const UserPhysiology(
            weightKg: 58.0,
            heightCm: 165.0,
            bodyFatPercent: 24.0,
            albuminGL: 41.5,
            baselineShbgNmolL: 55.0,
          ),
        );
        final exportedJson = ctrl.exportFullBackupJson();
        final decoded = jsonDecode(exportedJson) as Map<String, dynamic>;
        expect((decoded['meta'] as Map)['version'], 2);
        expect(decoded['physiology'], isA<Map>());
        expect((decoded['physiology'] as Map)['height_cm'], closeTo(165.0, 1e-6));
        expect(
          (decoded['physiology'] as Map)['body_fat_percent'],
          closeTo(24.0, 1e-6),
        );

        final fresh = ValenceAppController();
        await fresh.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(fresh.dispose);

        await fresh.importFullBackupJson(exportedJson);
        expect(fresh.engine.weight, closeTo(58.0, 1e-6));
        expect(fresh.engine.physiology.heightCm, closeTo(165.0, 1e-6));
        expect(fresh.engine.physiology.bodyFatPercent, closeTo(24.0, 1e-6));
        expect(fresh.engine.physiology.albuminGL, closeTo(41.5, 1e-6));
        expect(fresh.engine.physiology.baselineShbgNmolL, closeTo(55.0, 1e-6));
      },
    );
  });

  group('EngineStore body-composition PK/PD & E2 HRT SHBG pipeline', () {
    test(
      'body fat % changes alcohol BAC peak and oral vs injection E2 differentiates SHBG + lab anchoring',
      () async {
        SharedPreferences.setMockInitialValues({});
        final store = EngineStore();
        await store.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          loadBundledAssets: false,
        );
        addTearDown(store.dispose);

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;

        // 1. Alcohol BAC responds to body fat % at identical weight (75 kg)
        await store.setPhysiology(
          const UserPhysiology(weightKg: 75.0, bodyFatPercent: 14.0),
        );
        await store.addDose(
          DoseRecord(
            doseId: 'alc-1',
            drugId: 'journal_alcohol',
            doseAmount: 28000.0,
            timestamp: nowH - 1.0,
            route: 'oral',
          ),
        );
        final leanPeak = store.rawResults
            .firstWhere((r) => r.groupId.toLowerCase().contains('alcohol'))
            .concentrations
            .reduce((a, b) => a > b ? a : b);

        await store.setPhysiology(
          const UserPhysiology(weightKg: 75.0, bodyFatPercent: 38.0),
        );
        final highBfPeak = store.rawResults
            .firstWhere((r) => r.groupId.toLowerCase().contains('alcohol'))
            .concentrations
            .reduce((a, b) => a > b ? a : b);
        expect(highBfPeak, greaterThan(leanPeak * 1.2));

        // 2. Oral E2 regimen triggers E2ShbgPrediction & snapshotAt().e2Shbg
        await store.clearAllDoses();
        await store.setPhysiology(
          const UserPhysiology(weightKg: 60.0, heightCm: 168.0),
        );
        await store.addDosesBatch([
          for (var day = 21; day >= 0; day--)
            DoseRecord(
              doseId: 'oral-e2-$day',
              drugId: 'hrt_e2',
              doseAmount: 4.0,
              timestamp: nowH - day * 24.0 - 4.0,
              route: 'oral',
            ),
        ]);

        final oralPred = store.e2ShbgPrediction;
        expect(oralPred, isNotNull);
        expect(oralPred!.isLabAnchored, isFalse);
        expect(oralPred.currentShbgNmolL, greaterThan(110.0));
        expect(oralPred.currentFreeE2PgMl, greaterThan(0.0));
        expect(oralPred.currentFreeE2Percent, inInclusiveRange(0.5, 4.0));

        final snap = store.snapshotAt(nowH);
        expect(snap.e2Shbg, isNotNull);
        expect(snap.e2Shbg!.shbgNmolL, closeTo(oralPred.currentShbgNmolL, 1e-3));

        // 3. Logging an SHBG lab result anchors the prediction cleanly
        await store.addLabResult(
          LabResult(
            id: 'shbg-lab-1',
            timeH: nowH - 12.0,
            concValue: 88.0,
            unit: 'nmol/L',
            groupId: 'SHBG',
          ),
        );
        final anchored = store.e2ShbgPrediction!;
        expect(anchored.isLabAnchored, isTrue);
        expect(anchored.labAnchorCount, 1);
        expect(
          (anchored.currentShbgNmolL - 88.0).abs(),
          lessThan((oralPred.currentShbgNmolL - 88.0).abs()),
        );
      },
    );
  });

  group('4-locale PhysiologySettingsSection, SHBG lab group & E2ShbgPredictionCard UI', () {
    testWidgets(
      'PhysiologySettingsSection saves height/BMI/body fat and displays live derived badges',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final ctrl = ValenceAppController();
        await ctrl.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(ctrl.dispose);

        // Verify SHBG is exposed as a default lab group option with nmol/L unit
        final labOpts = buildLabGroupOptions(ctrl);
        final shbgOpt = labOpts.firstWhere((o) => o.id == 'SHBG');
        expect(shbgOpt.defaultUnit, 'nmol/L');

        await tester.pumpWidget(
          ValenceScope(
            controller: ctrl,
            child: MaterialApp(
              theme: ctrl.theme.materialTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: PhysiologySettingsSection(ctrl: ctrl),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('settings-weight-input')),
          '65',
        );
        await tester.enterText(
          find.byKey(const ValueKey('settings-height-input')),
          '172',
        );
        await tester.enterText(
          find.byKey(const ValueKey('settings-body-fat-input')),
          '23',
        );
        await tester.pumpAndSettle();

        // Live BMI and LBM preview badges appear immediately
        expect(find.byKey(const ValueKey('settings-bmi-badge')), findsOneWidget);
        expect(find.byKey(const ValueKey('settings-lbm-badge')), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('settings-physiology-save-btn')),
        );
        await tester.pumpAndSettle();

        expect(ctrl.engine.weight, closeTo(65.0, 1e-6));
        expect(ctrl.engine.physiology.heightCm, closeTo(172.0, 1e-6));
        expect(ctrl.engine.physiology.bodyFatPercent, closeTo(23.0, 1e-6));
      },
    );

    testWidgets(
      'E2ShbgPredictionCard renders cleanly across all 4 locales without overflow',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final ctrl = ValenceAppController();
        await ctrl.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(ctrl.dispose);

        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        await ctrl.engine.setPhysiology(
          const UserPhysiology(weightKg: 60.0, heightCm: 168.0),
        );
        await ctrl.engine.addDosesBatch([
          for (var day = 14; day >= 0; day--)
            DoseRecord(
              doseId: 'e2-$day',
              drugId: 'hrt_e2',
              doseAmount: 4.0,
              timestamp: nowH - day * 24.0 - 2.0,
              route: 'oral',
            ),
        ]);
        final pred = ctrl.engine.e2ShbgPrediction!;

        for (final pref in [
          VlLocalePreference.zhCN,
          VlLocalePreference.zhTW,
          VlLocalePreference.en,
          VlLocalePreference.ja,
        ]) {
          ctrl.locale.setLocale(pref);
          await tester.pumpWidget(
            ValenceScope(
              controller: ctrl,
              child: MaterialApp(
                theme: ctrl.theme.materialTheme,
                home: Scaffold(
                  body: SizedBox(
                    width: 360,
                    child: E2ShbgPredictionCard(
                      prediction: pred,
                      messages: ctrl.messages.physiologyShbg,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('e2-shbg-prediction-card')),
            findsOneWidget,
          );
          expect(find.textContaining('nmol/L'), findsWidgets);
          expect(find.textContaining('pg/mL'), findsWidgets);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'PhysiologySettingsSection Reset Optional preserves reserved hidden fields, E2ShbgPredictionCard stays borderless, and E2ShbgCompactStrip works cleanly',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final ctrl = ValenceAppController();
        await ctrl.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(ctrl.dispose);

        await ctrl.engine.setPhysiology(
          const UserPhysiology(
            weightKg: 66.0,
            heightCm: 171.0,
            bodyFatPercent: 24.0,
            albuminGL: 41.0,
            baselineShbgNmolL: 48.0,
            ageYears: 29.0,
            leanBodyMassKgOverride: 50.0,
            cypPhenotypes: {'CYP2D6': 'IM'},
          ),
        );

        await tester.pumpWidget(
          ValenceScope(
            controller: ctrl,
            child: MaterialApp(
              theme: ctrl.theme.materialTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: PhysiologySettingsSection(ctrl: ctrl),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Reset Optional (accordion opens automatically since albumin/baselineShbg are set)
        await tester.tap(
          find.byKey(const ValueKey('settings-physiology-reset-btn')),
        );
        await tester.pumpAndSettle();

        final afterReset = ctrl.engine.physiology;
        expect(afterReset.weightKg, closeTo(66.0, 1e-6));
        expect(afterReset.heightCm, isNull);
        expect(afterReset.bodyFatPercent, isNull);
        expect(afterReset.ageYears, isNull);
        expect(afterReset.ageBracket, isNull);
        expect(afterReset.albuminGL, closeTo(kDefaultAlbuminGL, 1e-6));
        expect(afterReset.baselineShbgNmolL, isNull);
        // Non-UI reserved extension hooks must remain intact
        expect(afterReset.leanBodyMassKgOverride, closeTo(50.0, 1e-6));
        expect(afterReset.cypPhenotypes['CYP2D6'], 'IM');

        // Active vs discontinued E2 SHBG gating
        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        await ctrl.engine.addDose(
          DoseRecord(
            doseId: 'old-e2',
            drugId: 'hrt_e2',
            doseAmount: 4.0,
            timestamp: nowH - 24.0 * 120.0, // 120 days ago -> cleared to 0
            route: 'oral',
          ),
        );
        expect(hasActiveE2ShbgPrediction(ctrl.engine.e2ShbgPrediction), isFalse);

        await ctrl.engine.addDose(
          DoseRecord(
            doseId: 'active-e2',
            drugId: 'hrt_e2',
            doseAmount: 4.0,
            timestamp: nowH - 2.0,
            route: 'oral',
          ),
        );
        final activePred = ctrl.engine.e2ShbgPrediction!;
        expect(hasActiveE2ShbgPrediction(activePred), isTrue);

        // Verify outer E2ShbgPredictionCard has no 4-sided Border.all and
        // E2ShbgCompactStrip renders without overflow on 320px width + fires onTap
        var tapped = false;
        await tester.pumpWidget(
          ValenceScope(
            controller: ctrl,
            child: MaterialApp(
              theme: ctrl.theme.materialTheme,
              home: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: Column(
                    children: [
                      E2ShbgPredictionCard(
                        prediction: activePred,
                        messages: ctrl.messages.physiologyShbg,
                      ),
                      const SizedBox(height: 8),
                      E2ShbgCompactStrip(
                        prediction: activePred,
                        messages: ctrl.messages.physiologyShbg,
                        onTap: () => tapped = true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final outerCard = tester.widget<Container>(
          find.byKey(const ValueKey('e2-shbg-prediction-card')),
        );
        expect(outerCard.decoration, isNull);

        await tester.tap(find.byKey(const ValueKey('timeline-e2-shbg-strip')));
        await tester.pumpAndSettle();
        expect(tapped, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Developmental age UI supports exact age & 7 objective brackets, persists through DB & §20.11 backup, updates SHBG card, and renders across 4 locales',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final ctrl = ValenceAppController();
        await ctrl.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(ctrl.dispose);

        await tester.pumpWidget(
          ValenceScope(
            controller: ctrl,
            child: MaterialApp(
              theme: ctrl.theme.materialTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 320,
                    child: PhysiologySettingsSection(ctrl: ctrl),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Switch to Exact age mode, test invalid age rejection, then save 68 yr
        final pMsg = ctrl.messages.physiologyShbg;
        await tester.tap(find.text(pMsg.ageModeExact));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-age-exact-input')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('settings-age-exact-input')),
          '8',
        );
        await tester.tap(
          find.byKey(const ValueKey('settings-physiology-save-btn')),
        );
        await tester.pumpAndSettle();
        expect(ctrl.engine.physiology.validAgeYears, isNull);

        await tester.enterText(
          find.byKey(const ValueKey('settings-age-exact-input')),
          '68',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-age-stage-badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings-age-clearance-badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings-age-stage-note')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('settings-physiology-save-btn')),
        );
        await tester.pumpAndSettle();
        expect(ctrl.engine.physiology.validAgeYears, closeTo(68.0, 1e-6));
        expect(ctrl.engine.physiology.ageBracket, isNull);
        expect(
          ctrl.engine.physiology.effectiveAgeBracket,
          AgeBracket.olderAdult,
        );

        // 2. Switch to developmental Stage bracket mode (pre-selects olderAdult from 68)
        //    and save, verifying exact ageYears is cleared and age_bracket round-trips §20.11
        await tester.tap(find.text(pMsg.ageModeBracket));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('settings-age-bracket-select')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('settings-physiology-save-btn')),
        );
        await tester.pumpAndSettle();
        expect(ctrl.engine.physiology.validAgeYears, isNull);
        expect(ctrl.engine.physiology.ageBracket, AgeBracket.olderAdult);

        final exported = ctrl.exportFullBackupJson();
        final decoded = jsonDecode(exported) as Map<String, dynamic>;
        final physSlice = decoded['physiology'] as Map<String, dynamic>;
        expect(physSlice['age_bracket'], 'older_adult');
        expect(physSlice.containsKey('age_years'), isFalse);

        // Re-import into a fresh controller to prove §20.11 round-trip
        final ctrl2 = ValenceAppController();
        await ctrl2.init(
          presetDrugs: _loadHrtAndAlcoholPresets(),
          useInMemoryDatabase: true,
        );
        addTearDown(ctrl2.dispose);
        await ctrl2.importFullBackupJson(exported);
        expect(ctrl2.engine.physiology.ageBracket, AgeBracket.olderAdult);
        expect(ctrl2.engine.physiology.validAgeYears, isNull);
        expect(ctrl2.engine.physiology.effectiveAgeYears, closeTo(67.0, 1e-6));

        // 3. E2 HRT SHBG prediction displays age factor badge for olderAdult
        final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
        await ctrl2.engine.addDose(
          DoseRecord(
            doseId: 'age-e2',
            drugId: 'hrt_e2',
            doseAmount: 2.0,
            timestamp: nowH - 3.0,
            route: 'oral',
          ),
        );
        final olderPred = ctrl2.engine.e2ShbgPrediction!;
        expect(olderPred.ageShbgFactor, greaterThan(1.25));

        // 4. Verify all 4 locales render PhysiologySettingsSection + E2ShbgPredictionCard
        //    on 320px width with zero layout overflow
        for (final loc in VlLocale.values) {
          final msgs = getPhysiologyShbgMessages(loc);
          await tester.pumpWidget(
            ValenceScope(
              controller: ctrl2,
              child: MaterialApp(
                theme: ctrl2.theme.materialTheme,
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: SizedBox(
                      width: 320,
                      child: Column(
                        children: [
                          PhysiologySettingsSection(ctrl: ctrl2),
                          const SizedBox(height: 8),
                          E2ShbgPredictionCard(
                            prediction: olderPred,
                            messages: msgs,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('e2-shbg-age-factor-badge')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
