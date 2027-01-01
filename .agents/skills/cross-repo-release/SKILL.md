---
name: cross-repo-release
description: >-
  Guides local cross-package integration testing (temporary pubspec_overrides.yaml)
  and ordered multi-repo releases across ValencePKPD, ValenceDrugDataList, and
  ValenceClient (version/manifest bumps, git tags, scripts/bump.sh lock
  regeneration, CI-clean contract tests, and pushing). Use whenever testing
  changes spanning multiple repos or releasing new versions/tags.
---

# Cross-Repo Testing & Ordered Release

Follow this runbook whenever verifying changes across `ValencePKPD`,
`ValenceDrugDataList`, and `ValenceClient`, or releasing new tags.

## Hard Rules (see `CLAUDE.md` & `.agents/rules/dependencies.md`)

- **Never commit `path:` dependencies or `pubspec_overrides.yaml`** (it is
  gitignored; always delete it immediately after local integration testing).
- **Never hand-edit `resolved-ref`** in `pubspec.lock`; always use
  `bash scripts/bump.sh`.
- **Never add AI attribution** (`Co-Authored-By`, `Generated with …`) to commit
  messages, tags, or docs.
- **Release order is strictly bottom-up**: `ValencePKPD` and
  `ValenceDrugDataList` first (committed, tagged, pushed to GitHub), then
  `ValenceClient` (`bump.sh`, verified CI-clean, committed, tagged, pushed).

## Phase A: Local Cross-Package Verification (Before Tagging)

1. Verify leaf repos individually:
   ```bash
   (cd ../ValencePKPD && dart analyze && dart test)
   (cd ../ValenceDrugDataList && flutter analyze && flutter test)
   ```
2. Temporarily create `pubspec_overrides.yaml` in `ValenceClient`:
   ```yaml
   dependency_overrides:
     valence_pkpd:
       path: ../ValencePKPD
     valence_drug_data_list:
       path: ../ValenceDrugDataList
   ```
3. Run full analysis and tests in `ValenceClient`:
   ```bash
   flutter pub get && flutter analyze && flutter test
   ```
4. Immediately remove `pubspec_overrides.yaml` and restore `pubspec.lock`:
   ```bash
   rm -f pubspec_overrides.yaml && git checkout -- pubspec.lock
   ```

## Phase B: Ordered Multi-Repo Release

1. **Release `ValencePKPD`** (if changed):
   - Bump `version:` in `../ValencePKPD/pubspec.yaml` (e.g., `0.3.0-alpha.N`).
   - Run `dart analyze && dart test`.
   - Commit, create annotated tag `v<version>`, and push:
     ```bash
     git -C ../ValencePKPD add -A
     git -C ../ValencePKPD commit -m "<message>"
     git -C ../ValencePKPD tag -a v<version> -m "v<version>: <summary>"
     git -C ../ValencePKPD push origin main v<version>
     ```
2. **Release `ValenceDrugDataList`** (if changed):
   - Bump `version:` in **both** `../ValenceDrugDataList/pubspec.yaml` AND
     `../ValenceDrugDataList/valence_library.json` (must match identically).
   - Sync counts in `../ValenceDrugDataList/README.md` if substance/DDI counts
     changed.
   - Run `flutter analyze && flutter test`.
   - Commit, create annotated tag `v<version>`, and push `origin main v<version>`.
3. **Sync & Release `ValenceClient`**:
   - Update `version:` in `pubspec.yaml` (increment `+build` number too), sync
     `README.md`, `README.zh-CN.md`, `spec/30-dataset-and-ddi.md`, and
     `plan/tasks.md`.
   - Pin the newly pushed remote tags and regenerate CI-clean `pubspec.lock`:
     ```bash
     bash scripts/bump.sh --skip-tests
     flutter test test/contract/ test/architecture/
     ```
     (Or run full `bash scripts/bump.sh` to execute the entire test suite.)
   - Confirm `git status` shows no `pubspec_overrides.yaml` or untracked scratch
     files.
   - Commit, tag `v<semver>` (without the `+build` suffix), and push
     `origin main v<semver>` (triggers GitHub Actions Release + Pages).
