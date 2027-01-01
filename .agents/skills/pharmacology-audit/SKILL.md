---
name: pharmacology-audit
description: >-
  Guides a structured pharmacology and medical-fact audit across ValencePKPD,
  ValenceDrugDataList, and ValenceClient (PK units/mass equivalence, Vd/F,
  first-pass active metabolites, TDM windows, DDI mechanisms/citations, SPL
  inserts, and client receptor target labels). Use when asked to audit medical
  accuracy, verify PK/PD/DDI facts, or review a major dataset/engine batch.
---

# Cross-Repo Pharmacology & Medical-Fact Audit

Follow this procedure when auditing the Valence workspace (`ValencePKPD`,
`ValenceDrugDataList`, and `ValenceClient`) for pharmacological, quantitative
PK/PD, DDI, package-insert, or UI factual errors.

## Pre-reading

1. Read `spec/30-dataset-and-ddi.md` and `.agents/rules/pharmacology-and-data.md`.
2. Read `../ValencePKPD/.agents/rules/pharmacology-and-contract.md` and
   `../ValenceDrugDataList/.agents/rules/dataset-ddi-inserts.md`.

## Five-Layer Audit Checklist

1. **Automated Dataset & DDI Sanity Scripts** (run from `../ValenceDrugDataList`):
   ```bash
   python3 .agents/skills/add-or-edit-drug/scripts/verify_drug.py
   python3 .agents/skills/edit-ddi-matrix/scripts/audit_ddi.py
   python3 .agents/skills/curate-package-insert/scripts/check_inserts.py
   ```
2. **Quantitative PK/PD & Units Audit (`ValencePKPD` + `ValenceDrugDataList`)**:
   - **Salt / prodrug mass vs. active moiety**: Check `parameters.equivalence_factor`,
     `parameters.molar_stoichiometry` (e.g., $\text{Li}_2\text{CO}_3 \to 2\text{ Li}^+$),
     and `alias_of` dose scaling. Confirm TDM windows (`lib/src/pd/therapeutic_range.dart`)
     use the same mass/ion basis as `simulatePk`.
   - **Apparent $V_d/F$ double-counting**: Flag high `volume_of_distribution`
     (>20 L/kg) paired with low oral `bioavailability` (<0.25) where `vd_basis`
     is not `"VdF"` / `"Vd/F"`.
   - **Active metabolites (§30.11)**: Confirm `potency_ratio` never contaminates
     physical `concentrations` / `metaboliteConcentrations` (only
     `effectConcentrations`), high first-pass oral prodrugs/metabolites set
     `presystemic: true`, and `active_moiety_sum` matches clinical TDM practice.
   - **Routes, half-lives & depot scope**: Spot-check parenteral-only drugs
     (anesthetics, peptides, infiltration agents) for leftover `"oral"` /
     `F=0.75` / `half_life=6`, prodrug conversion vs. active elimination
     half-life, irreversible inhibitor `ddi_washout_h` (`336 h`), and
     multi-week depot `scope: "single"`.
3. **DDI Safety Matrix Audit**:
   - Check that `ddi_class_status: "none_confirmed"` blocks category fallback in
     `classifyDrugDdiGroup`.
   - Check critical contraindications and secondary classes (`cyp_inhibitor`,
     `qt_prolonging`, `serotonergic_opioid`, `nsaid`, `pde5_inhibitor`,
     `disulfiram`, `maoi`, intra-class opioids/BZDs/Z-drugs).
   - Verify `dose_weighted: true` is used ONLY on `cns_sedation` rules and no
     unrelated citations or internal notes leaked into 4-locale summaries.
4. **Package Inserts Audit**:
   - Verify zero homeopathic, veterinary, cosmetic/SPF, hand-sanitizer, or
     wrong-route (ophthalmic/vaginal/topical) SPL pollution on systemic drugs.
5. **Client UI Parity Audit (`ValenceClient`)**:
   - Verify `PdTargetGroup.net` secondary target labels show `SERT` / `5-HT`
     (not `NET` / `NE`).
   - Verify offline fallback `DrugRecord` fixtures match calibrated dataset PK.
   - Verify `EstimatedPkDetail` matches §30.13 (`estimated_params` + `estimated_pk`).

## Cross-Package Verification

Before concluding or marking any audit fix done:
1. Run `dart analyze && dart test` in `../ValencePKPD`.
2. Run `flutter analyze && flutter test` in `../ValenceDrugDataList`.
3. Mount a temporary gitignored `pubspec_overrides.yaml` in `ValenceClient`,
   run `flutter pub get && flutter analyze && flutter test` (including
   `test/contract/` and `test/architecture/`), then delete
   `pubspec_overrides.yaml` and restore `pubspec.lock`.
