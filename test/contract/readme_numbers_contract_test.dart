import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/drug_data_test_loader.dart';

/// Numbers contract: the substance / DDI-rule / DDI-class counts quoted in
/// README.md, README.zh-CN.md and spec/30 must match the dataset manifest
/// and DDI payloads shipped by `valence_drug_data_list`. Counts are derived
/// from the data, never hardcoded here, so a dataset change that is not
/// reflected in the docs fails this test instead of drifting silently.
void main() {
  group('README/spec numbers match dataset manifest', () {
    late int substanceCount;
    late int ruleCount;
    late int activeRuleCount;
    late List<String> classIds;

    setUpAll(() {
      final manifest =
          jsonDecode(readDrugDataTextSync(ValenceDrugAssets.libraryManifest))
              as Map<String, dynamic>;
      substanceCount = manifest['substance_count'] as int;

      // Manifest count must agree with both its per-dataset counts and the
      // actual drug records.
      var manifestSum = 0;
      var actualSum = 0;
      for (final ds in manifest['datasets'] as List<dynamic>) {
        final m = ds as Map<String, dynamic>;
        manifestSum += m['count'] as int;
        actualSum += loadDrugDataListSync(
          '${ValenceDrugAssets.packagePrefix}${m['path']}',
        ).length;
      }
      expect(manifestSum, substanceCount, reason: 'manifest dataset counts');
      expect(actualSum, substanceCount, reason: 'actual drug records');

      final merged = loadBundledDdiConfigJsonSync();
      final interactions = merged['interactions'] as List<dynamic>;
      ruleCount = interactions.length;
      classIds = [
        for (final c in merged['classes'] as List<dynamic>)
          (c as Map<String, dynamic>)['id'] as String,
      ];
      // Active alert = not lowRisk and not UNVERIFIED-only (spec §30.7).
      activeRuleCount = interactions.where((raw) {
        final rule = raw as Map<String, dynamic>;
        if (rule['severity'] == 'lowRisk') return false;
        final sources = (rule['sources'] as List<dynamic>? ?? const [])
            .map((s) => s.toString())
            .toList();
        final unverifiedOnly =
            sources.isNotEmpty &&
            sources.every((s) => s.startsWith('UNVERIFIED'));
        return !unverifiedOnly;
      }).length;
    });

    test('README.md quotes manifest substance/rule/class/active counts', () {
      final readme = File('README.md').readAsStringSync();
      expect(readme, contains('$substanceCount curated substances'));
      expect(readme, contains('$ruleCount drug–drug interaction rules'));
      expect(readme, contains('${classIds.length} substance classes'));
      expect(readme, contains('$activeRuleCount active alert'));
    });

    test('README.zh-CN.md quotes manifest substance/rule/class/active counts',
        () {
      final readme = File('README.zh-CN.md').readAsStringSync();
      expect(readme, contains('$substanceCount 种'));
      expect(readme, contains('${classIds.length} 个物质类别'));
      expect(readme, contains('$ruleCount 条药物相互作用规则'));
      expect(readme, contains('$activeRuleCount 条运行时主动告警'));
    });

    test('spec/30 quotes counts and lists every DDI class id', () {
      final spec = File('spec/30-dataset-and-ddi.md').readAsStringSync();
      expect(spec, contains('$substanceCount 种药物'));
      expect(spec, contains('当前 $ruleCount 条中主动告警 $activeRuleCount 条'));
      expect(spec, contains('共 ${classIds.length} 个 DDI 类别'));
      for (final id in classIds) {
        expect(spec, contains('| `$id` |'), reason: 'spec §30.6 missing $id');
      }
    });
  });
}
