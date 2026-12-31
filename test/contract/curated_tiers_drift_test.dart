import 'package:flutter_test/flutter_test.dart';
import 'package:valence_app/engine/index.dart';

import '../support/drug_data_test_loader.dart';

/// Drift guard between the engine's curated fallback tiers
/// (`_kCuratedDosageTiers` in valence_pkpd `lib/src/pd/dosage_tiers.dart`)
/// and the dataset `dosage_tiers` SSOT (valence_drug_data_list).
///
/// The dataset always wins at runtime for records that carry tiers; the
/// curated table only serves in-memory/custom records without JSON tiers,
/// so it must never silently contradict the dataset. The curated table
/// itself lives in the engine package (read-only from this repo), so this
/// contract test is the enforcement point available here: it strips
/// `dosage_tiers` from each dataset record to expose the curated fallback
/// through the public `getDosageTiers` API and compares it field by field
/// (unit/light/common/strong/danger/maxDaily/scope/maxSingle/
/// dangerSingle/estimated; `source` is provenance kept in the dataset and
/// is not mirrored).
///
/// Snapshot format: `unit|light|common|strong|danger|maxDaily|scope|
/// maxSingle|dangerSingle|estimated`, `-` for absent caps.
///
/// [_kKnownDivergences] pins every currently-known divergence with the
/// exact snapshot on BOTH sides. Any further drift on either side, any
/// new divergence, and any divergence that gets synced away (stale entry)
/// fails this test. To clear an entry: sync the curated row in
/// valence_pkpd to the dataset values, bump the engine tag via
/// `scripts/bump.sh`, then delete the entry here. Do not edit a snapshot
/// just to make the test pass without recording why in the commit.
///
/// Audited 2027-01-01: originally 88 curated rows with 68 divergences
/// and 13 orphan ids; synced in the engine the same day (68 rows aligned
/// to the dataset, 13 orphans deleted), leaving 75 curated rows with
/// zero divergence. The allowlists below are intentionally empty.
const Set<String> _kCuratedIds = {
  'journal_alcohol',
  'journal_alprazolam',
  'journal_amisulpride',
  'journal_amitriptyline',
  'journal_amphetamine',
  'journal_aripiprazole',
  'journal_atomoxetine',
  'journal_baclofen',
  'journal_bupropion',
  'journal_buspirone',
  'journal_caffeine',
  'journal_cannabis',
  'journal_carbamazepin',
  'journal_chlorpromazine',
  'journal_citalopram',
  'journal_clomipramine',
  'journal_clonazepam',
  'journal_cocaine',
  'journal_codeine',
  'journal_desvenlafaxine',
  'journal_dexedrine',
  'journal_dextromethorphan',
  'journal_diazepam',
  'journal_diphenhydramine',
  'journal_dmt',
  'journal_duloxetine',
  'journal_escitalopram',
  'journal_fluoxetine',
  'journal_fluvoxamine',
  'journal_gabapentin',
  'journal_gbl',
  'journal_ghb',
  'journal_haloperidol',
  'journal_heroin',
  'journal_hydrocodone',
  'journal_hydroxyzine',
  'journal_imipramine',
  'journal_ketamine',
  'journal_lamotrigine',
  'journal_lithium',
  'journal_lithium_carbonate',
  'journal_lorazepam',
  'journal_lsd',
  'journal_mda',
  'journal_mdma',
  'journal_mescaline',
  'journal_methadone',
  'journal_methamphetamine',
  'journal_methylphenidate',
  'journal_mirtazapine',
  'journal_modafinil',
  'journal_morphine',
  'journal_nicotine',
  'journal_nortriptyline',
  'journal_olanzapine',
  'journal_oxazepam',
  'journal_oxcarbazepine',
  'journal_oxycodone',
  'journal_paroxetine',
  'journal_pregabalin',
  'journal_propranolol',
  'journal_quetiapine',
  'journal_risperidone',
  'journal_sertraline',
  'journal_topiramate',
  'journal_tramadol',
  'journal_trazodone',
  'journal_valproic_acid',
  'journal_venlafaxine',
  'journal_vilazodone',
  'journal_vortioxetine',
  'journal_vyvanse',
  'journal_ziprasidone',
  'journal_zolpidem',
  'journal_zopiclone',
};

/// Curated ids with no dataset record (mostly RC substances removed from
/// the catalog, plus `journal_carbamazepine`, a spelling duplicate of
/// `journal_carbamazepin`, and `journal_mushrooms`). Pinned so that
/// re-adding any of them to the dataset forces a tiers audit, and so
/// their removal from the engine table is a deliberate, visible change.
const Set<String> _kCuratedOnlyIds = {};

const Map<String, ({String curated, String dataset})> _kKnownDivergences = {};

String _fmtNum(double? v) {
  if (v == null) return '-';
  return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

String _snapshot(DosageTiers t) => [
  t.unit,
  _fmtNum(t.light),
  _fmtNum(t.common),
  _fmtNum(t.strong),
  _fmtNum(t.danger),
  _fmtNum(t.maxDaily),
  t.scope,
  _fmtNum(t.maxSingle),
  _fmtNum(t.dangerSingle),
  t.estimated.toString(),
].join('|');

void main() {
  group('Contract: curated fallback tiers vs dataset dosage_tiers', () {
    test(
      'curated fallback never drifts silently from the dataset SSOT',
      () {
        final rawById = <String, Map<String, dynamic>>{};
        for (final assetPath in [
          ...ValenceDrugAssets.coreDrugAssets,
          ...ValenceDrugAssets.journalAssetsByGroupId.values,
        ]) {
          for (final raw in loadDrugDataListSync(assetPath)) {
            final map = Map<String, dynamic>.from(raw as Map);
            rawById[map['drug_id'] as String] = map;
          }
        }

        // Curated-only ids must stay absent from the dataset; if one is
        // re-added, audit its tiers and move it out of _kCuratedOnlyIds.
        for (final id in _kCuratedOnlyIds) {
          expect(
            rawById.containsKey(id),
            isFalse,
            reason:
                '$id is pinned as curated-only but now exists in the '
                'dataset; audit its dosage_tiers against the curated '
                'fallback and update this test',
          );
        }

        final seenDivergences = <String>{};
        var overlap = 0;
        for (final id in _kCuratedIds.difference(_kCuratedOnlyIds)) {
          final raw = rawById[id];
          expect(
            raw,
            isNotNull,
            reason:
                'curated id $id missing from dataset and not pinned in '
                '_kCuratedOnlyIds',
          );
          final record = DrugRecord.fromRawJson(
            Map<String, dynamic>.from(raw!),
          );
          expect(
            record.dosageTiers,
            isNotNull,
            reason: '$id lost its dataset dosage_tiers; audit the '
                'curated fallback before relying on it',
          );
          overlap++;

          // Strip dataset tiers to expose the engine curated fallback.
          final strippedRaw = Map<String, dynamic>.from(raw)
            ..remove('dosage_tiers');
          final stripped = DrugRecord.fromRawJson(strippedRaw);
          final fallback = getDosageTiers(stripped);
          expect(fallback, isNotNull, reason: '$id has no fallback tiers');

          final curatedSnap = _snapshot(fallback!);
          final datasetSnap = _snapshot(record.dosageTiers!);
          if (curatedSnap == datasetSnap) {
            expect(
              _kKnownDivergences.containsKey(id),
              isFalse,
              reason:
                  '$id is now in sync; delete its stale entry from '
                  '_kKnownDivergences',
            );
          } else {
            seenDivergences.add(id);
            final known = _kKnownDivergences[id];
            expect(
              known,
              isNotNull,
              reason:
                  'new curated/dataset divergence for $id: '
                  'curated=$curatedSnap dataset=$datasetSnap. Sync the '
                  'curated row in valence_pkpd to the dataset (SSOT) '
                  'instead of pinning it here, unless there is a '
                  'recorded reason to keep both',
            );
            expect(
              curatedSnap,
              known!.curated,
              reason:
                  'curated fallback for $id drifted from its pinned '
                  'snapshot (dataset=$datasetSnap)',
            );
            expect(
              datasetSnap,
              known.dataset,
              reason:
                  'dataset tiers for $id changed since the audit; '
                  're-audit the curated fallback against the new values '
                  '(curated=$curatedSnap)',
            );
          }
        }

        expect(overlap, _kCuratedIds.length - _kCuratedOnlyIds.length);
        expect(
          seenDivergences,
          _kKnownDivergences.keys.toSet(),
          reason:
              'pinned divergences no longer observed (synced or removed '
              'in valence_pkpd?); delete the stale entries',
        );
      },
    );
  });
}
