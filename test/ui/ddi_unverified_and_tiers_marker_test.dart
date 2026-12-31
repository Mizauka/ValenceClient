import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:valance_ui/valance_ui.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/i18n/i18n.dart';
import 'package:valence_app/ui/views/drug_insert_section.dart';

DrugRecord _drug(Map<String, dynamic> extra) => DrugRecord.fromRawJson({
  'drug_id': 'marker_drug',
  'name': 'Marker Drug',
  'model_type': 'one_compartment',
  'group_id': 'marker_drug',
  'dose_unit': 'mg',
  'display_unit': 'ng/mL',
  'molecular_weight': 300.0,
  'routes': [
    {'route': 'oral', 'unit': 'mg'},
  ],
  'parameters': const {
    'half_life': 12.0,
    'ka': 1.0,
    'volume_of_distribution': 1.0,
    'bioavailability': 0.9,
  },
  ...extra,
});

void main() {
  test('unverified DDI and no-tiers copy exists in all four locales', () {
    for (final locale in VlLocale.values) {
      final clinical = getClinicalUiMessages(locale);
      expect(clinical.ddiUnverifiedBadge, isNotEmpty, reason: '$locale');
      expect(clinical.ddiUnverifiedNotice, isNotEmpty, reason: '$locale');
      final insert = getDrugInsertMessages(locale);
      expect(insert.tiersNotApplicableText, isNotEmpty, reason: '$locale');
      expect(insert.tiersNoVerifiableDataText, isNotEmpty, reason: '$locale');
      expect(
        insert.tiersNotApplicableText,
        isNot(insert.tiersNoVerifiableDataText),
        reason: '$locale distinguishes the two no-tiers reasons',
      );
    }
  });

  testWidgets('tiers card states no-tier-data for marker entries', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final themeCtrl = VlThemeController();
    addTearDown(themeCtrl.dispose);
    final msg = getDrugInsertMessages(VlLocale.zhCN);

    Future<void> pump(DrugRecord drug) => tester.pumpWidget(
      MaterialApp(
        theme: themeCtrl.materialTheme,
        home: Scaffold(
          body: DrugDosageTiersCard(
            drug: drug,
            locale: VlLocale.zhCN,
            msg: msg,
          ),
        ),
      ),
    );

    await pump(_drug({'tiers_not_applicable': 'inhaled_mac'}));
    expect(find.text(msg.dosageTiersTitle), findsOneWidget);
    expect(find.text(msg.tiersNotApplicableText), findsOneWidget);

    await pump(_drug({'tiers_status': 'no_verifiable_data'}));
    expect(find.text(msg.tiersNoVerifiableDataText), findsOneWidget);

    // No tiers and no marker: legacy synthesized estimated tiers still show.
    await pump(_drug(const {}));
    expect(find.text(msg.dosageTiersTitle), findsOneWidget);
    expect(find.text(msg.tierEstimatedBadge), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
