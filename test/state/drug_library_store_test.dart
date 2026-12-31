import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/services/database/valence_database.dart';
import 'package:valence_app/services/drug_library_loader.dart';
import 'package:valence_app/state/app_scope.dart';
import 'package:valence_app/state/engine_store.dart';
import 'package:valence_app/state/package_insert_repository.dart';

Uint8List _zipMap(Map<String, String> files) {
  final archive = Archive();
  files.forEach((path, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Map<String, dynamic> _drug(
  String id,
  String name, {
  String? ddiClass,
  String? journalGroup,
}) => <String, dynamic>{
  'drug_id': id,
  'name': name,
  'zh_name': name,
  'ddi_class': ?ddiClass,
  'journal_group': ?journalGroup,
  'routes': [
    {'route': 'oral', 'unit': 'mg'},
  ],
  'model_type': 'one_compartment',
  'tracked_only': false,
  'parameters': {
    'half_life': 8.0,
    'ka': 1.0,
    'bioavailability': 0.85,
    'volume_of_distribution': 60.0,
  },
};

Map<String, dynamic> _ddiJson() => <String, dynamic>{
  'journal_only_classes': ['stimulant'],
  'classes': [
    {'id': 'stimulant', 'name': 'Stimulants', 'zh_name': '兴奋剂'},
    {'id': 'depressant', 'name': 'Depressants', 'zh_name': '镇静剂'},
  ],
  'interactions': [
    {
      'a': 'stimulant',
      'b': 'depressant',
      'severity': 'caution',
      'mechanism': 'cns_sedation',
      'dose_weighted': false,
      'zh_cn': '注意合用',
      'zh_tw': '注意合用',
      'en': 'Caution advised',
      'ja': '注意',
      'sources': ['Ref'],
      'reviewed_at': '2026-01-01',
    },
  ],
};

void main() {
  test('fresh ValenceAppController install starts with zero drugs and empty DDI', () async {
    SharedPreferences.setMockInitialValues({});
    PackageInsertRepository.instance.clearCache();
    final ctrl = ValenceAppController();
    addTearDown(ctrl.dispose);

    await ctrl.init();

    expect(ctrl.engine.allDrugs, isEmpty);
    expect(ctrl.engine.installedLibraries, isEmpty);
    expect(ctrl.engine.ddiConfig.classes, isEmpty);
    expect(ctrl.engine.ddiConfig.interactions, isEmpty);
    expect(ctrl.visibleDdiInteractions, isEmpty);
  });

  test(
    'installLibraryFromUrl, dataset toggle, updateLibrary, persistence across reopen, and deleteLibrary',
    () async {
      SharedPreferences.setMockInitialValues({});
      PackageInsertRepository.instance.clearCache();
      final db = ValenceDatabase.inMemory();
      addTearDown(db.close);

      var remoteVersion = '1.0.0';
      MockClient makeClient() => MockClient((req) async {
        final url = req.url.toString();
        if (url.endsWith('/valence_library.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'schema_version': 1,
                'id': 'official-test',
                'name': 'Official Test Lib',
                'version': remoteVersion,
                'datasets': [
                  {
                    'id': 'hrt',
                    'name': 'HRT',
                    'path': 'data/hrt.json',
                    'kind': 'hrt',
                    'default_enabled': true,
                  },
                  {
                    'id': 'journal_common',
                    'name': 'Common',
                    'path': 'data/common.json',
                    'kind': 'journal_common',
                    'journal_group': 'common',
                    'default_enabled': true,
                  },
                  {
                    'id': 'journal_class1',
                    'name': 'Class I',
                    'path': 'data/class1.json',
                    'kind': 'journal_class1',
                    'journal_group': 'china_class1',
                    'default_enabled': false,
                  },
                ],
                'ddi': ['data/ddi.json'],
                'inserts': ['data/inserts.json'],
              }),
            ),
            200,
          );
        }
        if (url.endsWith('/data/hrt.json')) {
          return http.Response.bytes(
            utf8.encode(jsonEncode([_drug('hrt_e2', 'Estradiol')])),
            200,
          );
        }
        if (url.endsWith('/data/common.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                _drug(
                  'journal_caffeine',
                  'Caffeine',
                  ddiClass: 'stimulant',
                  journalGroup: 'common',
                ),
                _drug(
                  'journal_alcohol',
                  'Alcohol',
                  ddiClass: 'depressant',
                  journalGroup: 'common',
                ),
              ]),
            ),
            200,
          );
        }
        if (url.endsWith('/data/class1.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode([
                _drug(
                  'journal_ketamine',
                  'Ketamine',
                  journalGroup: 'china_class1',
                ),
              ]),
            ),
            200,
          );
        }
        if (url.endsWith('/data/ddi.json')) {
          return http.Response.bytes(utf8.encode(jsonEncode(_ddiJson())), 200);
        }
        if (url.endsWith('/data/inserts.json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'hrt_e2': {
                  'source': 'FDA',
                  'indications': 'Estradiol replacement',
                },
              }),
            ),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final ctrl = ValenceAppController();
      addTearDown(ctrl.dispose);
      await ctrl.init(database: db);

      // 1. Install from GitHub repo URL
      final installed = await ctrl.engine.installLibraryFromUrl(
        'https://github.com/Mizauka/ValenceDrugDataList',
        client: makeClient(),
      );
      expect(installed.id, 'official-test');
      expect(installed.version, '1.0.0');
      expect(ctrl.engine.getDrug('hrt_e2'), isNotNull);
      expect(ctrl.engine.getDrug('journal_caffeine'), isNotNull);
      // default_enabled == false dataset is not loaded yet
      expect(ctrl.engine.getDrug('journal_ketamine'), isNull);
      // Drugs from enabled installed library are immediately visible in DDI & UI
      expect(ctrl.isDrugVisible(ctrl.engine.getDrug('journal_caffeine')!), isTrue);
      expect(ctrl.visibleDdiInteractions, isNotEmpty);
      // Package inserts are registered automatically
      final e2Insert = PackageInsertRepository.instance.getCached(
        ctrl.engine.getDrug('hrt_e2')!,
      );
      expect(e2Insert, isNotNull);
      expect(e2Insert!.indications, 'Estradiol replacement');

      // 2. Hand-created single custom drug stays isolated from libraries in backups
      await ctrl.engine.addDrug(_drug('custom_solo', 'My Solo Med'));
      final backup = jsonDecode(ctrl.exportFullBackupJson()) as Map<String, dynamic>;
      final exportedCustomIds = [
        for (final item in (backup['customDrugs'] as List))
          (item as Map)['drug_id'],
      ];
      expect(exportedCustomIds, equals(['custom_solo']));

      // 3. Enable Class I dataset
      await ctrl.engine.setLibraryDatasetEnabled(
        'official-test',
        'journal_class1',
        true,
      );
      expect(ctrl.engine.getDrug('journal_ketamine'), isNotNull);

      // 4. Update library preserves user's dataset toggle and bumps version
      remoteVersion = '1.1.0';
      final updated = await ctrl.engine.updateLibrary(
        'official-test',
        client: makeClient(),
      );
      expect(updated.version, '1.1.0');
      expect(updated.isDatasetEnabled('journal_class1'), isTrue);
      expect(ctrl.engine.getDrug('journal_ketamine'), isNotNull);

      // 5. Disable whole library -> library drugs & inserts disappear, custom drug stays
      await ctrl.engine.setLibraryEnabled('official-test', false);
      expect(ctrl.engine.getDrug('hrt_e2'), isNull);
      expect(ctrl.engine.getDrug('custom_solo'), isNotNull);
      expect(ctrl.engine.ddiConfig.interactions, isEmpty);

      // Re-enable and verify persistence across a fresh EngineStore on the same DB
      await ctrl.engine.setLibraryEnabled('official-test', true);
      final reopened = EngineStore();
      addTearDown(reopened.dispose);
      await reopened.init(database: db);
      expect(reopened.installedLibraries.length, 1);
      expect(reopened.installedLibraries.first.version, '1.1.0');
      expect(reopened.getDrug('hrt_e2'), isNotNull);
      expect(reopened.getDrug('journal_ketamine'), isNotNull);
      expect(reopened.getDrug('custom_solo'), isNotNull);

      // 6. Log a dose and delete the library -> logged dose remains intact
      await reopened.addDose(
        const DoseRecord(
          doseId: 'd1',
          drugId: 'hrt_e2',
          doseAmount: 2.0,
          timestamp: 1000.0,
          route: 'oral',
        ),
      );
      await reopened.deleteLibrary('official-test');
      expect(reopened.installedLibraries, isEmpty);
      expect(reopened.getDrug('hrt_e2'), isNull);
      expect(reopened.doses.length, 1);
      expect(reopened.getDrug('custom_solo'), isNotNull);
    },
  );

  test('installLibraryFromBytes imports ZIP and migrates legacy DbCustomDrugSets', () async {
    SharedPreferences.setMockInitialValues({});
    final db = ValenceDatabase.inMemory();
    addTearDown(db.close);

    // Seed a legacy v1 DbCustomDrugSets row
    await db.replaceAllCustomDrugSets([
      DbCustomDrugSetsCompanion.insert(
        setName: 'Legacy Pack',
        payloadJson: jsonEncode([_drug('custom_legacy_1', 'Legacy Med')]),
      ),
    ]);

    final store = EngineStore();
    addTearDown(store.dispose);
    await store.init(database: db);

    // Legacy set was auto-migrated to DbDrugLibraries
    expect(store.installedLibraries.length, 1);
    expect(store.installedLibraries.first.name, 'Legacy Pack');
    expect(store.getDrug('custom_legacy_1'), isNotNull);
    expect(await db.loadCustomDrugSets(), isEmpty);

    // Now install an additional library from a ZIP archive
    final zipBytes = _zipMap({
      'repo-main/valence_library.json': jsonEncode({
        'schema_version': 1,
        'id': 'zip-pack',
        'name': 'ZIP Pack',
        'version': '2.0.0',
        'datasets': [
          {'id': 'main', 'name': 'Main', 'path': 'meds.json'},
        ],
      }),
      'repo-main/meds.json': jsonEncode([_drug('custom_zip_1', 'Zip Med')]),
    });
    final lib = await store.installLibraryFromBytes('repo-main.zip', zipBytes);
    expect(lib.id, 'zip-pack');
    expect(lib.sourceKind, DrugLibrarySourceKind.zip);
    expect(store.getDrug('custom_zip_1'), isNotNull);
    expect(store.installedLibraries.length, 2);
  });
}
