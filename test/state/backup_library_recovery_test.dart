import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/services/database/valence_database.dart';
import 'package:valence_app/services/drug_library_loader.dart';
import 'package:valence_app/state/app_scope.dart';
import 'package:valence_app/state/engine_persistence.dart';
import 'package:valence_app/state/engine_store.dart';
import 'package:valence_app/state/legacy_prefs_migration.dart';
import 'package:valence_app/state/package_insert_repository.dart';
import 'package:valence_app/ui/widgets/custom_drug_sets_panel.dart';

Map<String, dynamic> _drug(
  String id,
  String name, {
  List<String> aliases = const [],
}) => <String, dynamic>{
  'drug_id': id,
  'name': name,
  'zh_name': name,
  if (aliases.isNotEmpty) 'aliases': aliases,
  'routes': [
    {'route': 'oral', 'unit': 'mg'},
    {'route': 'injection', 'unit': 'mg'},
  ],
  'model_type': 'one_compartment',
  'tracked_only': false,
  'parameters': {
    'half_life': 12.0,
    'ka': 1.0,
    'bioavailability': 0.85,
    'volume_of_distribution': 60.0,
  },
};

MockClient _makeLibraryClient() => MockClient((req) async {
  final url = req.url.toString();
  if (url.endsWith('/valence_library.json')) {
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'schema_version': 1,
          'id': 'official-recovery-lib',
          'name': 'Official Recovery Library',
          'version': '2.1.0',
          'datasets': [
            {
              'id': 'hrt',
              'name': 'HRT',
              'path': 'data/hrt.json',
              'kind': 'hrt',
              'default_enabled': true,
            },
            {
              'id': 'extra',
              'name': 'Extra',
              'path': 'data/extra.json',
              'kind': 'custom',
              'default_enabled': false,
            },
          ],
        }),
      ),
      200,
    );
  }
  if (url.endsWith('/data/hrt.json')) {
    return http.Response.bytes(
      utf8.encode(
        jsonEncode([
          _drug('hrt_ev', 'Estradiol Valerate', aliases: ['EV']),
        ]),
      ),
      200,
    );
  }
  if (url.endsWith('/data/extra.json')) {
    return http.Response.bytes(
      utf8.encode(
        jsonEncode([
          _drug('extra_cpa', 'Cyproterone', aliases: ['CPA']),
        ]),
      ),
      200,
    );
  }
  return http.Response('Not found', 404);
});

void main() {
  group('Backup drugLibraries slice & empty-catalog legacy recovery (§20.10)', () {
    test(
      'exports drugLibraries slice, queues pending restore on empty install, persists across reopen, and restores with dataset toggles',
      () async {
        SharedPreferences.setMockInitialValues({});
        PackageInsertRepository.instance.clearCache();

        // Device A: install library, toggle on optional dataset `extra`, export backup
        final ctrlA = ValenceAppController();
        addTearDown(ctrlA.dispose);
        await ctrlA.init();

        await ctrlA.engine.installLibraryFromUrl(
          'https://github.com/Mizauka/ValenceDrugDataList',
          client: _makeLibraryClient(),
        );
        await ctrlA.engine.setLibraryDatasetEnabled(
          'official-recovery-lib',
          'extra',
          true,
        );
        expect(ctrlA.engine.getDrug('extra_cpa'), isNotNull);

        final backupJson = ctrlA.exportFullBackupJson();
        final decoded = jsonDecode(backupJson) as Map<String, dynamic>;
        expect(decoded['drugLibraries'], isA<List>());
        final refs = decoded['drugLibraries'] as List;
        expect(refs.length, 1);
        expect((refs.first as Map)['id'], 'official-recovery-lib');
        expect(
          (refs.first as Map)['enabledDatasetIds'],
          containsAll(['hrt', 'extra']),
        );

        // Device B: fresh empty catalog backed by persistent DB
        final dbB = ValenceDatabase.inMemory();
        addTearDown(dbB.close);
        final ctrlB = ValenceAppController();
        addTearDown(ctrlB.dispose);
        await ctrlB.init(database: dbB);

        expect(ctrlB.engine.installedLibraries, isEmpty);
        await ctrlB.importFullBackupJson(backupJson);
        expect(ctrlB.engine.pendingLibraryRestores.length, 1);
        expect(
          ctrlB.engine.pendingLibraryRestores.first.id,
          'official-recovery-lib',
        );
        expect(
          ctrlB.engine.pendingLibraryRestores.first.canRestoreFromUrl,
          isTrue,
        );

        // Reopen on same DB before restoring -> pending restore survives restart
        final reopened = EngineStore();
        addTearDown(reopened.dispose);
        await reopened.init(database: dbB);
        expect(reopened.pendingLibraryRestores.length, 1);
        expect(
          reopened.pendingLibraryRestores.first.enabledDatasetIds,
          containsAll(['hrt', 'extra']),
        );

        // One-click restore via URL brings back library + saved dataset toggle
        final restored = await reopened.restorePendingLibrary(
          'official-recovery-lib',
          client: _makeLibraryClient(),
        );
        expect(restored.id, 'official-recovery-lib');
        expect(restored.isDatasetEnabled('extra'), isTrue);
        expect(reopened.getDrug('hrt_ev'), isNotNull);
        expect(reopened.getDrug('extra_cpa'), isNotNull);
        expect(reopened.pendingLibraryRestores, isEmpty);
        expect(
          await dbB.getKv(ValenceDatabase.kvPendingLibraryRestores),
          isNull,
        );
      },
    );

    test(
      'defers ester-only legacy backup doses on empty catalog, survives reopen, and auto-resolves on library install',
      () async {
        SharedPreferences.setMockInitialValues({});
        PackageInsertRepository.instance.clearCache();
        final db = ValenceDatabase.inMemory();
        addTearDown(db.close);

        final store = EngineStore();
        addTearDown(store.dispose);
        await store.init(database: db);

        final legacyBackup = jsonEncode({
          'weight_kg': 60.0,
          'events': [
            {
              'id': 'legacy-ev-1',
              'route': 'injection',
              'ester': 'EV',
              'timeH': 500000.0,
              'doseMG': 5.0,
            },
            {
              'id': 'corrupt-no-ester',
              'route': 'oral',
              'timeH': 500001.0,
              'doseMG': 2.0,
            },
          ],
        });

        final report = await store.importAllDataJson(legacyBackup);
        expect(report.doses, 0);
        expect(report.deferredDoses, 1);
        expect(report.skippedDoses, 1);
        expect(report.hasDiagnostics, isTrue);
        expect(store.pendingLegacyDoseCount, 1);

        // Restarting app while catalog is STILL empty must NOT wipe pending doses
        final reopened = EngineStore();
        addTearDown(reopened.dispose);
        await reopened.init(database: db);
        expect(reopened.doses, isEmpty);
        expect(reopened.pendingLegacyDoseCount, 1);
        expect(
          await db.getKv(LegacyPrefsMigration.kvPendingLegacyDosesJson),
          isNotNull,
        );

        // Installing the library resolves the deferred ester-only dose and computes PK curve
        await reopened.installLibraryFromUrl(
          'https://github.com/Mizauka/ValenceDrugDataList',
          client: _makeLibraryClient(),
        );
        expect(reopened.pendingLegacyDoseCount, 0);
        expect(reopened.doses.length, 1);
        expect(reopened.doses.first.doseId, 'legacy-ev-1');
        expect(reopened.doses.first.drugId, 'hrt_ev');
        expect(reopened.rawResults, isNotEmpty);
        expect(
          await db.getKv(LegacyPrefsMigration.kvPendingLegacyDosesJson),
          isNull,
        );
      },
    );

    test(
      'LegacyPrefsMigration ester-only dose survives empty-catalog EngineStore.init and resolves when custom drug is added',
      () async {
        SharedPreferences.setMockInitialValues({
          EnginePersistence.dosesStorageKey: jsonEncode({
            'weight': 55.0,
            'events': [
              {
                'id': 'prefs-legacy-ev',
                'route': 'oral',
                'ester': 'MyLegacyAlias',
                'timeH': 500100.0,
                'doseMG': 4.0,
              },
            ],
          }),
        });

        final db = ValenceDatabase.inMemory();
        addTearDown(db.close);
        final sp = await SharedPreferences.getInstance();

        final store = EngineStore();
        addTearDown(store.dispose);
        await store.init(database: db, prefs: sp);

        // Still unresolved on empty catalog — must remain queued, not dropped
        expect(store.doses, isEmpty);
        expect(store.pendingLegacyDoseCount, 1);
        expect(
          await db.getKv(LegacyPrefsMigration.kvPendingLegacyDosesJson),
          isNotNull,
        );

        // Adding a custom drug with matching alias resolves the deferred dose
        await store.addDrug(
          _drug('custom_legacy_match', 'Matched Med', aliases: ['MyLegacyAlias']),
        );
        expect(store.pendingLegacyDoseCount, 0);
        expect(store.doses.length, 1);
        expect(store.doses.first.doseId, 'prefs-legacy-ev');
        expect(store.doses.first.drugId, 'custom_legacy_match');
      },
    );

    testWidgets(
      'CustomDrugSetsPanel renders pending backup restores and deferred legacy dose notice',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(900, 900);
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues({});
        final ctrl = ValenceAppController();
        addTearDown(ctrl.dispose);

        await tester.runAsync(() async {
          await ctrl.init();
          ctrl.locale.setLocale(VlLocalePreference.zhCN);
          await ctrl.importFullBackupJson(
            jsonEncode({
              'meta': {'version': 2},
              'weight': 60.0,
              'events': [
                {
                  'id': 'ui-legacy-1',
                  'route': 'injection',
                  'ester': 'EV',
                  'timeH': 500000.0,
                  'doseMG': 5.0,
                },
              ],
              'drugLibraries': [
                const BackupDrugLibraryRef(
                  id: 'official-url-lib',
                  name: 'Valence Standard Library',
                  version: '1.0.0',
                  sourceKind: DrugLibrarySourceKind.repoUrl,
                  sourceUrl: 'https://github.com/Mizauka/ValenceDrugDataList',
                  enabled: true,
                  enabledDatasetIds: {'hrt'},
                ).toJson(),
                const BackupDrugLibraryRef(
                  id: 'local-zip-lib',
                  name: 'Private Archive',
                  version: '1.0.0',
                  sourceKind: DrugLibrarySourceKind.zip,
                ).toJson(),
              ],
            }),
          );
        });

        await tester.pumpWidget(
          ValenceScope(
            controller: ctrl,
            child: MaterialApp(
              theme: ctrl.theme.materialTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: CustomDrugSetsPanel(ctrl: ctrl),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(const ValueKey('drug-libraries-pending-restore')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('drug-library-restore-official-url-lib')),
          findsOneWidget,
        );
        // Local ZIP library has no URL restore button, shows local re-import hint instead
        expect(
          find.byKey(const ValueKey('drug-library-restore-local-zip-lib')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('drug-libraries-deferred-doses-notice')),
          findsOneWidget,
        );

        // Tapping Dismiss removes the local-zip-lib pending item
        await tester.tap(
          find.byKey(const ValueKey('drug-library-dismiss-pending-local-zip-lib')),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(ctrl.engine.pendingLibraryRestores.length, 1);
      },
    );
  });
}
