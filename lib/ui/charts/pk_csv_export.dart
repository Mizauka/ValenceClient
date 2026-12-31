import '../../engine/index.dart';

/// Builds the PK chart CSV export.
///
/// CI guard: when a [CalibrationBand] exists but
/// [CalibrationBand.hasUncertaintyBand] is false (deterministic point-ratio
/// calibration), the ci68/ci95 columns are left blank instead of exporting
/// the band's zero-width bounds, which would read as a measured certainty
/// interval. The trailing `has_uncertainty_band` column annotates each row:
/// `true` (CI columns populated), `false` (calibrated point estimate only),
/// or blank (no calibration band for that drug).
String buildPkCsvExport(
  List<SimulationOutput> results,
  Map<String, CalibrationBand> bands,
) {
  final buf = StringBuffer()
    ..writeln(
      'drug,unit,iso_time,time_h,predicted,calibrated,'
      'ci68_low,ci68_high,ci95_low,ci95_high,has_uncertainty_band',
    );
  for (final r in results) {
    final b = bands[r.drugName];
    final hasBand = b != null && b.hasUncertaintyBand;
    for (var i = 0; i < r.timeH.length; i++) {
      final th = r.timeH[i];
      final iso = DateTime.fromMillisecondsSinceEpoch(
        (th * 3600000).round(),
      ).toUtc().toIso8601String();
      String cell(List<double>? values) =>
          values != null && i < values.length
          ? values[i].toStringAsFixed(4)
          : '';
      buf.writeln(
        [
          _escapeCsv(r.drugName),
          _escapeCsv(r.displayUnit),
          iso,
          th.toStringAsFixed(4),
          cell(r.concentrations),
          cell(b?.calibrated),
          if (hasBand) cell(b.ci68Low) else '',
          if (hasBand) cell(b.ci68High) else '',
          if (hasBand) cell(b.ci95Low) else '',
          if (hasBand) cell(b.ci95High) else '',
          if (b == null) '' else hasBand.toString(),
        ].join(','),
      );
    }
  }
  return buf.toString();
}

String _escapeCsv(String value) {
  if (!value.contains(',') && !value.contains('"') && !value.contains('\n')) {
    return value;
  }
  return '"${value.replaceAll('"', '""')}"';
}
