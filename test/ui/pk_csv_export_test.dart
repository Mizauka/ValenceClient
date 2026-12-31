import 'package:flutter_test/flutter_test.dart';
import 'package:valence_app/engine/index.dart';
import 'package:valence_app/ui/charts/pk_csv_export.dart';

SimulationOutput _result(String name) => SimulationOutput(
  timeH: const [500000.0, 500001.0],
  concentrations: const [10.0, 20.0],
  drugName: name,
  groupId: name,
  displayUnit: 'ng/mL',
  molecularWeight: 300.0,
);

CalibrationBand _band({required bool hasUncertaintyBand}) => CalibrationBand(
  calibrated: const [11.0, 22.0],
  // Zero-width bounds, as produced by point-ratio calibration.
  ci68Low: const [11.0, 22.0],
  ci68High: const [11.0, 22.0],
  ci95Low: const [11.0, 22.0],
  ci95High: const [11.0, 22.0],
  hasUncertaintyBand: hasUncertaintyBand,
);

List<List<String>> _rows(String csv) => [
  for (final line in csv.trim().split('\n')) line.split(','),
];

void main() {
  group('buildPkCsvExport CI guard', () {
    test('hasUncertaintyBand == false blanks CI columns, keeps calibrated',
        () {
      final rows = _rows(
        buildPkCsvExport(
          [_result('DrugA')],
          {'DrugA': _band(hasUncertaintyBand: false)},
        ),
      );
      expect(rows.first.last, 'has_uncertainty_band');
      // drug,unit,iso,time_h,predicted,calibrated,ci68lo,ci68hi,ci95lo,ci95hi,flag
      expect(rows[1].sublist(4), [
        '10.0000',
        '11.0000',
        '',
        '',
        '',
        '',
        'false',
      ]);
      expect(rows[2].sublist(6), ['', '', '', '', 'false']);
    });

    test('hasUncertaintyBand == true exports CI bounds and flag', () {
      final band = CalibrationBand(
        calibrated: const [11.0, 22.0],
        ci68Low: const [9.0, 18.0],
        ci68High: const [13.0, 26.0],
        ci95Low: const [7.0, 14.0],
        ci95High: const [15.0, 30.0],
        hasUncertaintyBand: true,
      );
      final rows = _rows(buildPkCsvExport([_result('DrugA')], {'DrugA': band}));
      expect(rows[1].sublist(4), [
        '10.0000',
        '11.0000',
        '9.0000',
        '13.0000',
        '7.0000',
        '15.0000',
        'true',
      ]);
    });

    test('no band leaves calibrated/CI/flag blank', () {
      final rows = _rows(buildPkCsvExport([_result('DrugA')], const {}));
      expect(rows[1].sublist(4), ['10.0000', '', '', '', '', '', '']);
    });

    test('short band arrays do not throw and blank missing cells', () {
      const band = CalibrationBand(
        calibrated: [11.0],
        ci68Low: [9.0],
        ci68High: [13.0],
        ci95Low: [7.0],
        ci95High: [15.0],
        hasUncertaintyBand: true,
      );
      final rows = _rows(buildPkCsvExport([_result('DrugA')], {'DrugA': band}));
      expect(rows[2].sublist(4), ['20.0000', '', '', '', '', '', 'true']);
    });
  });
}
