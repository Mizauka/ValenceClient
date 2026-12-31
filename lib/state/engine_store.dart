import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/index.dart';
import '../services/app_log.dart';
import '../services/database/valence_database.dart';
import '../services/drug_library_loader.dart';
import 'engine_persistence.dart';
import 'legacy_prefs_migration.dart';
import 'package_insert_repository.dart';
import 'zh_search_normalizer.dart';

part 'engine_store_models.dart';
part 'engine_store_mutations.dart';

class EngineStore extends _EngineStoreBase with _EngineStoreMutationsMixin {
  static const String userStorageKey = EnginePersistence.userStorageKey;
  static const String customDrugsStorageKey =
      EnginePersistence.customDrugsStorageKey;
  static const String customDrugSetsStorageKey =
      EnginePersistence.customDrugSetsStorageKey;
  static const String dosesStorageKey = EnginePersistence.dosesStorageKey;
  static const String plansStorageKey = EnginePersistence.plansStorageKey;
  static const String weightCacheKey = EnginePersistence.weightCacheKey;

  static const Duration undoWindow = Duration(seconds: 5);
  static const Duration defaultDebounce = Duration(milliseconds: 150);
}

abstract class _EngineStoreBase extends ChangeNotifier {
  final ValenceEngine _engine = ValenceEngine();
  final Expando<String> _searchIndexCache = Expando<String>();

  final List<DrugRecord> _presetDrugs = [];
  DdiConfig? _presetDdiConfig;
  final List<InstalledDrugLibrary> _installedLibraries = [];
  final List<BackupDrugLibraryRef> _pendingLibraryRestores = [];
  final List<Map<String, dynamic>> _pendingLegacyDoseEvents = [];
  final Map<String, DrugRecord> _userCustomDrugs = {};
  final Set<String> _libraryDrugIds = {};

  /// Installed external drug libraries (from GitHub URL, ZIP, or JSON).
  List<InstalledDrugLibrary> get installedLibraries =>
      List<InstalledDrugLibrary>.unmodifiable(_installedLibraries);

  /// Drug libraries referenced by an imported backup that are not yet installed
  /// on this device (§20.10).
  List<BackupDrugLibraryRef> get pendingLibraryRestores =>
      List<BackupDrugLibraryRef>.unmodifiable(_pendingLibraryRestores);

  /// Legacy `ester`-only dose events waiting for a matching drug library to be
  /// installed before they can be resolved into `DoseRecord`s (§20.10).
  int get pendingLegacyDoseCount => _pendingLegacyDoseEvents.length;

  /// Whether any backup library restore or legacy dose deferral is pending.
  bool get hasPendingRecovery =>
      _pendingLibraryRestores.isNotEmpty || _pendingLegacyDoseEvents.isNotEmpty;

  /// Serializes installed libraries into lightweight `drugLibraries` backup
  /// references (§20.10).
  List<Map<String, dynamic>> exportBackupLibraryRefsJson() => [
    for (final lib in _installedLibraries) lib.toBackupRef().toJson(),
  ];

  /// Whether [drugId] is currently provided by an installed & enabled library.
  bool isDrugFromInstalledLibrary(String drugId) =>
      _libraryDrugIds.contains(drugId);

  /// Legacy alias returning display names of installed libraries.
  List<String> get customDrugSetNames =>
      [for (final lib in _installedLibraries) lib.name]..sort();

  ValenceDatabase? _db;
  bool _ownsDb = false;
  bool _ready = false;
  bool _loading = false;
  String? _error;
  String? _ddiLoadError;
  int _revision = 0;
  int _lastRecomputedGroupCount = 0;
  final ValueNotifier<int> _plansRevision = ValueNotifier<int>(0);
  final EngineWriteQueue _writeQueue = EngineWriteQueue();
  PersistenceErrorHandler? onPersistenceError;
  List<Map<String, dynamic>> Function()? feelingsJsonProvider;
  void Function(DoseRecord dose)? onDoseAdded;

  EngineUndoEntry? _pendingUndo;

  ValueListenable<int> get plansRevisionListenable => _plansRevision;
  int get plansRevision => _plansRevision.value;

  EngineUndoEntry? get pendingUndo {
    final entry = _pendingUndo;
    if (entry == null) return null;
    if (DateTime.now().difference(entry.deletedAt) > EngineStore.undoWindow) {
      _pendingUndo = null;
      return null;
    }
    return entry;
  }

  bool get canUndoDelete => pendingUndo != null;

  void _bumpPlansRevision() {
    _plansRevision.value = _plansRevision.value + 1;
  }

  void _recordPendingUndo(EngineUndoEntry entry) {
    _pendingUndo = entry;
  }

  void clearPendingUndo() {
    _pendingUndo = null;
  }

  Timer? _recomputeTimer;
  final Set<String> _pendingDirtyGroups = {};
  bool _pendingFullRecompute = false;

  List<DrugRecord> _allDrugs = const [];
  List<DisplayDose> _doses = const [];
  List<LabResult> _labResults = const [];
  CalibrationModelType _calibModel = CalibrationModelType.ratio;
  List<Plan> _plans = const [];

  List<SimulationOutput> _rawResults = const [];
  Map<String, CalibrationBand> _calibrationBands = const {};
  List<SubstanceSummary> _summaries = const [];
  List<EffectSeries> _effectSeries = const [];
  List<EffectSeries> _chartEffectSeries = const [];
  List<EffectSummary> _effectSummaries = const [];
  List<SubstanceToleranceState> _toleranceStates = const [];
  DdiConfig _ddiConfig = DdiConfig.empty;
  List<ActiveDdiWarning> _activeDdiWarnings = const [];

  bool get isReady => _ready;
  bool get isLoading => _loading;
  String? get error => _error;
  String? get ddiLoadError => _ddiLoadError;
  bool get hasDdiLoadError => _ddiLoadError != null;
  int get revision => _revision;
  int get lastRecomputedGroupCount => _lastRecomputedGroupCount;
  bool get hasPendingRecompute => _recomputeTimer?.isActive ?? false;

  double get weight => _engine.getWeight();
  List<DrugRecord> get allDrugs => _allDrugs;
  bool get hasUnresolvedDoseDrugs =>
      _engine.getAllDoses().any((dose) => _engine.getDrug(dose.drugId) == null);

  List<DisplayDose> get doses => _doses;
  List<LabResult> get labResults => _labResults;
  CalibrationModelType get calibrationModel => _calibModel;
  List<Plan> get plans => _plans;

  List<SimulationOutput> get rawResults => _rawResults;
  Map<String, CalibrationBand> get calibrationBands => _calibrationBands;
  List<SubstanceSummary> get summaries => _summaries;
  List<EffectSeries> get effectSeries => _effectSeries;
  List<EffectSeries> get chartEffectSeries => _chartEffectSeries;
  List<EffectSummary> get effectSummaries => _effectSummaries;
  List<SubstanceToleranceState> get toleranceStates => _toleranceStates;
  bool get hasEffectDoses => _effectSeries.isNotEmpty;

  SubstanceToleranceState? toleranceStateFor(String drugId) {
    for (final s in _toleranceStates) {
      if (s.drugId == drugId) return s;
    }
    return null;
  }
  DdiConfig get ddiConfig => _ddiConfig;
  List<ActiveDdiWarning> get activeDdiWarnings => _activeDdiWarnings;

  /// Read-only cross-domain snapshot of concentrations, PD effects, target
  /// occupancy, receptor tolerance, active DDIs, and 24h doses at [epochH].
  ///
  /// Designed as the stable anti-corruption port for future Mood/Feelings and
  /// Multiplicity/Plurality modules.
  PharmacologicalSnapshot snapshotAt(
    double epochH, {
    bool applyTolerance = true,
  }) => buildPharmacologicalSnapshotAt(
    epochH: epochH,
    pkResults: _rawResults,
    calibrationBands: _calibrationBands,
    effectSeries: _effectSeries,
    toleranceStates: _toleranceStates,
    allDoses: _engine.getAllDoses(),
    resolveDrug: _engine.getDrug,
    ddiConfig: _ddiConfig,
    weightKg: _engine.getWeight(),
    applyTolerance: applyTolerance,
  );

  DrugRecord? getDrug(String id) => _engine.getDrug(id);

  String _getSearchBlob(DrugRecord d) {
    final cached = _searchIndexCache[d];
    if (cached != null) return cached;
    final blob = normalizeSearchText(
      [
        d.name,
        d.zhName ?? '',
        d.drugId,
        d.groupId,
        d.category ?? '',
        d.tags.join('\u0000'),
        d.aliases.join('\u0000'),
      ].join('\u0000'),
    );
    _searchIndexCache[d] = blob;
    return blob;
  }

  bool matchesDrugQuery(DrugRecord d, String queryLower) {
    if (queryLower.isEmpty) return true;
    final normalizedQuery = normalizeSearchText(queryLower);
    return _getSearchBlob(d).contains(normalizedQuery);
  }

  /// Clears all in-memory sensitive user records when locking the vault.
  void resetForLock() {
    _recomputeTimer?.cancel();
    _recomputeTimer = null;
    _engine.clearDoses();
    _engine.clearLabResults();
    for (final d in _engine.getAllDrugs().toList()) {
      _engine.removeDrug(d.drugId);
    }
    _engine.setWeight(60.0);
    _engine.setCalibrationModel(CalibrationModelType.ratio);
    _presetDrugs.clear();
    _presetDdiConfig = null;
    _installedLibraries.clear();
    _pendingLibraryRestores.clear();
    _pendingLegacyDoseEvents.clear();
    _userCustomDrugs.clear();
    _libraryDrugIds.clear();
    _ddiConfig = DdiConfig.empty;
    _ddiLoadError = null;
    PackageInsertRepository.instance.clearCache();
    _allDrugs = const [];
    _plans = const [];
    _doses = const [];
    _labResults = const [];
    _calibModel = CalibrationModelType.ratio;
    _rawResults = const [];
    _calibrationBands = const {};
    _summaries = const [];
    _effectSeries = const [];
    _chartEffectSeries = const [];
    _effectSummaries = const [];
    _toleranceStates = const [];
    _activeDdiWarnings = const [];
    _pendingUndo = null;
    if (_ownsDb && _db != null) {
      unawaited(_db!.close());
    }
    _db = null;
    _ownsDb = false;
    _ready = false;
    _bumpPlansRevision();
    notifyListeners();
  }

  /// Rebuilds the active engine drug registry, merged DDI matrix, and
  /// [PackageInsertRepository] from [_presetDrugs], enabled
  /// [_installedLibraries], and [_userCustomDrugs].
  void _rebuildActiveCatalog() {
    for (final d in _engine.getAllDrugs().toList()) {
      _engine.removeDrug(d.drugId);
    }
    _libraryDrugIds.clear();

    // 1. Test-injected preset drugs (always empty in production installs)
    if (_presetDrugs.isNotEmpty) {
      _engine.registerDrugRecords(_presetDrugs);
    }

    // 2. Installed & enabled external drug libraries
    final activeDdiPayloads = <Map<String, dynamic>>[];
    final activeInsertMaps = <Map<String, Map<String, dynamic>>>[];

    for (final lib in _installedLibraries) {
      if (!lib.enabled) continue;
      for (final ds in lib.datasets) {
        if (!lib.isDatasetEnabled(ds.manifest.id)) continue;
        for (final raw in ds.rawDrugs) {
          final res = EnginePersistence.parseUserDrugSafely(raw);
          if (res.record != null) {
            _engine.registerDrugRecord(res.record!);
            _libraryDrugIds.add(res.record!.drugId);
          }
        }
      }
      if (lib.ddiPayloads.isNotEmpty) {
        activeDdiPayloads.addAll(lib.ddiPayloads);
      }
      if (lib.inserts.isNotEmpty) {
        activeInsertMaps.add(lib.inserts);
      }
    }

    // 3. Hand-created single custom drugs (always preserved independently)
    for (final rec in _userCustomDrugs.values) {
      _engine.registerDrugRecord(rec);
    }

    // 4. Rebuild merged DDI config
    if (activeDdiPayloads.isEmpty) {
      _ddiConfig = _presetDdiConfig ?? DdiConfig.empty;
    } else {
      try {
        final journalOnly = <String>{};
        final classesById = <String, Map<String, dynamic>>{};
        final rulesByPair = <String, Map<String, dynamic>>{};
        for (final payload in activeDdiPayloads) {
          journalOnly.addAll(
            (payload['journal_only_classes'] as List? ?? const []).map(
              (v) => v.toString(),
            ),
          );
          for (final rawCls in (payload['classes'] as List? ?? const [])) {
            if (rawCls is Map) {
              final m = Map<String, dynamic>.from(rawCls);
              final id = m['id']?.toString().trim() ?? '';
              if (id.isNotEmpty) classesById[id] = m;
            }
          }
          for (final rawRule in (payload['interactions'] as List? ?? const [])) {
            if (rawRule is Map) {
              final m = Map<String, dynamic>.from(rawRule);
              final a = m['a']?.toString().trim() ?? '';
              final b = m['b']?.toString().trim() ?? '';
              if (a.isNotEmpty && b.isNotEmpty) {
                final pairKey = ([a, b]..sort()).join('::');
                rulesByPair[pairKey] = m;
              }
            }
          }
        }
        final mergedLibDdi = DdiConfig.fromJson({
          'journal_only_classes': journalOnly.toList(),
          'classes': classesById.values.toList(),
          'interactions': rulesByPair.values.toList(),
        }, strict: false);

        if (_presetDdiConfig != null) {
          final mergedClasses = <String, DdiClassInfo>{
            for (final c in _presetDdiConfig!.classes) c.id: c,
            for (final c in mergedLibDdi.classes) c.id: c,
          };
          final mergedRules = <String, DdiInteraction>{
            for (final r in _presetDdiConfig!.interactions)
              ([r.a, r.b]..sort()).join('::'): r,
            for (final r in mergedLibDdi.interactions)
              ([r.a, r.b]..sort()).join('::'): r,
          };
          _ddiConfig = DdiConfig(
            journalOnlyClasses: {
              ..._presetDdiConfig!.journalOnlyClasses,
              ...mergedLibDdi.journalOnlyClasses,
            },
            classes: mergedClasses.values.toList(),
            interactions: mergedRules.values.toList(),
          );
        } else {
          _ddiConfig = mergedLibDdi;
        }
        _ddiLoadError = null;
      } on Object catch (e) {
        appLog('EngineStore._rebuildActiveCatalog DDI merge failed: $e');
        _ddiConfig = _presetDdiConfig ?? DdiConfig.empty;
        _ddiLoadError = e.toString();
      }
    }

    // 5. Synchronize package inserts
    PackageInsertRepository.instance.replaceFromLibraries(activeInsertMaps);
  }

  Future<void> init({
    ValenceDatabase? database,
    SharedPreferences? prefs,
    List<dynamic>? presetDrugs,
    Map<String, dynamic>? ddiConfigJson,
    bool loadBundledAssets = false,
    Set<JournalGroup>? journalGroups,
  }) async {
    if (_ready || _loading) return;
    _loading = true;
    _error = null;
    _ddiLoadError = null;
    try {
      if (database != null) {
        _db = database;
        _ownsDb = false;
      } else if (_db == null) {
        _db = ValenceDatabase.inMemory();
        _ownsDb = true;
      }
      if (prefs != null) {
        await LegacyPrefsMigration.migrateIfNeeded(_db!, prefs);
      } else if (_ownsDb) {
        final sp = await SharedPreferences.getInstance();
        await LegacyPrefsMigration.migrateIfNeeded(_db!, sp);
      }
      final db = _db!;

      // Optional test-only preset drugs & DDI config; production installs start
      // with zero built-in drugs (§10.9).
      _presetDrugs.clear();
      if (presetDrugs != null) {
        for (final raw in presetDrugs) {
          if (raw is DrugRecord) {
            _presetDrugs.add(raw);
          } else if (raw is Map) {
            _presetDrugs.add(
              DrugRecord.fromRawJson(Map<String, dynamic>.from(raw)),
            );
          }
        }
      }
      _presetDdiConfig = null;
      if (ddiConfigJson != null) {
        try {
          _presetDdiConfig = DdiConfig.fromJson(ddiConfigJson, strict: true);
          _ddiLoadError = null;
        } on Object catch (e) {
          _presetDdiConfig = null;
          _ddiConfig = DdiConfig.empty;
          _ddiLoadError = e.toString();
        }
      }

      // 1. Load user profile & lab results from encrypted Drift DB
      final profile = await db.loadUserProfile();
      if (profile != null) {
        if (profile.weightKg >= 10 && profile.weightKg <= 400) {
          _engine.setWeight(profile.weightKg);
        }
        _engine.setCalibrationModel(
          CalibrationModelType.fromId(profile.calibrationModel),
        );
      }
      final labRows = await db.loadLabResults();
      for (final row in labRows) {
        try {
          final parsed = jsonDecode(row.payloadJson);
          if (parsed is Map) {
            _engine.addLabResult(
              LabResult.fromJson(Map<String, dynamic>.from(parsed)),
            );
          }
        } on Object catch (e) {
          appLog('EngineStore.init skipped malformed lab row: $e');
        }
      }

      // 2. Load hand-created custom drugs from encrypted Drift DB
      _userCustomDrugs.clear();
      final customRows = await db.loadCustomDrugs();
      for (final row in customRows) {
        try {
          final parsed = jsonDecode(row.payloadJson);
          final res = EnginePersistence.parseUserDrugSafely(parsed);
          if (res.record != null) {
            _userCustomDrugs[res.record!.drugId] = res.record!;
          }
        } on Object catch (e) {
          appLog('EngineStore.init skipped malformed custom drug: $e');
        }
      }

      // 3. Load installed drug libraries from encrypted Drift DB
      _installedLibraries.clear();
      final libraryRows = await db.loadDrugLibraries();
      for (final row in libraryRows) {
        final lib = InstalledDrugLibrary.fromDbRow(row);
        if (lib != null) {
          _installedLibraries.add(lib);
        }
      }

      // Auto-migrate any legacy DbCustomDrugSets rows into DbDrugLibraries
      final legacySetRows = await db.loadCustomDrugSets();
      if (legacySetRows.isNotEmpty) {
        var migratedAny = false;
        final existingIds = {for (final l in _installedLibraries) l.id};
        for (final row in legacySetRows) {
          try {
            final lib = DrugLibraryLoader.parseBareJsonString(
              filename: '${row.setName}.json',
              content: row.payloadJson,
              sourceKind: DrugLibrarySourceKind.legacySet,
            );
            if (!existingIds.contains(lib.id)) {
              _installedLibraries.add(lib);
              existingIds.add(lib.id);
              migratedAny = true;
            }
          } on Object catch (e) {
            appLog('EngineStore.init skipped malformed legacy set: $e');
          }
        }
        if (migratedAny) {
          await db.replaceAllDrugLibraries([
            for (final lib in _installedLibraries)
              EnginePersistence.toDrugLibraryCompanion(lib),
          ]);
        }
        await db.replaceAllCustomDrugSets(const []);
      }

      // Populate active engine catalog before resolving doses
      _rebuildActiveCatalog();

      // 4. Load doses from encrypted Drift DB
      final doseRows = await db.loadDoses();
      for (final row in doseRows) {
        DoseExtras? extras;
        if (row.extrasJson != null && row.extrasJson!.isNotEmpty) {
          try {
            extras = EnginePersistence.parseDoseExtras(
              jsonDecode(row.extrasJson!),
            );
          } on Object catch (e) {
            appLog('EngineStore.init skipped malformed dose extras: $e');
          }
        }
        _engine.addDose(
          DoseRecord(
            doseId: row.doseId,
            drugId: row.drugId,
            doseAmount: row.doseAmountMg,
            timestamp: row.timestampH,
            route: row.route,
            inputUnit: row.inputUnit,
            extras: extras,
            memberId: row.memberId,
          ),
        );
      }

      // Load pending backup library restores (if any) from encrypted KV (§20.10)
      _pendingLibraryRestores.clear();
      final rawPendingLibs = await db.getKv(
        ValenceDatabase.kvPendingLibraryRestores,
      );
      if (rawPendingLibs != null && rawPendingLibs.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawPendingLibs);
          if (decoded is List) {
            final installedIds = {for (final l in _installedLibraries) l.id};
            for (final item in decoded) {
              final ref = BackupDrugLibraryRef.fromJson(item);
              if (ref != null && !installedIds.contains(ref.id)) {
                _pendingLibraryRestores.add(ref);
              }
            }
          }
        } on Object catch (e) {
          appLog(
            'EngineStore.init skipped malformed pending library restores: $e',
          );
        }
      }

      // Resolve any deferred ancient ester-only legacy dose events without
      // dropping unresolved events while the drug catalog is still empty (§20.10)
      _pendingLegacyDoseEvents.clear();
      final pendingLegacyDoses = await db.getKv(
        LegacyPrefsMigration.kvPendingLegacyDosesJson,
      );
      if (pendingLegacyDoses != null && pendingLegacyDoses.isNotEmpty) {
        final legacyRes = EnginePersistence.ingestDosesJsonReturningDeferred(
          pendingLegacyDoses,
          _engine,
        );
        if (legacyRes.imported > 0) {
          await EnginePersistence.persistSlices(
            database: db,
            engine: _engine,
            plans: _plans,
            userCustomDrugs: _userCustomDrugs.values,
            drugLibraries: _installedLibraries,
            writeQueue: _writeQueue,
            doses: true,
          );
        }
        _pendingLegacyDoseEvents.addAll(legacyRes.deferredEvents);
        if (_pendingLegacyDoseEvents.isEmpty) {
          await db.deleteKv(LegacyPrefsMigration.kvPendingLegacyDosesJson);
        } else {
          await db.setKv(
            LegacyPrefsMigration.kvPendingLegacyDosesJson,
            jsonEncode({'events': _pendingLegacyDoseEvents}),
          );
        }
      }

      // 5. Load plans from encrypted Drift DB
      final planRows = await db.loadPlans();
      final loadedPlans = <Plan>[];
      for (final row in planRows) {
        try {
          final parsed = jsonDecode(row.payloadJson);
          if (parsed is Map) {
            loadedPlans.add(Plan.fromJson(Map<String, dynamic>.from(parsed)));
          }
        } on Object catch (e) {
          appLog('EngineStore.init skipped malformed plan: $e');
        }
      }
      _plans = loadedPlans;
      if (_plans.isNotEmpty) {
        _bumpPlansRevision();
      }

      _ready = true;
      _recompute();
      notifyListeners();
    } on Object catch (e) {
      _error = e.toString();
      notifyListeners();
    } finally {
      _loading = false;
    }
  }

  List<DisplayDose> _buildDisplayDoses() {
    final doses = _engine.getAllDoses();
    final weightKg = _engine.getWeight();
    return doses.map((d) {
      final drug = _engine.getDrug(d.drugId);
      RouteInfo? matchedRoute;
      if (drug != null) {
        for (final r in drug.routes) {
          if (r.route.toLowerCase() == d.route.toLowerCase()) {
            matchedRoute = r;
            break;
          }
        }
      }
      final displayUnit =
          d.inputUnit ?? matchedRoute?.unit ?? drug?.doseUnit ?? 'mg';
      final density = drug?.parameters['density_g_per_ml'] ?? 1.0;
      var displayAmount = mgToDoseUnit(
        d.doseAmount,
        displayUnit,
        densityGPerMl: density,
        weightKg: weightKg,
      );
      if (d.route.toLowerCase() == 'patchapply' &&
          (d.extras?.releaseRateUgDay ?? 0) > 0 &&
          d.doseAmount <= 0) {
        displayAmount = d.extras!.releaseRateUgDay!;
      }

      return DisplayDose(
        doseId: d.doseId,
        drugId: d.drugId,
        doseAmount: d.doseAmount,
        displayAmount: displayAmount,
        displayUnit: displayUnit,
        timestamp: d.timestamp * 3600.0,
        timeH: d.timestamp,
        routeOfAdministration: d.route,
        drugName: (drug?.zhName != null && drug!.zhName!.isNotEmpty)
            ? drug.zhName!
            : (drug?.name ?? d.drugId),
        extras: d.extras,
        memberId: d.memberId,
      );
    }).toList();
  }

  Set<String>? _dirtyGroupSetForDrug(String drugId) {
    final drug = _engine.getDrug(drugId);
    if (drug == null) return null;
    return {resolveDrugGroupId(drug)};
  }

  /// Schedules a coalesced recompute after [delay] (default 150 ms) to keep
  /// burst edits (e.g., weight adjustments or rapid multi-dose tweaks) smooth
  /// on mobile devices.
  void scheduleRecompute({
    Duration delay = EngineStore.defaultDebounce,
    Set<String>? dirtyGroups,
  }) {
    if (dirtyGroups == null || dirtyGroups.isEmpty) {
      _pendingFullRecompute = true;
      _pendingDirtyGroups.clear();
    } else if (!_pendingFullRecompute) {
      _pendingDirtyGroups.addAll(dirtyGroups);
    }
    _recomputeTimer?.cancel();
    _recomputeTimer = Timer(delay, flushPendingRecompute);
  }

  /// Immediately executes any debounced recompute queued via [scheduleRecompute].
  void flushPendingRecompute() {
    _recomputeTimer?.cancel();
    _recomputeTimer = null;
    final full = _pendingFullRecompute;
    final groups = full || _pendingDirtyGroups.isEmpty
        ? null
        : Set<String>.of(_pendingDirtyGroups);
    _pendingFullRecompute = false;
    _pendingDirtyGroups.clear();
    _recompute(dirtyGroups: groups);
    notifyListeners();
  }

  @override
  void dispose() {
    _recomputeTimer?.cancel();
    _recomputeTimer = null;
    _plansRevision.dispose();
    if (_ownsDb && _db != null) {
      unawaited(_db!.close());
      _db = null;
    }
    super.dispose();
  }

  void _recompute({Set<String>? dirtyGroups}) {
    _recomputeTimer?.cancel();
    _recomputeTimer = null;
    _pendingFullRecompute = false;
    _pendingDirtyGroups.clear();

    _revision += 1;
    _allDrugs = _engine.getAllDrugs();
    _doses = _buildDisplayDoses();
    _labResults = _engine.getLabResults();
    _calibModel = _engine.getCalibrationModel();

    final useSelective =
        dirtyGroups != null &&
        dirtyGroups.isNotEmpty &&
        _rawResults.isNotEmpty;

    final List<SimulationOutput> simList;
    final Map<String, CalibrationBand> bands;

    if (useSelective) {
      final updated = _engine.runSimulation(onlyGroupIds: dirtyGroups);
      _lastRecomputedGroupCount = dirtyGroups.length;
      final merged = <String, SimulationOutput>{
        for (final existing in _rawResults)
          if (!dirtyGroups.contains(existing.groupId))
            existing.groupId: existing,
        for (final next in updated) next.groupId: next,
      };
      final sortedIds = merged.keys.toList()..sort();
      simList = [for (final id in sortedIds) merged[id]!];

      bands = <String, CalibrationBand>{};
      for (final s in simList) {
        if (s.drugName.isEmpty || s.timeH.isEmpty) continue;
        if (dirtyGroups.contains(s.groupId)) {
          final b = _engine.getCalibrationBand(s);
          if (b != null) bands[s.drugName] = b;
        } else {
          final cached = _calibrationBands[s.drugName];
          if (cached != null) bands[s.drugName] = cached;
        }
      }
    } else {
      simList = _engine.runSimulation();
      _lastRecomputedGroupCount = simList.length;
      bands = <String, CalibrationBand>{};
      for (final s in simList) {
        if (s.drugName.isEmpty || s.timeH.isEmpty) continue;
        final b = _engine.getCalibrationBand(s);
        if (b != null) bands[s.drugName] = b;
      }
    }

    _rawResults = simList;
    _calibrationBands = bands;

    final nowH = DateTime.now().millisecondsSinceEpoch / 3600000.0;
    _summaries = simList.map((r) {
      var peak = 0.0;
      var peakIdx = 0;
      for (var i = 0; i < r.concentrations.length; i++) {
        final v = r.concentrations[i];
        if (v > peak) {
          peak = v;
          peakIdx = i;
        }
      }
      final peakTimeH = peakIdx < r.timeH.length ? r.timeH[peakIdx] : nowH;
      final current =
          interpolateConcentration(r.timeH, r.concentrations, nowH) ?? 0.0;
      final band = bands[r.drugName];
      double? calibratedPeak;
      double? calibratedCurrent;
      if (band != null && band.calibrated.length == r.timeH.length) {
        var cPeak = 0.0;
        for (final v in band.calibrated) {
          if (v > cPeak) cPeak = v;
        }
        calibratedPeak = cPeak;
        calibratedCurrent = interpolateConcentration(
          r.timeH,
          band.calibrated,
          nowH,
        );
      }

      return SubstanceSummary(
        name: r.drugName,
        zhName: r.zhName,
        groupId: r.groupId,
        unit: r.displayUnit.isNotEmpty ? r.displayUnit : 'mg/L',
        peak: peak,
        peakTimeH: peakTimeH,
        current: current,
        hasCalibration: band != null,
        calibratedCurrent: calibratedCurrent,
        calibratedPeak: calibratedPeak,
      );
    }).toList();

    final rawEffList = simulateEffectSeries(
      _engine.getAllDoses(),
      (id) => _engine.getDrug(id),
      pkResults: simList,
      weightKg: _engine.getWeight(),
    );
    _toleranceStates = computeToleranceStates(
      doses: _engine.getAllDoses(),
      resolveDrug: _engine.getDrug,
      referenceTimeH: nowH,
      pkResults: simList,
      effectSeries: rawEffList,
      weightKg: _engine.getWeight(),
    );
    final effList = applyToleranceToEffectSeries(rawEffList, _toleranceStates);
    final tolById = <String, SubstanceToleranceState>{
      for (final ts in _toleranceStates) ts.drugId: ts,
    };
    _effectSeries = effList;
    _chartEffectSeries = buildTargetEffectChartSeries(
      effList,
      toleranceStates: _toleranceStates,
    );
    _effectSummaries = effList.map((s) {
      final first = s.doses.isNotEmpty ? s.doses.first : null;
      final latest = s.doses.isNotEmpty ? s.doses.last : null;
      EffectDoseEvent? recentDose;
      for (final d in s.doses) {
        if (d.timeH <= nowH) recentDose = d;
      }
      final currentR = tolById[s.drugId]?.interpolateReceptorR(nowH) ?? 1.0;
      final rawCurrentIntensity = s.interpolateIntensity(
        nowH,
        applyTolerance: false,
      );
      final currentIntensity = s.interpolateIntensity(
        nowH,
        applyTolerance: true,
      );
      var peakIntensity = 0.0;
      var rawPeakIntensity = 0.0;
      var peakTimeH = first?.timeH ?? nowH;
      final rawArr = s.rawIntensity.isNotEmpty ? s.rawIntensity : s.intensity;
      for (var i = 0; i < s.intensity.length; i++) {
        if (s.intensity[i] > peakIntensity) {
          peakIntensity = s.intensity[i];
          peakTimeH = s.timeH[i];
        }
        if (i < rawArr.length && rawArr[i] > rawPeakIntensity) {
          rawPeakIntensity = rawArr[i];
        }
      }
      final overTimeH = s.effectiveOverTimeH();
      final phase = s.phaseAt(nowH, applyTolerance: true);
      final curSecOcc = s.secondaryOccupancy.isNotEmpty
          ? s.interpolateSecondaryOccupancy(nowH)
          : null;
      final curOnset = s.clinicalOnset.isNotEmpty
          ? s.interpolateClinicalOnset(nowH)
          : null;

      return EffectSummary(
        drugId: s.drugId,
        name: s.name,
        zhName: s.zhName,
        hasExactDuration: s.hasExactDuration,
        doseCount: s.doses.length,
        currentIntensity: currentIntensity,
        peakIntensity: peakIntensity,
        peakTimeH: peakTimeH,
        overTimeH: overTimeH,
        phase: phase,
        latestRoute: recentDose?.route ?? latest?.route ?? 'oral',
        currentReceptorR: currentR,
        rawCurrentIntensity: rawCurrentIntensity,
        rawPeakIntensity: rawPeakIntensity,
        pdMode: s.pdMode,
        targetGroup: s.targetGroup,
        therapeuticLow: s.therapeuticLow,
        therapeuticHigh: s.therapeuticHigh,
        cautionLevel: s.cautionLevel,
        currentSecondaryOccupancy: curSecOcc,
        currentClinicalOnset: curOnset,
      );
    }).toList();

    _activeDdiWarnings = evaluateActiveInteractions(
      _engine.getAllDoses(),
      _engine.getDrug,
      config: _ddiConfig,
      nowH: nowH,
      weightKg: _engine.getWeight(),
    );
  }

  void refreshActiveDdiWarnings({double? nowH, bool notify = true}) {
    final next = evaluateActiveInteractions(
      _engine.getAllDoses(),
      _engine.getDrug,
      config: _ddiConfig,
      nowH: nowH,
      weightKg: _engine.getWeight(),
    );
    var changed = next.length != _activeDdiWarnings.length;
    if (!changed) {
      for (var i = 0; i < next.length; i++) {
        if (next[i].id != _activeDdiWarnings[i].id ||
            next[i].severity != _activeDdiWarnings[i].severity ||
            next[i].participants.length !=
                _activeDdiWarnings[i].participants.length ||
            next[i].zhCnSummary != _activeDdiWarnings[i].zhCnSummary) {
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      _activeDdiWarnings = next;
      if (notify) {
        notifyListeners();
      }
    }
  }

  void refreshSimulation() {
    _recompute();
    notifyListeners();
  }

  void _notify() => notifyListeners();
}
