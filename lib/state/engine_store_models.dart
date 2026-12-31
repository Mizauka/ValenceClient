part of 'engine_store.dart';

enum EngineUndoKind { dose, labResult, plan }

class EngineUndoEntry {
  const EngineUndoEntry({
    required this.kind,
    required this.label,
    required this.deletedAt,
    this.dose,
    this.labResult,
    this.plan,
    this.planIndex,
  });

  final EngineUndoKind kind;
  final String label;
  final DateTime deletedAt;
  final DoseRecord? dose;
  final LabResult? labResult;
  final Plan? plan;
  final int? planIndex;
}

class DisplayDose {
  const DisplayDose({
    required this.doseId,
    required this.drugId,
    required this.doseAmount,
    required this.displayAmount,
    required this.displayUnit,
    required this.timestamp,
    required this.timeH,
    required this.routeOfAdministration,
    required this.drugName,
    this.extras,
    this.memberId,
  });

  final String doseId;
  final String drugId;
  final double doseAmount;
  final double displayAmount;
  final String displayUnit;
  final double timestamp; // epoch seconds
  final double timeH; // epoch hours
  final String routeOfAdministration;
  final String drugName;
  final DoseExtras? extras;
  final String? memberId;
}

