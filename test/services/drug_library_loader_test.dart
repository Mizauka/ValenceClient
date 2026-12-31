import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:valence_app/services/drug_library_loader.dart';

Uint8List _buildZip(Map<String, String> files) {
  final archive = Archive();
  files.forEach((path, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Map<String, dynamic> _sampleDrug(String id, String name, {String? ddiClass}) =>
    <String, dynamic>{
      'drug_id': id,
      'name': name,
      'zh_name': name,
      'routes': [
        {'route': 'oral', 'unit': 'mg'},
      ],
      'model_type': 'one_compartment',
      'tracked_only': false,
      'ddi_class': ?ddiClass,
      'parameters': {
        'half_life': 6.0,
        'ka': 1.2,
        'bioavailability': 0.9,
        'volume_of_distribution': 50.0,
      },
    };

Map<String, dynamic> _sampleDdi() => <String, dynamic>{
  'journal_only_classes': ['stimulant'],
  'classes': [
    {'id': 'stimulant', 'name': 'Stimulants', 'zh_name': '兴奋剂'},
    {'id': 'ssri', 'name': 'SSRIs', 'zh_name': 'SSRI'},
  ],
  'interactions': [
    {
      'a': 'stimulant',
      'b': 'ssri',
      'severity': 'caution',
      'mechanism': 'serotonin_toxicity',
      'dose_weighted': false,
      'zh_cn': '谨慎合用',
      'zh_tw': '謹慎合用',
      'en': 'Use with caution',
      'ja': '併用注意',
      'sources': ['Clinical reference'],
      'reviewed_at': '2026-01-01',
    },
  ],
};

Map<String, dynamic> _sampleInserts() => <String, dynamic>{
  'hrt_test_e2': {
    'source': 'Test Monograph',
    'indications': 'Test indication text',
  },
};

Map<String, dynamic> _sampleManifest({int schemaVersion = 1}) =>
    <String, dynamic>{
      'schema_version': schemaVersion,
      'id': 'acme-core',
      'name': 'Acme Drug Library',
      'version': '1.2.3',
      'description': 'Test standardized drug library',
      'author': 'Acme',
      'datasets': [
        {
          'id': 'hrt',
          'name': 'HRT',
          'name_i18n': {'zh_cn': '激素替代', 'en': 'HRT'},
          'path': 'data/hrt.json',
          'kind': 'hrt',
          'default_enabled': true,
        },
        {
          'id': 'class1',
          'name': 'Class I',
          'path': 'data/class1.json',
          'kind': 'journal_class1',
          'journal_group': 'china_class1',
          'default_enabled': false,
        },
      ],
      'ddi': ['data/ddi.json'],
      'inserts': ['data/inserts.json'],
    };

void main() {
  group('DrugLibraryLoader.resolveUrl', () {
    test('normalizes GitHub repo URLs, branches, and owner/repo shorthand', () {
      final a = DrugLibraryLoader.resolveUrl(
        'https://github.com/Mizauka/ValenceDrugDataList',
      );
      expect(a.mode, ResolvedSourceMode.githubRepo);
      expect(a.githubOwner, 'Mizauka');
      expect(a.githubRepo, 'ValenceDrugDataList');
      expect(a.githubRef, isNull);

      final b = DrugLibraryLoader.resolveUrl(
        'https://github.com/Mizauka/ValenceDrugDataList/tree/v0.3.0',
      );
      expect(b.mode, ResolvedSourceMode.githubRepo);
      expect(b.githubRef, 'v0.3.0');

      final c = DrugLibraryLoader.resolveUrl('Mizauka/ValenceDrugDataList@dev');
      expect(c.mode, ResolvedSourceMode.githubRepo);
      expect(c.githubOwner, 'Mizauka');
      expect(c.githubRepo, 'ValenceDrugDataList');
      expect(c.githubRef, 'dev');
      expect(c.displayUrl, 'https://github.com/Mizauka/ValenceDrugDataList/tree/dev');

      final d = DrugLibraryLoader.resolveUrl(
        'https://example.org/packs/drugs.zip',
      );
      expect(d.mode, ResolvedSourceMode.directZip);

      final e = DrugLibraryLoader.resolveUrl(
        'https://example.org/packs/valence_library.json',
      );
      expect(e.mode, ResolvedSourceMode.directManifestJson);
    });

    test('rejects empty or non-HTTP invalid inputs', () {
      expect(
        () => DrugLibraryLoader.resolveUrl('   '),
        throwsFormatException,
      );
      expect(
        () => DrugLibraryLoader.resolveUrl('ftp://example.com/lib.zip'),
        throwsFormatException,
      );
      expect(
        () => DrugLibraryLoader.resolveUrl('not a url'),
        throwsFormatException,
      );
    });
  });

  group('DrugLibraryLoader.loadFromUrl (mocked HTTP)', () {
    test('fetches GitHub repo via raw.githubusercontent.com with master fallback', () async {
      final responses = <String, String>{
        'https://raw.githubusercontent.com/org/repo/master/valence_library.json':
            jsonEncode(_sampleManifest()),
        'https://raw.githubusercontent.com/org/repo/master/data/hrt.json':
            jsonEncode([_sampleDrug('hrt_test_e2', 'Estradiol')]),
        'https://raw.githubusercontent.com/org/repo/master/data/class1.json':
            jsonEncode([
              _sampleDrug('journal_test_amp', 'Amphetamine', ddiClass: 'stimulant'),
            ]),
        'https://raw.githubusercontent.com/org/repo/master/data/ddi.json':
            jsonEncode(_sampleDdi()),
        'https://raw.githubusercontent.com/org/repo/master/data/inserts.json':
            jsonEncode(_sampleInserts()),
      };
      final client = MockClient((req) async {
        final body = responses[req.url.toString()];
        if (body == null) return http.Response('Not found', 404);
        return http.Response.bytes(utf8.encode(body), 200);
      });

      final lib = await DrugLibraryLoader.loadFromUrl(
        'https://github.com/org/repo',
        client: client,
      );

      expect(lib.id, 'acme-core');
      expect(lib.name, 'Acme Drug Library');
      expect(lib.version, '1.2.3');
      expect(lib.sourceKind, DrugLibrarySourceKind.repoUrl);
      expect(lib.sourceUrl, 'https://github.com/org/repo');
      expect(lib.datasets.length, 2);
      expect(lib.enabledDatasetIds, equals({'hrt'}));
      expect(lib.totalDrugCount, 2);
      expect(lib.activeDrugCount, 1);
      expect(lib.ddiPayloads.length, 1);
      expect(lib.inserts.containsKey('hrt_test_e2'), isTrue);
      expect(lib.datasets.first.manifest.displayNameForLocaleKey('zh_cn'), '激素替代');
    });

    test('downloads direct .zip URL cleanly', () async {
      final zipBytes = _buildZip({
        'valence_library.json': jsonEncode(_sampleManifest()),
        'data/hrt.json': jsonEncode([_sampleDrug('hrt_test_e2', 'Estradiol')]),
        'data/class1.json': jsonEncode([
          _sampleDrug('journal_test_amp', 'Amphetamine'),
        ]),
        'data/ddi.json': jsonEncode(_sampleDdi()),
        'data/inserts.json': jsonEncode(_sampleInserts()),
      });
      final client = MockClient((req) async {
        return http.Response.bytes(zipBytes, 200);
      });

      final lib = await DrugLibraryLoader.loadFromUrl(
        'https://cdn.example.com/acme.zip',
        client: client,
      );
      expect(lib.id, 'acme-core');
      expect(lib.sourceKind, DrugLibrarySourceKind.repoUrl);
      expect(lib.sourceUrl, 'https://cdn.example.com/acme.zip');
      expect(lib.totalDrugCount, 2);
    });

    test('rejects unsupported schema_version > 1 and path traversal', () async {
      final futureManifest = _sampleManifest(schemaVersion: 99);
      final client1 = MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(jsonEncode(futureManifest)),
          200,
        ),
      );
      await expectLater(
        DrugLibraryLoader.loadFromUrl(
          'https://example.com/valence_library.json',
          client: client1,
        ),
        throwsFormatException,
      );

      final traversalManifest = _sampleManifest();
      (traversalManifest['datasets'] as List)[0]['path'] = '../secret.json';
      final client2 = MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(jsonEncode(traversalManifest)),
          200,
        ),
      );
      await expectLater(
        DrugLibraryLoader.loadFromUrl(
          'https://example.com/valence_library.json',
          client: client2,
        ),
        throwsFormatException,
      );
    });
  });

  group('DrugLibraryLoader.parseFromBytes (ZIP & JSON)', () {
    test('unwraps single top-level GitHub Download ZIP wrapper folder', () {
      final zipBytes = _buildZip({
        'ValenceDrugDataList-main/valence_library.json':
            jsonEncode(_sampleManifest()),
        'ValenceDrugDataList-main/data/hrt.json': jsonEncode([
          _sampleDrug('hrt_test_e2', 'Estradiol'),
        ]),
        'ValenceDrugDataList-main/data/class1.json': jsonEncode([
          _sampleDrug('journal_test_amp', 'Amphetamine'),
        ]),
        'ValenceDrugDataList-main/data/ddi.json': jsonEncode(_sampleDdi()),
        'ValenceDrugDataList-main/data/inserts.json':
            jsonEncode(_sampleInserts()),
      });

      final lib = DrugLibraryLoader.parseFromBytes(
        'ValenceDrugDataList-main.zip',
        zipBytes,
      );
      expect(lib.id, 'acme-core');
      expect(lib.sourceKind, DrugLibrarySourceKind.zip);
      expect(lib.datasets.length, 2);
      expect(lib.inserts.containsKey('hrt_test_e2'), isTrue);
    });

    test('auto-discovers drug arrays, DDI, and inserts in manifest-less ZIP', () {
      final zipBytes = _buildZip({
        'my_pack/custom_meds.json': jsonEncode([
          _sampleDrug('custom_alpha', 'Alpha'),
        ]),
        'my_pack/rules.json': jsonEncode(_sampleDdi()),
        'my_pack/monographs.json': jsonEncode(_sampleInserts()),
      });

      final lib = DrugLibraryLoader.parseFromBytes('MyPack.zip', zipBytes);
      expect(lib.id, 'zip-mypack');
      expect(lib.name, 'MyPack');
      expect(lib.totalDrugCount, 1);
      expect(lib.ddiPayloads.length, 1);
      expect(lib.inserts.containsKey('hrt_test_e2'), isTrue);
    });

    test('parses bare .json drug arrays for backward compatibility', () {
      final bytes = Uint8List.fromList(
        utf8.encode(jsonEncode([_sampleDrug('custom_beta', 'Beta')])),
      );
      final lib = DrugLibraryLoader.parseFromBytes('MyDrugs.json', bytes);
      expect(lib.id, 'json-mydrugs');
      expect(lib.name, 'MyDrugs');
      expect(lib.sourceKind, DrugLibrarySourceKind.json);
      expect(lib.totalDrugCount, 1);
    });
  });
}
