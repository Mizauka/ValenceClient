/// Per-parameter estimated-PK provenance parsed from a raw drug record
/// (spec §30.13).
///
/// The dataset is moving `estimated_pk` from a single bool to a
/// per-parameter map so the UI can say *which* parameters are class
/// estimates instead of flagging the whole record. The engine's
/// `DrugRecord.estimatedPk` only understands the legacy bool, so the client
/// keeps this side detail from the raw JSON it already holds (installed
/// library payloads / preset / custom-drug payloads) and merges it at
/// display time.
///
/// Accepted shapes (all equivalent after parsing):
/// - legacy bool: `true` = every parameter estimated, `false`/absent = none
/// - per-parameter map: `{"half_life": true, "ka": "estimated",
///   "volume_of_distribution": false}` — a parameter counts as estimated
///   when its value is `true`, a string other than a measured marker
///   (`measured` / `sourced` / `false` / `no` / empty), or a nested map
///   with `estimated: true`
/// - list of parameter names: `["half_life", "ka"]`
class EstimatedPkDetail {
  const EstimatedPkDetail._({required this.all, required this.parameters});

  /// Legacy `estimated_pk: true` — the whole parameter set is estimated.
  const EstimatedPkDetail.all() : this._(all: true, parameters: const {});

  const EstimatedPkDetail.none() : this._(all: false, parameters: const {});

  /// True only for the legacy whole-record bool form.
  final bool all;

  /// Parameter keys (as in `parameters`, e.g. `half_life`) explicitly
  /// marked estimated in the per-parameter form.
  final Set<String> parameters;

  bool get anyEstimated => all || parameters.isNotEmpty;

  bool isEstimated(String parameterKey) =>
      all || parameters.contains(parameterKey);

  /// Parses the `estimated_pk` value of a raw drug map. Unknown shapes
  /// degrade to [EstimatedPkDetail.none] rather than throwing, matching
  /// the lenient user-library import path.
  static EstimatedPkDetail fromRawValue(Object? raw) {
    if (raw == true) return const EstimatedPkDetail.all();
    if (raw is Map) {
      final params = <String>{};
      for (final entry in raw.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty) continue;
        if (_valueMarksEstimated(entry.value)) params.add(key);
      }
      return EstimatedPkDetail._(all: false, parameters: params);
    }
    if (raw is List) {
      final params = <String>{
        for (final v in raw)
          if (v.toString().trim().isNotEmpty) v.toString().trim(),
      };
      return EstimatedPkDetail._(all: false, parameters: params);
    }
    return const EstimatedPkDetail.none();
  }

  /// Parses a whole raw drug record map (reads `estimated_params`,
  /// `estimated_parameters`, `estimated_pk_parameters`, or `estimated_pk`
  /// per spec §30.13, preferring granular per-parameter maps/lists when
  /// present alongside a legacy `estimated_pk: true` boolean).
  static EstimatedPkDetail fromRawDrug(Map<dynamic, dynamic> rawDrug) {
    final granular =
        rawDrug['estimated_params'] ??
        rawDrug['estimated_parameters'] ??
        rawDrug['estimated_pk_parameters'];
    if (granular is Map || granular is List) {
      return fromRawValue(granular);
    }
    return fromRawValue(rawDrug['estimated_pk'] ?? granular);
  }

  static bool _valueMarksEstimated(Object? value) {
    if (value == true) return true;
    if (value is Map) return value['estimated'] == true;
    if (value is String) {
      final v = value.trim().toLowerCase();
      return v.isNotEmpty &&
          v != 'measured' &&
          v != 'sourced' &&
          v != 'false' &&
          v != 'no' &&
          v != 'none';
    }
    return false;
  }
}
