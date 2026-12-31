part of 'engine_store.dart';

mixin _EngineStoreMutationsMixin on _EngineStoreBase {
  /// Snapshot written to a user-selected sync folder, matching the original
  /// browser build's `data/` layout.
  /// Flushes pending state, including an attached external sync folder.
  Future<void> flush() => _persistAll();

  Map<String, String> exportFolderFiles() =>
      EnginePersistence.exportFolderFiles(
        engine: _engine,
        plans: _plans,
        userCustomDrugs: _userCustomDrugs.values,
        feelingsJson: feelingsJsonProvider?.call(),
      );

  /// Synchronizes attached external sync folder (including plans & feelings)
  /// through the same serialized write queue as core slice persistence.
  Future<void> syncFolderOnly() => _persistSlices(syncFolder: true);

  Future<void> _persistUser() => _persistSlices(user: true);

  /// No-op compatibility shim retained after removing bundled drug assets (§10.9).
  Future<bool> ensureJournalGroupLoaded(JournalGroup group) =>
      Future<bool>.value(true);

  /// No-op compatibility shim retained after removing bundled drug assets (§10.9).
  void finishDeferredJournalPreload() {
    _recompute();
    _notify();
  }

  /// Fetches and installs (or updates) a standardized drug library from a
  /// GitHub repository URL, direct manifest JSON URL, or direct `.zip` URL.
  Future<InstalledDrugLibrary> installLibraryFromUrl(
    String rawUrl, {
    http.Client? client,
  }) async {
    final loaded = await DrugLibraryLoader.loadFromUrl(rawUrl, client: client);
    return installLibrary(loaded);
  }

  /// Parses and installs (or updates) a drug library from a locally selected
  /// `.zip` archive or `.json` file.
  Future<InstalledDrugLibrary> installLibraryFromBytes(
    String filename,
    Uint8List bytes,
  ) async {
    final loaded = DrugLibraryLoader.parseFromBytes(filename, bytes);
    return installLibrary(loaded);
  }

  String? _normalizeSourceUrlKey(String? url) {
    if (url == null) return null;
    final trimmed = url.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
    return trimmed.isEmpty ? null : trimmed;
  }

  String _pendingEventDedupKey(Map<String, dynamic> ev) {
    final id = ev['id']?.toString().trim() ?? '';
    if (id.isNotEmpty) return 'id:$id';
    return 'sig:${ev['ester']}|${ev['timeH']}|${ev['doseMG']}|${ev['route']}';
  }

  bool _mergePendingLegacyDoseEvents(Iterable<Map<String, dynamic>> incoming) {
    final existingKeys = {
      for (final ev in _pendingLegacyDoseEvents) _pendingEventDedupKey(ev),
    };
    var added = false;
    for (final raw in incoming) {
      final copy = Map<String, dynamic>.from(raw);
      final key = _pendingEventDedupKey(copy);
      if (existingKeys.add(key)) {
        _pendingLegacyDoseEvents.add(copy);
        added = true;
      }
    }
    return added;
  }

  int _tryResolvePendingLegacyDosesInMemory() {
    if (_pendingLegacyDoseEvents.isEmpty) return 0;
    final snapshot = List<Map<String, dynamic>>.of(_pendingLegacyDoseEvents);
    final res = EnginePersistence.ingestDoseEventsSafely(snapshot, _engine);
    if (res.imported == 0 && res.deferredEvents.length == snapshot.length) {
      return 0;
    }
    _pendingLegacyDoseEvents
      ..clear()
      ..addAll(res.deferredEvents);
    return res.imported;
  }

  Future<void> _persistPendingRecoveryKv() {
    final db = _db;
    if (db == null || db.isClosed) return Future<void>.value();
    final pendingLibsJson = _pendingLibraryRestores.isEmpty
        ? null
        : jsonEncode([for (final r in _pendingLibraryRestores) r.toJson()]);
    final pendingDosesJson = _pendingLegacyDoseEvents.isEmpty
        ? null
        : jsonEncode({'events': _pendingLegacyDoseEvents});
    return _writeQueue.enqueue(() async {
      if (db.isClosed) return;
      try {
        if (pendingLibsJson == null) {
          await db.deleteKv(ValenceDatabase.kvPendingLibraryRestores);
        } else {
          await db.setKv(
            ValenceDatabase.kvPendingLibraryRestores,
            pendingLibsJson,
          );
        }
        if (pendingDosesJson == null) {
          await db.deleteKv(LegacyPrefsMigration.kvPendingLegacyDosesJson);
        } else {
          await db.setKv(
            LegacyPrefsMigration.kvPendingLegacyDosesJson,
            pendingDosesJson,
          );
        }
      } on Object catch (e) {
        if (db.isClosed) return;
        appLog('EngineStore._persistPendingRecoveryKv failed: $e');
        onPersistenceError?.call('persistPendingRecoveryKv', e);
      }
    });
  }

  /// Imports the optional `drugLibraries` backup slice (§20.10).
  ///
  /// Matching already-installed libraries receive their backed-up enabled
  /// flags and dataset selections; libraries not yet installed are queued in
  /// [pendingLibraryRestores] for one-click URL restore or local re-import.
  Future<int> importBackupLibraryRefs(List<dynamic> rawList) async {
    var librariesModified = false;
    var pendingModified = false;
    var pendingQueued = 0;

    for (final raw in rawList) {
      final ref = BackupDrugLibraryRef.fromJson(raw);
      if (ref == null) continue;
      final installedIdx = _installedLibraries.indexWhere(
        (l) => l.id == ref.id,
      );
      if (installedIdx >= 0) {
        final existing = _installedLibraries[installedIdx];
        final validIds = {for (final ds in existing.datasets) ds.manifest.id};
        final nextEnabledIds = ref.enabledDatasetIds
            .where(validIds.contains)
            .toSet();
        _installedLibraries[installedIdx] = existing.copyWith(
          enabled: ref.enabled,
          enabledDatasetIds: nextEnabledIds.isNotEmpty
              ? Set.unmodifiable(nextEnabledIds)
              : existing.enabledDatasetIds,
          updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        librariesModified = true;
        final beforePending = _pendingLibraryRestores.length;
        _pendingLibraryRestores.removeWhere((p) => p.id == ref.id);
        if (_pendingLibraryRestores.length != beforePending) {
          pendingModified = true;
        }
      } else {
        final pendingIdx = _pendingLibraryRestores.indexWhere(
          (p) => p.id == ref.id,
        );
        if (pendingIdx >= 0) {
          _pendingLibraryRestores[pendingIdx] = ref;
        } else {
          _pendingLibraryRestores.add(ref);
        }
        pendingModified = true;
        pendingQueued++;
      }
    }

    if (librariesModified) {
      _rebuildActiveCatalog();
      final resolvedDoses = _tryResolvePendingLegacyDosesInMemory();
      _recompute();
      _notify();
      await _persistSlices(
        drugLibraries: true,
        doses: resolvedDoses > 0,
        syncFolder: resolvedDoses > 0,
      );
      await _persistPendingRecoveryKv();
    } else if (pendingModified) {
      _notify();
      await _persistPendingRecoveryKv();
    }
    return pendingQueued;
  }

  /// Restores a queued URL-backed library from [pendingLibraryRestores],
  /// preserving the backed-up dataset toggles and auto-resolving any deferred
  /// legacy `ester`-only doses (§20.10).
  Future<InstalledDrugLibrary> restorePendingLibrary(
    String libraryId, {
    http.Client? client,
  }) async {
    final idx = _pendingLibraryRestores.indexWhere((r) => r.id == libraryId);
    if (idx < 0) {
      throw StateError('Pending drug library "$libraryId" not found');
    }
    final ref = _pendingLibraryRestores[idx];
    if (!ref.canRestoreFromUrl) {
      throw StateError(
        'Pending drug library "${ref.name}" has no remote URL; import locally',
      );
    }
    return installLibraryFromUrl(ref.sourceUrl!, client: client);
  }

  /// Dismisses a pending backup library restore prompt without affecting user
  /// doses.
  Future<void> dismissPendingLibraryRestore(String libraryId) async {
    final before = _pendingLibraryRestores.length;
    _pendingLibraryRestores.removeWhere((r) => r.id == libraryId);
    if (_pendingLibraryRestores.length == before) return;
    _notify();
    await _persistPendingRecoveryKv();
  }

  /// Installs or overwrites an [InstalledDrugLibrary] by its `id`, rebuilds
  /// the active engine catalog (drugs, DDI, package inserts), auto-resolves
  /// any deferred legacy doses, and persists to the encrypted Drift database.
  Future<InstalledDrugLibrary> installLibrary(
    InstalledDrugLibrary library,
  ) async {
    final normalizedLibUrl = _normalizeSourceUrlKey(library.sourceUrl);
    BackupDrugLibraryRef? matchedPending;
    for (final p in _pendingLibraryRestores) {
      if (p.id == library.id ||
          (normalizedLibUrl != null &&
              _normalizeSourceUrlKey(p.sourceUrl) == normalizedLibUrl)) {
        matchedPending = p;
        break;
      }
    }

    final idx = _installedLibraries.indexWhere((l) => l.id == library.id);
    late final InstalledDrugLibrary saved;
    if (idx >= 0) {
      final existing = _installedLibraries[idx];
      final validNewDatasetIds = {
        for (final ds in library.datasets) ds.manifest.id,
      };
      final preservedEnabled = existing.enabledDatasetIds
          .where(validNewDatasetIds.contains)
          .toSet();
      // Enable any brand-new default-enabled datasets added in the update
      final existingDatasetIds = {
        for (final ds in existing.datasets) ds.manifest.id,
      };
      for (final ds in library.datasets) {
        if (!existingDatasetIds.contains(ds.manifest.id) &&
            ds.manifest.defaultEnabled) {
          preservedEnabled.add(ds.manifest.id);
        }
      }
      saved = library.copyWith(
        enabled: existing.enabled,
        enabledDatasetIds: preservedEnabled.isNotEmpty
            ? Set.unmodifiable(preservedEnabled)
            : library.enabledDatasetIds,
        installedAtMs: existing.installedAtMs,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      _installedLibraries[idx] = saved;
    } else if (matchedPending != null) {
      final validDatasetIds = {
        for (final ds in library.datasets) ds.manifest.id,
      };
      final restoredEnabledIds = matchedPending.enabledDatasetIds
          .where(validDatasetIds.contains)
          .toSet();
      saved = library.copyWith(
        enabled: matchedPending.enabled,
        enabledDatasetIds: restoredEnabledIds.isNotEmpty
            ? Set.unmodifiable(restoredEnabledIds)
            : library.enabledDatasetIds,
      );
      _installedLibraries.add(saved);
    } else {
      saved = library;
      _installedLibraries.add(saved);
    }

    var pendingChanged = false;
    if (matchedPending != null) {
      final before = _pendingLibraryRestores.length;
      _pendingLibraryRestores.removeWhere(
        (p) =>
            p.id == library.id ||
            p.id == matchedPending!.id ||
            (normalizedLibUrl != null &&
                _normalizeSourceUrlKey(p.sourceUrl) == normalizedLibUrl),
      );
      pendingChanged = _pendingLibraryRestores.length != before;
    }

    _rebuildActiveCatalog();
    final resolvedDoses = _tryResolvePendingLegacyDosesInMemory();
    _recompute();
    _notify();
    await _persistSlices(
      drugLibraries: true,
      doses: resolvedDoses > 0,
      syncFolder: resolvedDoses > 0,
    );
    if (pendingChanged || resolvedDoses > 0) {
      await _persistPendingRecoveryKv();
    }
    return saved;
  }

  /// Re-fetches an installed URL-backed library from its stored `sourceUrl`.
  Future<InstalledDrugLibrary> updateLibrary(
    String libraryId, {
    http.Client? client,
  }) async {
    final idx = _installedLibraries.indexWhere((l) => l.id == libraryId);
    if (idx < 0) {
      throw StateError('Drug library "$libraryId" is not installed');
    }
    final existing = _installedLibraries[idx];
    final url = existing.sourceUrl;
    if (url == null || url.trim().isEmpty) {
      throw StateError('Drug library "${existing.name}" has no remote URL');
    }
    final fresh = await DrugLibraryLoader.loadFromUrl(url, client: client);
    return installLibrary(fresh);
  }

  /// Enables or disables an entire installed drug library.
  Future<void> setLibraryEnabled(String libraryId, bool enabled) async {
    final idx = _installedLibraries.indexWhere((l) => l.id == libraryId);
    if (idx < 0) return;
    if (_installedLibraries[idx].enabled == enabled) return;
    _installedLibraries[idx] = _installedLibraries[idx].copyWith(
      enabled: enabled,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _rebuildActiveCatalog();
    final resolvedDoses = _tryResolvePendingLegacyDosesInMemory();
    _recompute();
    _notify();
    await _persistSlices(
      drugLibraries: true,
      doses: resolvedDoses > 0,
      syncFolder: resolvedDoses > 0,
    );
    if (resolvedDoses > 0) {
      await _persistPendingRecoveryKv();
    }
  }

  /// Enables or disables a specific dataset inside an installed drug library.
  Future<void> setLibraryDatasetEnabled(
    String libraryId,
    String datasetId,
    bool enabled,
  ) async {
    final idx = _installedLibraries.indexWhere((l) => l.id == libraryId);
    if (idx < 0) return;
    final lib = _installedLibraries[idx];
    final next = Set<String>.of(lib.enabledDatasetIds);
    final changed = enabled ? next.add(datasetId) : next.remove(datasetId);
    if (!changed) return;
    _installedLibraries[idx] = lib.copyWith(
      enabledDatasetIds: Set.unmodifiable(next),
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _rebuildActiveCatalog();
    final resolvedDoses = _tryResolvePendingLegacyDosesInMemory();
    _recompute();
    _notify();
    await _persistSlices(
      drugLibraries: true,
      doses: resolvedDoses > 0,
      syncFolder: resolvedDoses > 0,
    );
    if (resolvedDoses > 0) {
      await _persistPendingRecoveryKv();
    }
  }

  /// Permanently removes an installed drug library without deleting user doses.
  Future<void> deleteLibrary(String libraryId, {bool notify = true}) async {
    final before = _installedLibraries.length;
    _installedLibraries.removeWhere((l) => l.id == libraryId);
    if (_installedLibraries.length == before) return;
    _rebuildActiveCatalog();
    if (notify) {
      _recompute();
      _notify();
      await _persistSlices(drugLibraries: true);
    }
  }

  /// Legacy compatibility helper importing a flat JSON array as a custom drug
  /// library (preserving the `custom_set_<slug>_` ID namespace for existing callers).
  Future<int> importCustomDrugSet(String name, String text) async {
    final decoded = jsonDecode(text);
    final rawList = decoded is Map && decoded['drugs'] is List
        ? decoded['drugs'] as List
        : decoded is List
        ? decoded
        : null;
    if (rawList == null) {
      throw const FormatException('Expected a JSON array of drugs');
    }
    final drugs = rawList
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .where((raw) => raw['drug_id'] != null && raw['name'] != null)
        .toList();
    if (drugs.isEmpty) {
      throw const FormatException('No valid drugs found');
    }
    final setKey = name.trim().isEmpty ? 'Custom set' : name.trim();
    final slug = setKey
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final prepared = <Map<String, dynamic>>[];
    for (final raw in drugs) {
      final copy = Map<String, dynamic>.from(raw);
      final rawId = copy['drug_id'].toString();
      copy['drug_id'] =
          'custom_set_${slug.isEmpty ? 'import' : slug}_${rawId.replaceFirst(RegExp(r'^(journal|custom)_'), '')}';
      final res = EnginePersistence.parseUserDrugSafely(copy);
      if (res.record != null) {
        prepared.add(res.record!.toRawJson());
      }
    }
    if (prepared.isEmpty) {
      throw const FormatException('No valid drugs found');
    }
    final dsManifest = DrugLibraryDatasetManifest(
      id: 'default',
      name: setKey,
      path: '$setKey.json',
      kind: 'custom',
      defaultEnabled: true,
    );
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final lib = InstalledDrugLibrary(
      manifest: DrugLibraryManifest(
        schemaVersion: 1,
        id: 'legacy-set-${slug.isEmpty ? 'import' : slug}',
        name: setKey,
        version: '1.0.0',
        datasets: [dsManifest],
      ),
      sourceKind: DrugLibrarySourceKind.legacySet,
      enabled: true,
      enabledDatasetIds: const {'default'},
      datasets: [
        LoadedDrugLibraryDataset(
          manifest: dsManifest,
          rawDrugs: List.unmodifiable(prepared),
        ),
      ],
      installedAtMs: nowMs,
      updatedAtMs: nowMs,
    );
    await installLibrary(lib);
    return prepared.length;
  }

  /// Legacy compatibility helper removing a library matching [name] or `id`.
  Future<void> deleteCustomDrugSet(String name, {bool notify = true}) async {
    final idx = _installedLibraries.indexWhere(
      (l) => l.name == name || l.id == name,
    );
    if (idx < 0) return;
    await deleteLibrary(_installedLibraries[idx].id, notify: notify);
  }

  Future<void> _persistSlices({
    bool user = false,
    bool doses = false,
    bool customDrugs = false,
    bool drugLibraries = false,
    bool plans = false,
    bool syncFolder = false,
  }) async {
    await EnginePersistence.persistSlices(
      database: _db,
      engine: _engine,
      plans: _plans,
      userCustomDrugs: _userCustomDrugs.values,
      drugLibraries: _installedLibraries,
      writeQueue: _writeQueue,
      feelingsJsonProvider: feelingsJsonProvider,
      user: user,
      doses: doses,
      customDrugs: customDrugs,
      drugLibrariesFlag: drugLibraries,
      plansFlag: plans,
      syncFolder: syncFolder,
      onError: onPersistenceError,
    );
  }

  Future<void> _persistAll() => _persistSlices(
    user: true,
    doses: true,
    customDrugs: true,
    drugLibraries: true,
    plans: true,
    syncFolder: true,
  );

  Future<void> setWeight(double kg, {bool debounce = false}) async {
    _engine.setWeight(kg);
    if (debounce) {
      scheduleRecompute();
    } else {
      _recompute();
      _notify();
    }
    await _persistSlices(user: true, syncFolder: true);
  }

  Future<void> setPhysiology(
    UserPhysiology physiology, {
    bool debounce = false,
  }) async {
    _engine.setPhysiology(physiology);
    if (debounce) {
      scheduleRecompute();
    } else {
      _recompute();
      _notify();
    }
    await _persistSlices(user: true, syncFolder: true);
  }

  Future<DrugRecord> addDrug(Map<String, dynamic> rawDrug) async {
    final rec = _engine.registerDrug(rawDrug);
    _userCustomDrugs[rec.drugId] = rec;
    _captureEstimatedPk(rec.drugId, rawDrug);
    final resolvedDoses = _tryResolvePendingLegacyDosesInMemory();
    _recompute(
      dirtyGroups: resolvedDoses > 0 ? null : {resolveDrugGroupId(rec)},
    );
    _notify();
    unawaited(
      _persistSlices(
        customDrugs: true,
        doses: resolvedDoses > 0,
        syncFolder: true,
      ),
    );
    if (resolvedDoses > 0) {
      unawaited(_persistPendingRecoveryKv());
    }
    return rec;
  }

  Future<void> deleteDrug(String drugId) async {
    final prevGroup = _dirtyGroupSetForDrug(drugId);
    _userCustomDrugs.remove(drugId);
    _estimatedPkByDrugId.remove(drugId);
    _engine.removeDrug(drugId);
    _recompute(dirtyGroups: prevGroup);
    _notify();
    unawaited(_persistSlices(customDrugs: true, syncFolder: true));
  }

  Future<void> addDose(DoseRecord dose) async {
    _engine.addDose(dose);
    _recompute(dirtyGroups: _dirtyGroupSetForDrug(dose.drugId));
    _notify();
    onDoseAdded?.call(dose);
    unawaited(_persistSlices(doses: true, syncFolder: true));
  }

  Future<void> addDosesBatch(List<DoseRecord> list) async {
    if (list.isEmpty) return;
    final dirty = <String>{};
    var unknownDrug = false;
    for (final d in list) {
      _engine.addDose(d);
      final g = _dirtyGroupSetForDrug(d.drugId);
      if (g == null) {
        unknownDrug = true;
      } else {
        dirty.addAll(g);
      }
    }
    _recompute(dirtyGroups: unknownDrug ? null : dirty);
    _notify();
    for (final d in list) {
      onDoseAdded?.call(d);
    }
    unawaited(_persistSlices(doses: true, syncFolder: true));
  }

  Future<void> updateDose(DoseRecord dose) async {
    final dirty = <String>{};
    for (final prev in _doses) {
      if (prev.doseId == dose.doseId) {
        final pg = _dirtyGroupSetForDrug(prev.drugId);
        if (pg != null) dirty.addAll(pg);
        break;
      }
    }
    final ng = _dirtyGroupSetForDrug(dose.drugId);
    if (ng != null) dirty.addAll(ng);
    _engine.updateDose(dose);
    _recompute(dirtyGroups: dirty.isEmpty ? null : dirty);
    _notify();
    unawaited(_persistSlices(doses: true, syncFolder: true));
  }

  Future<void> removeDose(String doseId) async {
    Set<String>? dirty;
    DoseRecord? removedRaw;
    for (final raw in _engine.getAllDoses()) {
      if (raw.doseId == doseId) {
        removedRaw = raw;
        break;
      }
    }
    String removedLabel = doseId;
    for (final prev in _doses) {
      if (prev.doseId == doseId) {
        dirty = _dirtyGroupSetForDrug(prev.drugId);
        removedLabel = prev.drugName;
        break;
      }
    }
    if (removedRaw != null) {
      _recordPendingUndo(
        EngineUndoEntry(
          kind: EngineUndoKind.dose,
          label: removedLabel,
          deletedAt: DateTime.now(),
          dose: removedRaw,
        ),
      );
    }
    _engine.removeDose(doseId);
    _recompute(dirtyGroups: dirty);
    _notify();
    unawaited(_persistSlices(doses: true, syncFolder: true));
  }

  Future<int> clearAllDoses() async {
    final count = _doses.length + _pendingLegacyDoseEvents.length;
    final hadPending = _pendingLegacyDoseEvents.isNotEmpty;
    _engine.clearDoses();
    _pendingLegacyDoseEvents.clear();
    _recompute();
    _notify();
    await _persistSlices(doses: true, syncFolder: true);
    if (hadPending) {
      await _persistPendingRecoveryKv();
    }
    return count;
  }

  Future<void> setCalibrationModel(CalibrationModelType model) async {
    if (_calibModel == model) return;
    _engine.setCalibrationModel(model);
    _recompute();
    _notify();
    unawaited(_persistUser());
  }

  Future<void> addLabResult(LabResult lab) async {
    _engine.addLabResult(lab);
    final dirty = lab.groupId.trim().isNotEmpty ? {lab.groupId.trim()} : null;
    _recompute(dirtyGroups: dirty);
    _notify();
    unawaited(_persistUser());
  }

  Future<void> removeLabResult(String id) async {
    Set<String>? dirty;
    LabResult? removed;
    for (final l in _labResults) {
      if (l.id == id) {
        removed = l;
        if (l.groupId.trim().isNotEmpty) {
          dirty = {l.groupId.trim()};
        }
        break;
      }
    }
    if (removed != null) {
      _recordPendingUndo(
        EngineUndoEntry(
          kind: EngineUndoKind.labResult,
          label: '${removed.concValue} ${removed.unit}',
          deletedAt: DateTime.now(),
          labResult: removed,
        ),
      );
    }
    _engine.removeLabResult(id);
    _recompute(dirtyGroups: dirty);
    _notify();
    unawaited(_persistSlices(user: true, syncFolder: true));
  }

  Future<void> clearLabResults() async {
    _engine.clearLabResults();
    _recompute();
    _notify();
    unawaited(_persistUser());
  }

  Future<void> savePlan(Plan plan) async {
    final idx = _plans.indexWhere((p) => p.id == plan.id);
    if (idx >= 0) {
      final next = [..._plans];
      next[idx] = plan;
      _plans = next;
    } else {
      _plans = [plan, ..._plans];
    }
    _bumpPlansRevision();
    _notify();
    await _persistSlices(plans: true, syncFolder: true);
  }

  Future<void> deletePlan(String planId) async {
    final idx = _plans.indexWhere((p) => p.id == planId);
    if (idx < 0) return;
    final removed = _plans[idx];
    _recordPendingUndo(
      EngineUndoEntry(
        kind: EngineUndoKind.plan,
        label: removed.name.isNotEmpty ? removed.name : removed.drugName,
        deletedAt: DateTime.now(),
        plan: removed,
        planIndex: idx,
      ),
    );
    _plans = [..._plans]..removeAt(idx);
    _bumpPlansRevision();
    _notify();
    await _persistSlices(plans: true, syncFolder: true);
  }

  /// Restores the most recently deleted dose, lab result, or medication plan
  /// if still inside the undo window.
  Future<EngineUndoEntry?> undoLastDelete() async {
    final entry = pendingUndo;
    if (entry == null) return null;
    clearPendingUndo();
    switch (entry.kind) {
      case EngineUndoKind.dose:
        final dose = entry.dose;
        if (dose == null) return null;
        _engine.addDose(dose);
        _recompute(dirtyGroups: _dirtyGroupSetForDrug(dose.drugId));
        _notify();
        unawaited(_persistSlices(doses: true, syncFolder: true));
        return entry;
      case EngineUndoKind.labResult:
        final lab = entry.labResult;
        if (lab == null) return null;
        _engine.addLabResult(lab);
        final dirty = lab.groupId.trim().isNotEmpty
            ? {lab.groupId.trim()}
            : null;
        _recompute(dirtyGroups: dirty);
        _notify();
        unawaited(_persistSlices(user: true, syncFolder: true));
        return entry;
      case EngineUndoKind.plan:
        final plan = entry.plan;
        if (plan == null) return null;
        final next = [..._plans];
        final insertAt = (entry.planIndex ?? 0).clamp(0, next.length);
        next.insert(insertAt, plan);
        _plans = next;
        _bumpPlansRevision();
        _notify();
        await _persistSlices(plans: true, syncFolder: true);
        return entry;
    }
  }

  Future<int> applyPlan(
    String planId, {
    PlanScheduleSlot? slot,
    double? startTimeMs,
  }) async {
    Plan? plan;
    for (final p in _plans) {
      if (p.id == planId) {
        plan = p;
        break;
      }
    }
    if (plan == null || !plan.isConfigured) return 0;

    final now = startTimeMs != null
        ? DateTime.fromMillisecondsSinceEpoch(startTimeMs.round())
        : DateTime.now();
    final targetSlot = slot ?? plan.nearestSlotForTime(now);
    if (targetSlot == null) return 0;
    final slotRoute = plan.routeForSlot(targetSlot);
    final isPatchRemove = slotRoute.toLowerCase() == 'patchremove';
    if (!isPatchRemove && targetSlot.doseAmount <= 0) return 0;

    final startH =
        (startTimeMs ?? DateTime.now().millisecondsSinceEpoch.toDouble()) /
        3600000.0;
    final weightKg = _engine.getWeight();
    final drug = _engine.getDrug(plan.drugId);
    final density = drug?.parameters['density_g_per_ml'] ?? 1.0;
    final slotUnit = plan.doseUnitForSlot(targetSlot);
    final unit = slotUnit.isNotEmpty ? slotUnit : 'mg';
    final amountMg = isPatchRemove
        ? 0.0
        : doseToMg(
            targetSlot.doseAmount,
            unit,
            densityGPerMl: density,
            weightKg: weightKg,
          );

    await addDose(
      DoseRecord(
        doseId: generateUuid(),
        drugId: plan.drugId,
        doseAmount: amountMg,
        timestamp: startH,
        route: slotRoute,
        inputUnit: unit,
      ),
    );
    return 1;
  }

  String exportAllDataJson({Map<String, dynamic>? extraSections}) =>
      const JsonEncoder.withIndent('  ').convert(
        EnginePersistence.buildExportPayload(
          engine: _engine,
          plans: _plans,
          includeExtras: true,
          userCustomDrugs: _userCustomDrugs.values,
          extraSections: extraSections,
        ),
      );

  /// Offloads pretty-printed JSON serialization to a background isolate on
  /// native platforms to avoid jank on large backup exports.
  Future<String> exportAllDataJsonAsync({
    Map<String, dynamic>? extraSections,
  }) => encodePrettyJsonOffMain(
    EnginePersistence.buildExportPayload(
      engine: _engine,
      plans: _plans,
      includeExtras: true,
      userCustomDrugs: _userCustomDrugs.values,
      extraSections: extraSections,
    ),
  );

  Future<BackupImportReport> importAllDataJson(String jsonStr) async {
    final decoded = await decodeJsonOffMain(jsonStr);
    if (decoded is! Map) {
      throw const FormatException('Invalid JSON backup format');
    }
    return importDecodedBackupMap(Map<String, dynamic>.from(decoded));
  }

  Future<BackupImportReport> importDecodedBackupMap(
    Map<String, dynamic> rawMap,
  ) async {
    final validated = EnginePersistence.validateAndMigrateBackup(rawMap);
    final data = validated.data;
    final warnings = <String>[];

    // Trust boundary: user/historical custom drugs are parsed leniently with
    // per-entry isolation so a malformed drug NEVER aborts dose history import.
    var drugsImported = 0;
    var repairedDrugs = 0;
    var skippedDrugs = 0;
    if (data['customDrugs'] is List) {
      for (final raw in data['customDrugs'] as List) {
        final res = EnginePersistence.parseUserDrugSafely(raw);
        if (res.record != null) {
          _userCustomDrugs[res.record!.drugId] = res.record!;
          _captureEstimatedPk(res.record!.drugId, raw);
          _engine.registerDrugRecord(res.record!);
          drugsImported++;
          if (res.repaired) repairedDrugs++;
        } else {
          skippedDrugs++;
        }
        if (res.warning != null) warnings.add(res.warning!);
      }
    }

    var dosesImported = 0;
    var skippedDoses = 0;
    var deferredDoses = 0;
    var pendingRecoveryDirty = false;
    if (drugsImported > 0) {
      final resolvedPrev = _tryResolvePendingLegacyDosesInMemory();
      if (resolvedPrev > 0) {
        pendingRecoveryDirty = true;
      }
    }
    if (data['events'] is List) {
      final doseRes = EnginePersistence.ingestDoseEventsSafely(
        data['events'] as List,
        _engine,
      );
      dosesImported = doseRes.imported;
      skippedDoses = doseRes.skipped;
      deferredDoses = doseRes.deferredEvents.length;
      if (doseRes.deferredEvents.isNotEmpty) {
        _mergePendingLegacyDoseEvents(doseRes.deferredEvents);
        pendingRecoveryDirty = true;
      }
      warnings.addAll(doseRes.warnings);
    }

    final userSlice = ValenceUserData.fromJson(
      {
        if (data['weight'] != null) 'weight_kg': data['weight'],
        if (data['physiology'] is Map) 'physiology': data['physiology'],
        if (data['calibration'] != null) 'calibration': data['calibration'],
      },
      fallbackWeightKg: _engine.getWeight(),
      fallbackPhysiology: _engine.getPhysiology(),
      fallbackModel: _engine.getCalibrationModel(),
    );
    if (data['physiology'] is Map) {
      _engine.setPhysiology(userSlice.physiology);
    } else if (data['weight'] != null && userSlice.weightKg > 0) {
      _engine.setWeight(userSlice.weightKg);
    }
    var labsImported = 0;
    if (data['calibration'] is Map || data['calibration'] is String) {
      _engine.setCalibrationModel(userSlice.calibrationModel);
      for (final lab in userSlice.labResults) {
        _engine.addLabResult(lab);
        labsImported++;
      }
    }

    if (data['plans'] is List && (data['plans'] as List).isNotEmpty) {
      final merged = <String, Plan>{for (final p in _plans) p.id: p};
      for (final rawPlan in data['plans'] as List) {
        if (rawPlan is! Map) continue;
        try {
          final p = Plan.fromJson(Map<String, dynamic>.from(rawPlan));
          if (p.id.isNotEmpty) merged[p.id] = p;
        } on Object catch (e) {
          warnings.add('Skipped invalid plan entry: $e');
        }
      }
      _plans = merged.values.toList();
      _bumpPlansRevision();
    }

    _recompute();
    _notify();
    await _persistAll();
    if (pendingRecoveryDirty) {
      await _persistPendingRecoveryKv();
    }
    return BackupImportReport(
      doses: dosesImported,
      drugs: drugsImported,
      labs: labsImported,
      repairedDrugs: repairedDrugs,
      skippedDrugs: skippedDrugs,
      skippedDoses: skippedDoses,
      deferredDoses: deferredDoses,
      sourceVersion: validated.sourceVersion,
      warnings: List.unmodifiable(warnings),
    );
  }
}
