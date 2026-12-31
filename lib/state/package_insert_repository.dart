import '../engine/index.dart';
import '../services/app_log.dart';

/// In-memory repository for package inserts and harm-reduction monographs
/// provided by user-installed drug libraries (§10.9, §30.9).
///
/// The client ships zero bundled inserts; whenever drug libraries are loaded,
/// enabled, toggled, or updated, [EngineStore] synchronizes active inserts here.
class PackageInsertRepository {
  PackageInsertRepository._();

  static final PackageInsertRepository instance = PackageInsertRepository._();

  final Map<String, DrugPackageInsert> _byDrugId = {};

  /// Replaces all active inserts from the currently enabled drug libraries.
  ///
  /// Libraries are applied in installation order; later entries override
  /// earlier ones for the same `drug_id`.
  void replaceFromLibraries(
    Iterable<Map<String, Map<String, dynamic>>> libraryInsertMaps,
  ) {
    _byDrugId.clear();
    for (final rawMap in libraryInsertMaps) {
      rawMap.forEach((drugId, rawInsert) {
        try {
          final insert = DrugPackageInsert.fromJson(drugId, rawInsert);
          if (insert.hasContent) {
            _byDrugId[drugId] = insert;
          }
        } on Object catch (e) {
          appLog('PackageInsertRepository: skipped invalid insert "$drugId" ($e)');
        }
      });
    }
  }

  /// Registers a single raw insert map (useful in tests or single-library updates).
  void registerRawInserts(Map<String, Map<String, dynamic>> rawMap) {
    rawMap.forEach((drugId, rawInsert) {
      try {
        final insert = DrugPackageInsert.fromJson(drugId, rawInsert);
        if (insert.hasContent) {
          _byDrugId[drugId] = insert;
        }
      } on Object catch (e) {
        appLog('PackageInsertRepository: skipped invalid insert "$drugId" ($e)');
      }
    });
  }

  /// Synchronously returns the package insert for [drug] if an installed
  /// enabled library provides one.
  DrugPackageInsert? getCached(DrugRecord drug) => _byDrugId[drug.drugId];

  /// Returns the package insert for [drug] if available.
  Future<DrugPackageInsert?> loadForDrug(DrugRecord drug) async =>
      _byDrugId[drug.drugId];

  /// Clears all cached inserts (used on vault lock and in tests).
  void clearCache() {
    _byDrugId.clear();
  }
}
