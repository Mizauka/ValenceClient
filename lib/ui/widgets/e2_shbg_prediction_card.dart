import 'package:material_ui/material_ui.dart';
import 'package:valance_ui/valance_ui.dart';

import '../../engine/index.dart';
import '../../i18n/i18n.dart';

/// Compact card presenting dynamic E2 HRT SHBG (`nmol/L`) and Vermeulen
/// Free / Bioavailable Estradiol predictions with route, BMI, and lab-anchor
/// status badges.
class E2ShbgPredictionCard extends StatelessWidget {
  const E2ShbgPredictionCard({
    super.key,
    required this.prediction,
    required this.messages,
    this.compact = false,
  });

  final E2ShbgPrediction prediction;
  final PhysiologyShbgMessages messages;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.vl;
    final scale = context.vlScale;

    final oralPct = (prediction.oralFirstPassFraction * 100).round();
    final routeLabel = oralPct >= 85
        ? messages.routeOralFirstPassTag
        : (oralPct <= 10
              ? messages.routeParenteralTag
              : messages.routeMixedFirstPassTag(oralPct));

    final showSteadyHint =
        (prediction.steadyStateShbgNmolL - prediction.currentShbgNmolL).abs() >=
        5.0;
    final showBmiTag = (prediction.adiposityShbgFactor - 1.0).abs() >= 0.03;

    return Container(
      key: const ValueKey('e2-shbg-prediction-card'),
      padding: EdgeInsets.all(compact ? 10 : 12),
      decoration: BoxDecoration(
        color: t.bgActivity,
        border: Border.all(color: t.dividerHairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                messages.shbgCardTitle,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: compact ? scale.fontSm : scale.fontMd,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (prediction.isLabAnchored)
                VlPillBadge(
                  label: messages.labAnchoredBadge,
                  backgroundColor: t.primary.base.withValues(alpha: 0.14),
                  textColor: t.primary.base,
                  fontSize: scale.fontXs,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                ),
              if (prediction.isE2Calibrated)
                VlPillBadge(
                  label: messages.e2CalibratedBadge,
                  backgroundColor: t.secondary.base.withValues(alpha: 0.14),
                  textColor: t.secondary.base,
                  fontSize: scale.fontXs,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 340;
              final metrics = [
                _ShbgMetricCell(
                  label: messages.shbgPredictedLabel,
                  value: '${prediction.currentShbgNmolL.toStringAsFixed(1)} nmol/L',
                  sub: showSteadyHint
                      ? messages.shbgSteadyStateHint(
                          prediction.steadyStateShbgNmolL,
                        )
                      : null,
                  accent: t.primary.base,
                ),
                _ShbgMetricCell(
                  label: messages.freeE2Label,
                  value: '${prediction.currentFreeE2PgMl.toStringAsFixed(2)} pg/mL',
                  sub: '${prediction.currentFreeE2Percent.toStringAsFixed(2)}%',
                  accent: t.secondary.base,
                ),
                _ShbgMetricCell(
                  label: messages.bioavailableE2Label,
                  value:
                      '${prediction.currentBioavailableE2PgMl.toStringAsFixed(1)} pg/mL',
                  sub:
                      '${prediction.currentBioavailableE2Percent.toStringAsFixed(1)}%',
                  accent: t.textSecondary,
                ),
              ];
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < metrics.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      metrics[i],
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < metrics.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: metrics[i]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              VlPillBadge(
                label: routeLabel,
                backgroundColor: t.bgChip,
                textColor: t.textSecondary,
                fontSize: scale.fontXs,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              ),
              if (showBmiTag)
                VlPillBadge(
                  label: messages.bmiAdjustedTag(
                    prediction.adiposityShbgFactor,
                  ),
                  backgroundColor: t.bgChip,
                  textColor: t.textSecondary,
                  fontSize: scale.fontXs,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            messages.shbgDisclaimer,
            style: TextStyle(
              color: t.textMuted,
              fontSize: scale.fontXs,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShbgMetricCell extends StatelessWidget {
  const _ShbgMetricCell({
    required this.label,
    required this.value,
    this.sub,
    required this.accent,
  });

  final String label;
  final String value;
  final String? sub;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final t = context.vl;
    final scale = context.vlScale;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: t.bgSurface,
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: t.textMuted,
              fontSize: scale.fontXs,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: t.textPrimary,
              fontSize: scale.fontSm,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 1),
            Text(
              sub!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.textSecondary,
                fontSize: scale.fontXs,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
