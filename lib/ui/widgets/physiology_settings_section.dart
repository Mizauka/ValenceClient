import 'package:material_ui/material_ui.dart';
import 'package:valance_ui/valance_ui.dart';

import '../../engine/index.dart';
import '../../i18n/i18n.dart';
import '../../state/app_scope.dart';

/// Body-composition & physiological parameter editor for PK/PD scaling
/// (weight, height/BMI, body fat %, and optional albumin / baseline SHBG).
class PhysiologySettingsSection extends StatefulWidget {
  const PhysiologySettingsSection({super.key, required this.ctrl});

  final ValenceAppController ctrl;

  @override
  State<PhysiologySettingsSection> createState() =>
      _PhysiologySettingsSectionState();
}

class _PhysiologySettingsSectionState extends State<PhysiologySettingsSection> {
  late final TextEditingController _weightCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _bodyFatCtrl;
  late final TextEditingController _albuminCtrl;
  late final TextEditingController _baselineShbgCtrl;

  UserPhysiology? _lastSynced;

  @override
  void initState() {
    super.initState();
    _weightCtrl = TextEditingController();
    _heightCtrl = TextEditingController();
    _bodyFatCtrl = TextEditingController();
    _albuminCtrl = TextEditingController();
    _baselineShbgCtrl = TextEditingController();
    _syncFromEngine(widget.ctrl.engine.physiology);
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _heightCtrl.dispose();
    _bodyFatCtrl.dispose();
    _albuminCtrl.dispose();
    _baselineShbgCtrl.dispose();
    super.dispose();
  }

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : double.parse(v.toStringAsFixed(2)).toString();

  void _syncFromEngine(UserPhysiology phys) {
    if (_lastSynced == phys) return;
    _lastSynced = phys;
    _weightCtrl.text = _fmtNum(phys.safeWeightKg);
    _heightCtrl.text =
        phys.validHeightCm != null ? _fmtNum(phys.validHeightCm!) : '';
    _bodyFatCtrl.text = phys.validBodyFatPercent != null
        ? _fmtNum(phys.validBodyFatPercent!)
        : '';
    _albuminCtrl.text = (phys.validAlbuminGL - kDefaultAlbuminGL).abs() > 1e-6
        ? _fmtNum(phys.validAlbuminGL)
        : '';
    _baselineShbgCtrl.text = phys.validBaselineShbgNmolL != null
        ? _fmtNum(phys.validBaselineShbgNmolL!)
        : '';
  }

  UserPhysiology _buildDraftPreview(UserPhysiology current) {
    final w = double.tryParse(_weightCtrl.text.trim());
    final h = double.tryParse(_heightCtrl.text.trim());
    final bf = double.tryParse(_bodyFatCtrl.text.trim());
    final alb = double.tryParse(_albuminCtrl.text.trim());
    final shbg = double.tryParse(_baselineShbgCtrl.text.trim());

    return current.copyWith(
      weightKg: (w != null && w.isFinite && w >= 10 && w <= 400)
          ? w
          : current.safeWeightKg,
      heightCm: (h != null && h.isFinite && h >= 80 && h <= 260) ? h : null,
      bodyFatPercent: (bf != null && bf.isFinite && bf >= 3 && bf <= 70)
          ? bf
          : null,
      albuminGL: (alb != null && alb.isFinite && alb >= 15 && alb <= 65)
          ? alb
          : kDefaultAlbuminGL,
      baselineShbgNmolL:
          (shbg != null && shbg.isFinite && shbg >= 5 && shbg <= 300)
          ? shbg
          : null,
    );
  }

  Future<void> _save() async {
    final ctrl = widget.ctrl;
    final pMsg = ctrl.messages.physiologyShbg;
    final tr = ctrl.messages.settings.toasts;

    final w = double.tryParse(_weightCtrl.text.trim());
    if (w == null || !w.isFinite || w < 10 || w > 400) {
      ctrl.toast.show(tr.weightInvalid, tone: VlToastTone.error);
      return;
    }

    final hText = _heightCtrl.text.trim();
    double? heightCm;
    if (hText.isNotEmpty) {
      final h = double.tryParse(hText);
      if (h == null || !h.isFinite || h < 80 || h > 260) {
        ctrl.toast.show(pMsg.invalidHeightToast, tone: VlToastTone.error);
        return;
      }
      heightCm = h;
    }

    final bfText = _bodyFatCtrl.text.trim();
    double? bodyFatPct;
    if (bfText.isNotEmpty) {
      final bf = double.tryParse(bfText);
      if (bf == null || !bf.isFinite || bf < 3 || bf > 70) {
        ctrl.toast.show(pMsg.invalidBodyFatToast, tone: VlToastTone.error);
        return;
      }
      bodyFatPct = bf;
    }

    final albText = _albuminCtrl.text.trim();
    var albuminGL = kDefaultAlbuminGL;
    if (albText.isNotEmpty) {
      final alb = double.tryParse(albText);
      if (alb == null || !alb.isFinite || alb < 15 || alb > 65) {
        ctrl.toast.show(pMsg.invalidAlbuminToast, tone: VlToastTone.error);
        return;
      }
      albuminGL = alb;
    }

    final shbgText = _baselineShbgCtrl.text.trim();
    double? baselineShbg;
    if (shbgText.isNotEmpty) {
      final shbg = double.tryParse(shbgText);
      if (shbg == null || !shbg.isFinite || shbg < 5 || shbg > 300) {
        ctrl.toast.show(
          pMsg.invalidBaselineShbgToast,
          tone: VlToastTone.error,
        );
        return;
      }
      baselineShbg = shbg;
    }

    final next = ctrl.engine.physiology.copyWith(
      weightKg: w,
      heightCm: heightCm,
      bodyFatPercent: bodyFatPct,
      albuminGL: albuminGL,
      baselineShbgNmolL: baselineShbg,
    );
    _lastSynced = next;
    await ctrl.engine.setPhysiology(next);
    ctrl.toast.show(pMsg.savedToast, tone: VlToastTone.success);
  }

  Future<void> _resetOptional() async {
    final ctrl = widget.ctrl;
    final pMsg = ctrl.messages.physiologyShbg;
    final curW =
        double.tryParse(_weightCtrl.text.trim()) ?? ctrl.engine.weight;
    final safeW = (curW.isFinite && curW >= 10 && curW <= 400)
        ? curW
        : ctrl.engine.weight;
    final next = ctrl.engine.physiology.copyWith(
      weightKg: safeW,
      heightCm: null,
      bodyFatPercent: null,
      albuminGL: kDefaultAlbuminGL,
      baselineShbgNmolL: null,
    );
    _heightCtrl.clear();
    _bodyFatCtrl.clear();
    _albuminCtrl.clear();
    _baselineShbgCtrl.clear();
    _lastSynced = next;
    await ctrl.engine.setPhysiology(next);
    ctrl.toast.show(pMsg.savedToast, tone: VlToastTone.info);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final t = context.vl;
    final scale = context.vlScale;
    final pMsg = ctrl.messages.physiologyShbg;

    _syncFromEngine(ctrl.engine.physiology);
    final preview = _buildDraftPreview(ctrl.engine.physiology);
    final hasAnyOptional =
        preview.validHeightCm != null ||
        preview.validBodyFatPercent != null ||
        (preview.validAlbuminGL - kDefaultAlbuminGL).abs() > 1e-6 ||
        preview.validBaselineShbgNmolL != null ||
        _heightCtrl.text.trim().isNotEmpty ||
        _bodyFatCtrl.text.trim().isNotEmpty ||
        _albuminCtrl.text.trim().isNotEmpty ||
        _baselineShbgCtrl.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _LabeledNumField(
                inputKey: const ValueKey('settings-weight-input'),
                label: pMsg.weightKgLabel,
                controller: _weightCtrl,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _LabeledNumField(
                inputKey: const ValueKey('settings-height-input'),
                label: pMsg.heightCmLabel,
                placeholder: pMsg.heightCmPlaceholder,
                controller: _heightCtrl,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _LabeledNumField(
                inputKey: const ValueKey('settings-body-fat-input'),
                label: pMsg.bodyFatPctLabel,
                placeholder: pMsg.bodyFatPctPlaceholder,
                controller: _bodyFatCtrl,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
            ),
            const SizedBox(width: 8),
            VlButton(
              key: const ValueKey('settings-physiology-save-btn'),
              variant: VlButtonVariant.primary,
              shape: VlButtonShape.morph,
              onPressed: _save,
              child: Text(pMsg.saveBtn),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (preview.hasBodyComposition)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (preview.bmi != null)
                VlPillBadge(
                  key: const ValueKey('settings-bmi-badge'),
                  label: pMsg.bmiChip(preview.bmi!),
                  backgroundColor: t.primary.base.withValues(alpha: 0.14),
                  textColor: t.primary.base,
                  fontSize: scale.fontXs,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                ),
              if (preview.leanBodyMassKg != null &&
                  preview.effectiveBodyFatPercent != null)
                VlPillBadge(
                  key: const ValueKey('settings-lbm-badge'),
                  label: pMsg.lbmChip(
                    preview.leanBodyMassKg!,
                    preview.effectiveBodyFatPercent!,
                    estimated: preview.isBodyFatEstimated,
                  ),
                  backgroundColor: t.bgChip,
                  textColor: t.textSecondary,
                  fontSize: scale.fontXs,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                ),
              if (preview.bsaM2 != null)
                VlPillBadge(
                  label: pMsg.bsaChip(preview.bsaM2!),
                  backgroundColor: t.bgChip,
                  textColor: t.textSecondary,
                  fontSize: scale.fontXs,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                ),
            ],
          )
        else
          Text(
            pMsg.weightOnlyModeHint,
            style: TextStyle(
              color: t.textMuted,
              fontSize: scale.fontXs,
              height: 1.4,
            ),
          ),
        const SizedBox(height: 6),
        VlAccordion(
          title: pMsg.hormoneBaselineToggle,
          defaultOpen:
              (ctrl.engine.physiology.validAlbuminGL - kDefaultAlbuminGL).abs() >
                  1e-6 ||
              ctrl.engine.physiology.validBaselineShbgNmolL != null,
          transparent: true,
          bordered: false,
          headerPadding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  pMsg.sectionHint,
                  style: TextStyle(
                    color: t.textMuted,
                    fontSize: scale.fontXs,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _LabeledNumField(
                        inputKey: const ValueKey('settings-albumin-input'),
                        label: pMsg.albuminLabel,
                        placeholder: pMsg.albuminPlaceholder,
                        controller: _albuminCtrl,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _save(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _LabeledNumField(
                        inputKey: const ValueKey('settings-baseline-shbg-input'),
                        label: pMsg.baselineShbgLabel,
                        placeholder: pMsg.baselineShbgPlaceholder,
                        controller: _baselineShbgCtrl,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _save(),
                      ),
                    ),
                  ],
                ),
                if (hasAnyOptional) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: VlButton(
                      key: const ValueKey('settings-physiology-reset-btn'),
                      variant: VlButtonVariant.ghost,
                      size: VlButtonSize.sm,
                      shape: VlButtonShape.morph,
                      onPressed: _resetOptional,
                      child: Text(pMsg.clearOptionalBtn),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LabeledNumField extends StatelessWidget {
  const _LabeledNumField({
    required this.inputKey,
    required this.label,
    this.placeholder,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
  });

  final Key inputKey;
  final String label;
  final String? placeholder;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final t = context.vl;
    final scale = context.vlScale;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: t.textSecondary,
              fontSize: scale.fontXs,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        VlInput(
          key: inputKey,
          controller: controller,
          placeholder: placeholder,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      ],
    );
  }
}
