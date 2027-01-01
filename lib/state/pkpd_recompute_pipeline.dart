import '../engine/index.dart';

class SubstanceSummary {
  const SubstanceSummary({
    required this.name,
    this.zhName,
    required this.groupId,
    required this.unit,
    this.molecularWeight,
    required this.peak,
    required this.peakTimeH,
    required this.current,
    required this.hasCalibration,
    this.calibratedCurrent,
    this.calibratedPeak,
  });

  final String name;
  final String? zhName;
  final String groupId;
  final String unit;
  final double? molecularWeight;
  final double peak;
  final double peakTimeH;
  final double current;
  final bool hasCalibration;
  final double? calibratedCurrent;
  final double? calibratedPeak;
}

class EffectSummary {
  const EffectSummary({
    required this.drugId,
    required this.name,
    this.zhName,
    required this.hasExactDuration,
    required this.doseCount,
    required this.currentIntensity,
    required this.peakIntensity,
    required this.peakTimeH,
    required this.overTimeH,
    required this.phase,
    required this.latestRoute,
    this.currentReceptorR = 1.0,
    this.rawCurrentIntensity,
    this.rawPeakIntensity,
    this.pdMode = PdMode.acuteTolerance,
    this.targetGroup = PdTargetGroup.individual,
    this.therapeuticLow,
    this.therapeuticHigh,
    this.cautionLevel,
    this.currentSecondaryOccupancy,
    this.currentClinicalOnset,
    this.isLabCalibrated = false,
    this.layeredShiftFactor,
    this.safetyVulnerabilityGap,
  });

  final String drugId;
  final String name;
  final String? zhName;
  final bool hasExactDuration;
  final int doseCount;
  final double currentIntensity;
  final double peakIntensity;
  final double peakTimeH;
  final double overTimeH;
  final EffectPhase phase;
  final String latestRoute;
  final double currentReceptorR;
  final double? rawCurrentIntensity;
  final double? rawPeakIntensity;
  final PdMode pdMode;
  final PdTargetGroup targetGroup;
  final double? therapeuticLow;
  final double? therapeuticHigh;
  final double? cautionLevel;
  final double? currentSecondaryOccupancy;
  final double? currentClinicalOnset;
  final bool isLabCalibrated;
  final double? layeredShiftFactor;
  final double? safetyVulnerabilityGap;

  bool get isMaintenance => pdMode == PdMode.occupancy;
}

/// Pure, isolate-sendable input snapshot for a full or selective PK/PD/DDI
/// recomputation pass.
class PkpdRecomputeRequest {
  const PkpdRecomputeRequest({
    required this.generation,
    required this.doses,
    required this.drugsById,
    required this.labResults,
    required this.calibrationModel,
    required this.weightKg,
    this.physiology,
    required this.ddiConfig,
    required this.nowH,
    this.dirtyGroups,
    this.previousRawResults = const [],
    this.previousCalibrationBands = const {},
    this.wearableTelemetry,
    this.sleepProfile,
    this.computeIivBands = false,
  });

  final int generation;
  final List<DoseRecord> doses;
  final Map<String, DrugRecord> drugsById;
  final List<LabResult> labResults;
  final CalibrationModelType calibrationModel;
  final double weightKg;
  final UserPhysiology? physiology;
  final DdiConfig ddiConfig;
  final double nowH;
  final Set<String>? dirtyGroups;
  final List<SimulationOutput> previousRawResults;
  final Map<String, CalibrationBand> previousCalibrationBands;
  final WearableTelemetryBundle? wearableTelemetry;
  final SleepHorizonProfile? sleepProfile;
  final bool computeIivBands;
}

/// Pure, isolate-sendable output bundle returned by [runPkpdRecomputePipeline].
class PkpdRecomputeResponse {
  const PkpdRecomputeResponse({
    required this.generation,
    required this.lastRecomputedGroupCount,
    required this.rawResults,
    required this.calibratedPkResults,
    required this.calibratedGroupIds,
    required this.calibrationBands,
    required this.summaries,
    required this.effectSeries,
    required this.chartEffectSeries,
    required this.effectSummaries,
    required this.toleranceStates,
    required this.activeDdiWarnings,
    this.e2ShbgPrediction,
    this.combinedDepression,
    this.sleepHorizon,
    this.bandedSleepHorizon,
    this.iivPkBands = const [],
    this.personalMapPosterior,
  });

  final int generation;
  final int lastRecomputedGroupCount;
  final List<SimulationOutput> rawResults;
  final List<SimulationOutput> calibratedPkResults;
  final Set<String> calibratedGroupIds;
  final Map<String, CalibrationBand> calibrationBands;
  final List<SubstanceSummary> summaries;
  final List<EffectSeries> effectSeries;
  final List<EffectSeries> chartEffectSeries;
  final List<EffectSummary> effectSummaries;
  final List<SubstanceToleranceState> toleranceStates;
  final List<ActiveDdiWarning> activeDdiWarnings;
  final E2ShbgPrediction? e2ShbgPrediction;
  final CombinedDepressionTimeline? combinedDepression;
  final SleepHorizonEstimate? sleepHorizon;
  final BandedSleepHorizonEstimate? bandedSleepHorizon;
  final List<BandedPkSimulationOutput> iivPkBands;
  final PersonalPkPosterior? personalMapPosterior;
}

/// Returns only the drugs referenced by [doses] plus any sibling records
/// sharing the same non-empty `groupId` (needed for ester molar-equivalence
/// and parent-group metadata lookup in `simulatePk`).
Map<String, DrugRecord> extractActiveDrugsForRecompute(
  List<DoseRecord> doses,
  Map<String, DrugRecord> allDrugsById,
) {
  if (doses.isEmpty || allDrugsById.isEmpty) {
    return const <String, DrugRecord>{};
  }
  final activeIds = <String>{};
  final activeGroups = <String>{};
  for (final dose in doses) {
    activeIds.add(dose.drugId);
    final drug = allDrugsById[dose.drugId];
    if (drug != null && drug.groupId.isNotEmpty) {
      activeGroups.add(drug.groupId);
    }
  }
  final subset = <String, DrugRecord>{};
  allDrugsById.forEach((id, drug) {
    if (activeIds.contains(id) ||
        (drug.groupId.isNotEmpty && activeGroups.contains(drug.groupId))) {
      subset[id] = drug;
    }
  });
  return subset;
}

/// Executes the complete pure-Dart PK simulation, lab calibration, optional
/// behavioral/wearable MAP feedback, subjective/maintenance PD effect modeling,
/// tolerance pools, active DDI evaluation, and E2 HRT dynamic SHBG / Vermeulen
/// free estradiol prediction.
///
/// Shared identically by the synchronous fallback path and the native
/// persistent background worker isolate so both paths stay bit-for-bit aligned.
PkpdRecomputeResponse runPkpdRecomputePipeline(PkpdRecomputeRequest req) {
  DrugRecord? resolveDrug(String id) => req.drugsById[id];
  final effectivePhys = req.physiology != null
      ? req.physiology!.copyWith(weightKg: req.weightKg)
      : UserPhysiology.fromWeight(req.weightKg);

  final dirtyGroups = req.dirtyGroups;
  final useSelective =
      dirtyGroups != null &&
      dirtyGroups.isNotEmpty &&
      req.previousRawResults.isNotEmpty;

  final List<SimulationOutput> simList;
  final Map<String, CalibrationBand> bands;
  final int lastRecomputedGroupCount;

  if (useSelective) {
    final updated = simulatePk(
      doses: req.doses,
      drugsById: req.drugsById,
      weightKg: req.weightKg,
      physiology: effectivePhys,
      onlyGroupIds: dirtyGroups,
    );
    lastRecomputedGroupCount = dirtyGroups.length;
    final merged = <String, SimulationOutput>{
      for (final existing in req.previousRawResults)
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
        final b = computeCalibrationBand(
          model: req.calibrationModel,
          sim: s,
          labResults: req.labResults,
        );
        if (b != null) bands[s.drugName] = b;
      } else {
        final cached = req.previousCalibrationBands[s.drugName];
        if (cached != null) bands[s.drugName] = cached;
      }
    }
  } else {
    simList = simulatePk(
      doses: req.doses,
      drugsById: req.drugsById,
      weightKg: req.weightKg,
      physiology: effectivePhys,
    );
    lastRecomputedGroupCount = simList.length;
    bands = <String, CalibrationBand>{};
    for (final s in simList) {
      if (s.drugName.isEmpty || s.timeH.isEmpty) continue;
      final b = computeCalibrationBand(
        model: req.calibrationModel,
        sim: s,
        labResults: req.labResults,
      );
      if (b != null) bands[s.drugName] = b;
    }
  }

  // Build physiologically ratio-clamped [0.25x, 4.0x] lab-calibrated PK outputs
  // for downstream PD/tolerance/DDI while keeping rawResults uncalibrated.
  var pdPkResults = applyCalibrationsToSimulationOutputs(simList, bands);
  final calibratedGroupIds = <String>{};
  for (final s in simList) {
    final band = bands[s.drugName] ?? bands[s.groupId];
    if (band != null && band.calibrated.length == s.timeH.length) {
      if (s.groupId.isNotEmpty) {
        calibratedGroupIds.add(s.groupId.toLowerCase());
      }
      if (s.drugName.isNotEmpty) {
        calibratedGroupIds.add(s.drugName.toLowerCase());
      }
    }
  }

  final nowH = req.nowH;
  final telemetry = req.wearableTelemetry;
  final effectiveSleepProfile =
      req.sleepProfile ??
      ((telemetry != null && !telemetry.isEmpty)
          ? const SleepHorizonProfile()
          : null);

  // When wearable/check-in telemetry is provided (reserved generic interface
  // until native HealthKit / Health Connect adapters are added), fit the
  // Empirical Bayes MAP posterior first and feed its individual PK/PD shift
  // back into non-lab-calibrated primary PK/PD/DDI outputs so every surface
  // stays consistent. Blood-test lab calibration always takes precedence.
  PersonalPkPosterior? personalPosterior;
  if (telemetry != null && !telemetry.isEmpty && req.doses.isNotEmpty) {
    final prelimEff = simulateEffectSeries(
      req.doses,
      resolveDrug,
      pkResults: pdPkResults,
      weightKg: req.weightKg,
      physiology: effectivePhys,
    );
    final prelimTol = computeToleranceStates(
      doses: req.doses,
      resolveDrug: resolveDrug,
      referenceTimeH: nowH,
      pkResults: pdPkResults,
      effectSeries: prelimEff,
      weightKg: req.weightKg,
      physiology: effectivePhys,
    );
    final prelimTolByGroup = <String, SubstanceToleranceState>{
      for (final ts in prelimTol)
        if (ts.groupId.isNotEmpty) ts.groupId: ts else ts.drugId: ts,
    };
    personalPosterior = PersonalPkMapUpdater.fitFromWearableBundle(
      doses: req.doses,
      drugsById: req.drugsById,
      telemetry: telemetry,
      weightKg: req.weightKg,
      physiology: effectivePhys,
      sleepProfile: effectiveSleepProfile ?? const SleepHorizonProfile(),
      toleranceByGroupId: prelimTolByGroup,
    );
  }

  final activeInd =
      (personalPosterior != null && personalPosterior.observationsUsed > 0)
      ? personalPosterior.individual
      : IndividualRandomEffects.population;
  final activeSd =
      (personalPosterior != null && personalPosterior.observationsUsed > 0)
      ? personalPosterior.posteriorSd
      : null;

  final effectiveDoses = activeInd.isPopulation
      ? req.doses
      : applyIndividualPkEffects(
          drugsById: req.drugsById,
          doses: req.doses,
          individual: activeInd,
        ).doses;
  final effectiveDrugsById = activeInd.isPopulation
      ? req.drugsById
      : applyIndividualPkEffects(
          drugsById: req.drugsById,
          doses: req.doses,
          individual: activeInd,
        ).drugsById;
  DrugRecord? resolveEffectiveDrug(String id) => effectiveDrugsById[id];

  if (!activeInd.isPopulation) {
    final mapPk = simulatePk(
      doses: effectiveDoses,
      drugsById: effectiveDrugsById,
      weightKg: req.weightKg,
      physiology: effectivePhys,
    );
    final mapPkByGroup = <String, SimulationOutput>{
      for (final s in mapPk) s.groupId: s,
    };
    pdPkResults = [
      for (final s in pdPkResults)
        (calibratedGroupIds.contains(s.groupId.toLowerCase()) ||
                calibratedGroupIds.contains(s.drugName.toLowerCase()))
            ? s
            : (mapPkByGroup[s.groupId] ?? s),
    ];
  }

  final summaries = simList.map((r) {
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
      molecularWeight: r.molecularWeight,
      peak: peak,
      peakTimeH: peakTimeH,
      current: current,
      hasCalibration: band != null,
      calibratedCurrent: calibratedCurrent,
      calibratedPeak: calibratedPeak,
    );
  }).toList();

  final rawEffList = simulateEffectSeries(
    effectiveDoses,
    resolveEffectiveDrug,
    pkResults: pdPkResults,
    weightKg: req.weightKg,
    physiology: effectivePhys,
  );
  final toleranceStates = computeToleranceStates(
    doses: effectiveDoses,
    resolveDrug: resolveEffectiveDrug,
    referenceTimeH: nowH,
    pkResults: pdPkResults,
    effectSeries: rawEffList,
    weightKg: req.weightKg,
    physiology: effectivePhys,
  );
  final effList = applyToleranceToEffectSeries(rawEffList, toleranceStates);
  final tolById = <String, SubstanceToleranceState>{
    for (final ts in toleranceStates) ts.drugId: ts,
  };
  final chartEffectSeries = buildTargetEffectChartSeries(
    effList,
    toleranceStates: toleranceStates,
  );
  final effectSummaries = effList.map((s) {
    final first = s.doses.isNotEmpty ? s.doses.first : null;
    final latest = s.doses.isNotEmpty ? s.doses.last : null;
    EffectDoseEvent? recentDose;
    for (final d in s.doses) {
      if (d.timeH <= nowH) recentDose = d;
    }
    final tol = tolById[s.drugId];
    final currentR = tol?.interpolateReceptorR(nowH) ?? 1.0;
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
    final drugRec = resolveDrug(s.drugId);
    final resolvedGroup =
        (drugRec != null ? resolveDrugGroupId(drugRec) : s.drugId)
            .toLowerCase();
    final isLabCalibrated =
        calibratedGroupIds.contains(resolvedGroup) ||
        calibratedGroupIds.contains(s.drugId.toLowerCase()) ||
        calibratedGroupIds.contains(s.name.toLowerCase());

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
      isLabCalibrated: isLabCalibrated,
      layeredShiftFactor: tol?.layered?.shiftFactorNow,
      safetyVulnerabilityGap: tol?.safetyVulnerabilityGap,
    );
  }).toList();

  final activeDdiWarnings = evaluateActiveInteractions(
    effectiveDoses,
    resolveEffectiveDrug,
    config: req.ddiConfig,
    nowH: nowH,
    weightKg: req.weightKg,
    physiology: effectivePhys,
    pkResults: pdPkResults,
  );

  SimulationOutput? e2Sim;
  SimulationOutput? tSim;
  for (final s in pdPkResults) {
    final g = s.groupId.trim().toUpperCase();
    if (g == 'E2') e2Sim = s;
    if (g == 'T') tSim = s;
  }
  final e2ShbgPrediction = e2Sim == null
      ? null
      : predictE2HrtShbg(
          doses: req.doses,
          drugsById: req.drugsById,
          e2Simulation: e2Sim,
          tSimulation: tSim,
          physiology: effectivePhys,
          labResults: req.labResults,
          nowH: nowH,
          isE2Calibrated: calibratedGroupIds.contains('e2'),
        );

  final combinedDepression = req.doses.isEmpty
      ? null
      : evaluateCombinedCnsDepression(
          doses: effectiveDoses,
          resolveDrug: resolveEffectiveDrug,
          pkResults: pdPkResults,
          effectSeries: effList,
          weightKg: req.weightKg,
        );

  final tolByGroup = <String, SubstanceToleranceState>{
    for (final ts in toleranceStates)
      if (ts.groupId.isNotEmpty) ts.groupId: ts else ts.drugId: ts,
  };

  SleepHorizonEstimate? sleepHorizon;
  BandedSleepHorizonEstimate? bandedSleepHorizon;
  if (effectiveSleepProfile != null && req.doses.isNotEmpty) {
    if (req.computeIivBands) {
      final bandedTl = simulateAutonomicWithIivBands(
        doses: req.doses,
        drugsById: req.drugsById,
        weightKg: req.weightKg,
        physiology: effectivePhys,
        individual: activeInd,
        posteriorSd: activeSd,
        toleranceByGroupId: tolByGroup,
      );
      bandedSleepHorizon = SleepHorizonEngine.computeBanded(
        banded: bandedTl,
        profile: effectiveSleepProfile,
      );
      sleepHorizon = bandedSleepHorizon.median;
    } else {
      final tl = simulateAutonomicAndSleepTimeline(
        doses: req.doses,
        drugsById: req.drugsById,
        weightKg: req.weightKg,
        physiology: effectivePhys,
        individual: activeInd,
        toleranceByGroupId: tolByGroup,
      );
      sleepHorizon = SleepHorizonEngine.compute(
        timeline: tl,
        profile: effectiveSleepProfile,
      );
    }
  }

  final iivPkBands = (req.computeIivBands && req.doses.isNotEmpty)
      ? simulatePkWithIivBands(
          doses: req.doses,
          drugsById: req.drugsById,
          weightKg: req.weightKg,
          physiology: effectivePhys,
          individual: activeInd,
          posteriorSd: activeSd,
        )
      : const <BandedPkSimulationOutput>[];

  return PkpdRecomputeResponse(
    generation: req.generation,
    lastRecomputedGroupCount: lastRecomputedGroupCount,
    rawResults: simList,
    calibratedPkResults: pdPkResults,
    calibratedGroupIds: calibratedGroupIds,
    calibrationBands: bands,
    summaries: summaries,
    effectSeries: effList,
    chartEffectSeries: chartEffectSeries,
    effectSummaries: effectSummaries,
    toleranceStates: toleranceStates,
    activeDdiWarnings: activeDdiWarnings,
    e2ShbgPrediction: e2ShbgPrediction,
    combinedDepression: combinedDepression,
    sleepHorizon: sleepHorizon,
    bandedSleepHorizon: bandedSleepHorizon,
    iivPkBands: iivPkBands,
    personalMapPosterior: personalPosterior,
  );
}
