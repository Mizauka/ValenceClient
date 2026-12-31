import 'package:material_ui/material_ui.dart';
import 'package:valance_ui/valance_ui.dart';

import '../../engine/index.dart' show JournalGroup;
import '../../i18n/i18n.dart';
import '../../services/drug_library_loader.dart';
import '../../services/platform_bridge.dart';
import '../../state/app_scope.dart';
import 'journal_library_settings.dart';

typedef DrugLibrariesPanel = CustomDrugSetsPanel;

/// Opens the Drug Libraries manager inside a modal dialog (used from empty
/// catalog prompts in DrugLibraryPanel and DrugPickerPanel).
Future<void> showDrugLibrariesDialog(
  BuildContext context,
  ValenceAppController ctrl,
) {
  final dlm = ctrl.messages.drugLibraries;
  return showVlDialog<void>(
    context: context,
    title: dlm.sectionTitle,
    maxWidth: 620,
    builder: (dialogCtx) => SingleChildScrollView(
      child: CustomDrugSetsPanel(ctrl: ctrl, hideTitle: true),
    ),
    footerBuilder: (dialogCtx) => Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        VlButton(
          variant: VlButtonVariant.primary,
          onPressed: () => Navigator.of(dialogCtx).pop(),
          child: Text(ctrl.messages.disclaimer.generalCloseBtn),
        ),
      ],
    ),
  );
}

/// Manages installed external drug libraries: add via repository URL (GitHub
/// repo URL / shorthand / direct JSON / direct ZIP URL) or local `.zip`/`.json`
/// file, toggle whole libraries or individual datasets, update, and remove.
class CustomDrugSetsPanel extends StatefulWidget {
  const CustomDrugSetsPanel({
    super.key,
    required this.ctrl,
    this.hideTitle = false,
  });

  final ValenceAppController ctrl;
  final bool hideTitle;

  @override
  State<CustomDrugSetsPanel> createState() => _CustomDrugSetsPanelState();
}

class _CustomDrugSetsPanelState extends State<CustomDrugSetsPanel> {
  final TextEditingController _urlCtrl = TextEditingController();
  final Set<String> _expandedLibraries = {};
  bool _importingUrl = false;
  bool _importingFile = false;
  String? _updatingId;
  String? _restoringId;
  bool _deleting = false;

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _restorePendingLibrary(BackupDrugLibraryRef ref) async {
    if (_restoringId != null) return;
    setState(() => _restoringId = ref.id);
    final dlm = widget.ctrl.messages.drugLibraries;
    try {
      final restored = await widget.ctrl.engine.restorePendingLibrary(ref.id);
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.restoreSuccessToast(restored.name, restored.totalDrugCount),
        tone: VlToastTone.success,
      );
    } on Object catch (e) {
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.importFailedToast(e.toString()),
        tone: VlToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _restoringId = null);
    }
  }

  Future<void> _importFromUrl() async {
    final url = _urlCtrl.text.trim();
    if (url.isEmpty || _importingUrl) return;
    setState(() => _importingUrl = true);
    final dlm = widget.ctrl.messages.drugLibraries;
    try {
      final lib = await widget.ctrl.engine.installLibraryFromUrl(url);
      if (!mounted) return;
      _urlCtrl.clear();
      widget.ctrl.toast.show(
        dlm.importSuccessToast(lib.name, lib.totalDrugCount),
        tone: VlToastTone.success,
      );
    } on Object catch (e) {
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.importFailedToast(e.toString()),
        tone: VlToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _importingUrl = false);
    }
  }

  Future<void> _importFromFile() async {
    if (_importingFile) return;
    setState(() => _importingFile = true);
    final dlm = widget.ctrl.messages.drugLibraries;
    try {
      final picked = await PlatformBridge.instance.pickLibraryArchiveFile();
      if (picked == null) return;
      final lib = await widget.ctrl.engine.installLibraryFromBytes(
        picked.name,
        picked.bytes,
      );
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.importSuccessToast(lib.name, lib.totalDrugCount),
        tone: VlToastTone.success,
      );
    } on Object catch (e) {
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.importFailedToast(e.toString()),
        tone: VlToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _importingFile = false);
    }
  }

  Future<void> _updateLibrary(InstalledDrugLibrary lib) async {
    if (_updatingId != null) return;
    setState(() => _updatingId = lib.id);
    final dlm = widget.ctrl.messages.drugLibraries;
    try {
      final updated = await widget.ctrl.engine.updateLibrary(lib.id);
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.updateSuccessToast(
          updated.name,
          updated.version,
          updated.totalDrugCount,
        ),
        tone: VlToastTone.success,
      );
    } on Object catch (e) {
      if (!mounted) return;
      widget.ctrl.toast.show(
        dlm.updateFailedToast(e.toString()),
        tone: VlToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _updatingId = null);
    }
  }

  Future<void> _toggleDataset(
    InstalledDrugLibrary lib,
    DrugLibraryDatasetManifest ds,
    bool nextValue,
  ) async {
    if (nextValue && ds.journalGroup != null) {
      final group = JournalGroup.fromId(ds.journalGroup);
      if (group != null &&
          (group == JournalGroup.chinaClass1 ||
              group == JournalGroup.blackZone) &&
          !widget.ctrl.prefs.isJournalGroupAccepted(group)) {
        final accepted = await confirmJournalGroupDisclaimer(
          context,
          widget.ctrl,
          group,
        );
        if (!accepted || !mounted) return;
      }
    }
    await widget.ctrl.engine.setLibraryDatasetEnabled(lib.id, ds.id, nextValue);
  }

  Future<void> _deleteLibrary(InstalledDrugLibrary lib) async {
    if (_deleting) return;
    final dlm = widget.ctrl.messages.drugLibraries;
    final ok = await showVlDialog<bool>(
      context: context,
      title: dlm.deleteDialogTitle,
      description: dlm.deleteDialogDesc(lib.name),
      tone: VlDialogTone.danger,
      builder: (_) => Text(dlm.deleteDialogBody),
      footerBuilder: (ctx) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          VlButton(
            variant: VlButtonVariant.neutral,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(dlm.cancelBtn),
          ),
          const SizedBox(width: 8),
          VlButton(
            variant: VlButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(dlm.deleteBtn),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _deleting = true);
    try {
      await widget.ctrl.engine.deleteLibrary(lib.id);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  String _sourceBadgeLabel(
    DrugLibrarySourceKind kind,
    DrugLibraryMessages dlm,
  ) => switch (kind) {
    DrugLibrarySourceKind.repoUrl => dlm.sourceRepoBadge,
    DrugLibrarySourceKind.zip => dlm.sourceZipBadge,
    DrugLibrarySourceKind.json ||
    DrugLibrarySourceKind.legacySet => dlm.sourceJsonBadge,
  };

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final t = context.vl;
    final scale = context.vlScale;

    return ListenableBuilder(
      listenable: Listenable.merge([ctrl.engine, ctrl.locale]),
      builder: (context, _) {
        final dlm = ctrl.messages.drugLibraries;
        final libraries = ctrl.engine.installedLibraries;
        final pendingRestores = ctrl.engine.pendingLibraryRestores;
        final pendingLegacyDoses = ctrl.engine.pendingLegacyDoseCount;
        final busy = _importingUrl || _importingFile;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.hideTitle) ...[
              Text(
                dlm.sectionTitle,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: scale.fontMd,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              dlm.sectionSubtitle,
              style: TextStyle(
                color: t.textMuted,
                fontSize: scale.fontSm,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            VlInput(
              key: const ValueKey('drug-library-url-input'),
              controller: _urlCtrl,
              prefixIcon: 'globe',
              clearable: true,
              placeholder: dlm.repoUrlPlaceholder,
              onSubmitted: (_) => _importFromUrl(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                VlButton(
                  key: const ValueKey('drug-library-add-url-btn'),
                  size: VlButtonSize.md,
                  variant: VlButtonVariant.primary,
                  shape: VlButtonShape.morph,
                  icon: 'download',
                  disabled: busy,
                  onPressed: _importFromUrl,
                  child: Text(_importingUrl ? dlm.addingBtn : dlm.addFromUrlBtn),
                ),
                VlButton(
                  key: const ValueKey('drug-library-import-zip-btn'),
                  size: VlButtonSize.md,
                  variant: VlButtonVariant.secondary,
                  shape: VlButtonShape.morph,
                  icon: 'upload',
                  disabled: busy,
                  onPressed: _importFromFile,
                  child: Text(
                    _importingFile ? dlm.addingBtn : dlm.importZipBtn,
                  ),
                ),
              ],
            ),
            if (pendingRestores.isNotEmpty || pendingLegacyDoses > 0) ...[
              const SizedBox(height: 12),
              _buildPendingRecoveryCard(
                context,
                pendingRestores,
                pendingLegacyDoses,
                dlm,
              ),
            ],
            const SizedBox(height: 12),
            if (libraries.isEmpty)
              Container(
                key: const ValueKey('drug-libraries-empty-state'),
                color: t.bgBase,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dlm.emptyInstalledTitle,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: scale.fontSm,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dlm.emptyInstalledHint,
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: scale.fontXs,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (var i = 0; i < libraries.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _buildLibraryCard(context, libraries[i], dlm),
              ],
          ],
        );
      },
    );
  }

  Widget _buildPendingRecoveryCard(
    BuildContext context,
    List<BackupDrugLibraryRef> pendingRestores,
    int pendingLegacyDoses,
    DrugLibraryMessages dlm,
  ) {
    final t = context.vl;
    final scale = context.vlScale;
    return Container(
      key: const ValueKey('drug-libraries-pending-restore'),
      decoration: BoxDecoration(
        color: t.warning.soft,
        border: Border(left: BorderSide(color: t.warning.base, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pendingRestores.isNotEmpty) ...[
            Text(
              dlm.pendingRestoreTitle,
              style: TextStyle(
                color: t.warning.text,
                fontSize: scale.fontSm,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              dlm.pendingRestoreDesc,
              style: TextStyle(
                color: t.textSecondary,
                fontSize: scale.fontXs,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < pendingRestores.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _buildPendingRestoreRow(context, pendingRestores[i], dlm),
            ],
          ],
          if (pendingLegacyDoses > 0) ...[
            if (pendingRestores.isNotEmpty) const SizedBox(height: 8),
            Text(
              dlm.pendingDeferredDosesNotice(pendingLegacyDoses),
              key: const ValueKey('drug-libraries-deferred-doses-notice'),
              style: TextStyle(
                color: t.warning.text,
                fontSize: scale.fontXs,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPendingRestoreRow(
    BuildContext context,
    BackupDrugLibraryRef ref,
    DrugLibraryMessages dlm,
  ) {
    final t = context.vl;
    final scale = context.vlScale;
    final isRestoring = _restoringId == ref.id;
    return Container(
      key: ValueKey('drug-library-pending-${ref.id}'),
      color: t.bgBase,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${ref.name} · v${ref.version}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: scale.fontSm,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ref.canRestoreFromUrl
                          ? ref.sourceUrl!
                          : dlm.pendingLocalImportHint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: scale.fontXs,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (ref.canRestoreFromUrl)
                    VlButton(
                      key: ValueKey('drug-library-restore-${ref.id}'),
                      size: VlButtonSize.sm,
                      variant: VlButtonVariant.primary,
                      icon: 'download',
                      disabled: _restoringId != null,
                      onPressed: () => _restorePendingLibrary(ref),
                      child: Text(
                        isRestoring ? dlm.restoringBtn : dlm.restoreNowBtn,
                      ),
                    ),
                  VlButton(
                    key: ValueKey('drug-library-dismiss-pending-${ref.id}'),
                    size: VlButtonSize.sm,
                    variant: VlButtonVariant.ghost,
                    disabled: _restoringId != null,
                    onPressed: () =>
                        widget.ctrl.engine.dismissPendingLibraryRestore(ref.id),
                    child: Text(dlm.dismissBtn),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryCard(
    BuildContext context,
    InstalledDrugLibrary lib,
    DrugLibraryMessages dlm,
  ) {
    final t = context.vl;
    final scale = context.vlScale;
    final isExpanded = _expandedLibraries.contains(lib.id);
    final isUpdating = _updatingId == lib.id;

    return Container(
      key: ValueKey('drug-library-card-${lib.id}'),
      color: t.bgBase,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const VlIcon('layers', size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lib.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: scale.fontBase,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          color: t.primary.soft,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          child: Text(
                            _sourceBadgeLabel(lib.sourceKind, dlm),
                            style: TextStyle(
                              color: t.primary.text,
                              fontSize: scale.fontXs,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          'v${lib.version}',
                          style: TextStyle(
                            color: t.textMuted,
                            fontSize: scale.fontXs,
                          ),
                        ),
                        Text(
                          '· ${dlm.drugsCountBadge(lib.activeDrugCount, lib.totalDrugCount)}',
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: scale.fontXs,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              VlSwitch(
                key: ValueKey('drug-library-switch-${lib.id}'),
                value: lib.enabled,
                onChanged: (next) =>
                    widget.ctrl.engine.setLibraryEnabled(lib.id, next),
              ),
            ],
          ),
          if (lib.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              lib.description,
              style: TextStyle(
                color: t.textMuted,
                fontSize: scale.fontXs,
                height: 1.4,
              ),
            ),
          ],
          if (lib.sourceUrl != null && lib.sourceUrl!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              lib.sourceUrl!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.textMuted,
                fontSize: scale.fontXs,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (lib.hasMultipleDatasets)
                VlButton(
                  key: ValueKey('drug-library-expand-${lib.id}'),
                  size: VlButtonSize.sm,
                  variant: VlButtonVariant.ghost,
                  icon: isExpanded ? 'chevron-up' : 'chevron-down',
                  onPressed: () => setState(() {
                    if (isExpanded) {
                      _expandedLibraries.remove(lib.id);
                    } else {
                      _expandedLibraries.add(lib.id);
                    }
                  }),
                  child: Text('${dlm.datasetsLabel} (${lib.datasets.length})'),
                ),
              if (lib.canUpdateFromUrl)
                VlButton(
                  key: ValueKey('drug-library-update-${lib.id}'),
                  size: VlButtonSize.sm,
                  variant: VlButtonVariant.secondary,
                  icon: 'refresh',
                  disabled: _updatingId != null,
                  onPressed: () => _updateLibrary(lib),
                  child: Text(isUpdating ? dlm.updatingBtn : dlm.updateBtn),
                ),
              VlButton(
                key: ValueKey('drug-library-delete-${lib.id}'),
                size: VlButtonSize.sm,
                variant: VlButtonVariant.ghost,
                icon: 'trash',
                disabled: _deleting,
                onPressed: () => _deleteLibrary(lib),
                child: Text(dlm.deleteBtn),
              ),
            ],
          ),
          if (lib.hasMultipleDatasets && isExpanded) ...[
            const SizedBox(height: 8),
            Container(height: 1, color: t.dividerHairline),
            const SizedBox(height: 6),
            for (final ds in lib.datasets)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ds.manifest.displayNameForLocaleKey(dlm.localeKey),
                            style: TextStyle(
                              color: lib.enabled ? t.textPrimary : t.textMuted,
                              fontSize: scale.fontSm,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${ds.drugCount}',
                            style: TextStyle(
                              color: t.textMuted,
                              fontSize: scale.fontXs,
                            ),
                          ),
                        ],
                      ),
                    ),
                    VlSwitch(
                      key: ValueKey(
                        'drug-library-dataset-switch-${lib.id}-${ds.manifest.id}',
                      ),
                      value: lib.isDatasetEnabled(ds.manifest.id),
                      disabled: !lib.enabled,
                      onChanged: (next) => _toggleDataset(lib, ds.manifest, next),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
