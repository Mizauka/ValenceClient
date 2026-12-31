import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:valance_ui/valance_ui.dart';

import '../../../i18n/i18n.dart';
import '../../../state/app_preferences_store.dart';
import '../../../state/app_scope.dart';
import '../../widgets/custom_drug_sets_panel.dart';
import '../../widgets/emergency_help_sheet.dart';

/// Full-screen, sharp-corner first-launch & version-upgrade setup wizard:
/// 1. General Disclaimer (full-screen, mandatory before entering the app)
/// 2. Theme & Appearance (language, light/dark/system, accent, palette)
/// 3. Usage Focus / Tendency (Hybrid vs Mood)
/// 4. Feature Toggles (home style, timeline cards, effect/tolerance, auto-deduct)
/// 5. Drug Libraries (optional: add via repository URL / ZIP / JSON, or start empty)
class OnboardingFlowView extends StatefulWidget {
  const OnboardingFlowView({super.key});

  @override
  State<OnboardingFlowView> createState() => _OnboardingFlowViewState();
}

class _OnboardingFlowViewState extends State<OnboardingFlowView> {
  int _step = 0;
  int _direction = 1;

  int _totalStepsFor(AppPreferencesStore prefs) =>
      prefs.isFeelingsOnlyMode ? 4 : 5;

  void _goToStep(int next, int totalSteps) {
    final clamped = next.clamp(0, totalSteps - 1);
    if (clamped == _step) return;
    setState(() {
      _direction = clamped > _step ? 1 : -1;
      _step = clamped;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ValenceScope.of(context);
    final t = context.vl;
    final scale = context.vlScale;

    return ListenableBuilder(
      listenable: Listenable.merge([
        ctrl.locale,
        ctrl.theme,
        ctrl.prefs,
      ]),
      builder: (context, _) {
        final msg = ctrl.messages;
        final oi = msg.onboardingInventory;
        final isFeelingsOnly = ctrl.prefs.isFeelingsOnlyMode;
        final totalSteps = _totalStepsFor(ctrl.prefs);
        final activeStep = _step.clamp(0, totalSteps - 1);
        final stepTitles = [
          oi.stepDisclaimerTitle,
          oi.stepThemeTitle,
          oi.stepFocusTitle,
          oi.stepFeaturesTitle,
          if (!isFeelingsOnly) oi.stepLibrariesTitle,
        ];
        final safePad = MediaQuery.paddingOf(context);
        final isCompact = MediaQuery.sizeOf(context).width < 640;
        final horizontalPad = isCompact ? 16.0 : 28.0;

        return ColoredBox(
          key: const ValueKey('valence-onboarding-flow'),
          color: t.bgBase,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top sharp step header
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPad,
                      safePad.top + 14,
                      horizontalPad,
                      12,
                    ),
                    decoration: BoxDecoration(
                      color: t.bgSurface,
                      border: Border(
                        bottom: BorderSide(color: t.dividerHairline),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              color: t.primary.base,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'VALENCE · ${oi.onboardingBrandTag}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: t.textMuted,
                                  fontSize: scale.fontXs,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              oi.stepCounter(activeStep + 1, totalSteps),
                              style: TextStyle(
                                color: t.primary.text,
                                fontSize: scale.fontXs,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          stepTitles[activeStep],
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: scale.isPhone ? 20 : 22,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (var i = 0; i < totalSteps; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: Container(
                                  height: 3,
                                  color: i <= activeStep
                                      ? t.primary.base
                                      : t.dividerHairline,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Step content
                  Expanded(
                    child: VlTransitionSwitcher(
                      activeKey: 'onboarding-step-$activeStep',
                      direction: _direction,
                      preset: VlTransitionPreset.slideFadeH,
                      child: VlScrollArea(
                        key: ValueKey('onboarding-scroll-$activeStep'),
                        padding: EdgeInsets.fromLTRB(
                          horizontalPad,
                          16,
                          horizontalPad,
                          24,
                        ),
                        child: switch (activeStep) {
                          0 => _buildDisclaimerStep(context, ctrl),
                          1 => _buildThemeStep(context, ctrl),
                          2 => _buildFocusStep(context, ctrl),
                          3 => _buildFeaturesStep(context, ctrl),
                          _ => _buildLibrariesStep(context, ctrl),
                        },
                      ),
                    ),
                  ),

                  // Bottom sharp navigation bar
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPad,
                      12,
                      horizontalPad,
                      safePad.bottom + 14,
                    ),
                    decoration: BoxDecoration(
                      color: t.bgSurface,
                      border: Border(
                        top: BorderSide(color: t.dividerHairline),
                      ),
                    ),
                    child: _buildFooterActions(
                      context,
                      ctrl,
                      activeStep: activeStep,
                      totalSteps: totalSteps,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFooterActions(
    BuildContext context,
    ValenceAppController ctrl, {
    required int activeStep,
    required int totalSteps,
  }) {
    final msg = ctrl.messages;
    final oi = msg.onboardingInventory;

    if (activeStep == 0) {
      return VlButton(
        key: const ValueKey('onboarding-accept-disclaimer-btn'),
        variant: VlButtonVariant.primary,
        size: VlButtonSize.lg,
        block: true,
        icon: 'check',
        onPressed: () {
          ctrl.prefs.acceptDisclaimer();
          _goToStep(1, totalSteps);
        },
        child: Text(msg.disclaimer.generalAcceptBtn),
      );
    }

    return Row(
      children: [
        VlButton(
          key: const ValueKey('onboarding-back-btn'),
          variant: VlButtonVariant.neutral,
          size: VlButtonSize.md,
          icon: 'chevron-left',
          onPressed: () => _goToStep(activeStep - 1, totalSteps),
          child: Text(oi.backBtn),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: activeStep < totalSteps - 1
              ? VlButton(
                  key: const ValueKey('onboarding-next-btn'),
                  variant: VlButtonVariant.primary,
                  size: VlButtonSize.md,
                  block: true,
                  onPressed: () => _goToStep(activeStep + 1, totalSteps),
                  child: Text(oi.nextBtn),
                )
              : VlButton(
                  key: const ValueKey('onboarding-finish-btn'),
                  variant: VlButtonVariant.primary,
                  size: VlButtonSize.md,
                  block: true,
                  icon: 'check',
                  onPressed: ctrl.prefs.completeOnboarding,
                  child: Text(oi.finishBtn),
                ),
        ),
      ],
    );
  }

  Widget _buildDisclaimerStep(
    BuildContext context,
    ValenceAppController ctrl,
  ) {
    final t = context.vl;
    final scale = context.vlScale;
    final dMsg = ctrl.messages.disclaimer;
    final oi = ctrl.messages.onboardingInventory;

    return Column(
      key: const ValueKey('onboarding-step-disclaimer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Language quick-switch on Step 1 so non-Chinese users can switch immediately
        Row(
          children: [
            Expanded(
              child: Text(
                dMsg.generalSubtitle,
                style: TextStyle(
                  color: t.textSecondary,
                  fontSize: scale.fontBase,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        VlSelect<VlLocalePreference>(
          key: const ValueKey('onboarding-step1-locale-select'),
          value: ctrl.locale.preference,
          options: [
            for (final o in ctrl.locale.localeOptions)
              VlSelectOption(value: o.value, label: o.label),
          ],
          onChanged: ctrl.locale.setLocale,
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < dMsg.generalPoints.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Container(
            color: t.bgSurface,
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            child: Text(
              dMsg.generalPoints[i],
              style: TextStyle(
                color: t.textPrimary,
                fontSize: scale.fontSm,
                height: 1.55,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        VlButton(
          variant: VlButtonVariant.outline,
          size: VlButtonSize.md,
          block: true,
          icon: 'phone',
          onPressed: () => unawaited(showEmergencyHelpSheet(context)),
          child: Text(oi.emergencyHotlineBtn),
        ),
      ],
    );
  }

  Widget _buildThemeStep(BuildContext context, ValenceAppController ctrl) {
    final t = context.vl;
    final scale = context.vlScale;
    final sMsg = ctrl.messages.settings;
    final oi = ctrl.messages.onboardingInventory;

    return Column(
      key: const ValueKey('onboarding-step-theme'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          oi.themeSubtitle,
          style: TextStyle(
            color: t.textSecondary,
            fontSize: scale.fontSm,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        _SectionLabel(sMsg.themeModeLabel),
        VlSegmentedControl<VlThemePreference>(
          key: const ValueKey('onboarding-theme-mode-seg'),
          value: ctrl.theme.themePreference,
          variant: VlSegmentVariant.morphGrid,
          columns: 3,
          options: [
            VlSegmentOption(
              value: VlThemePreference.system,
              label: sMsg.themeSystem,
            ),
            VlSegmentOption(
              value: VlThemePreference.light,
              label: sMsg.themeLight,
            ),
            VlSegmentOption(
              value: VlThemePreference.dark,
              label: sMsg.themeDark,
            ),
          ],
          onSelectWithOrigin: (pref, origin) =>
              ctrl.theme.setThemePreference(pref, origin: origin),
          onChanged: (_) {},
        ),
        const SizedBox(height: 16),
        _SectionLabel(sMsg.accentSwapLabel),
        VlSegmentedControl<VlAccentScheme>(
          key: const ValueKey('onboarding-accent-swap-seg'),
          value: ctrl.theme.accentScheme,
          variant: VlSegmentVariant.morphGrid,
          columns: 2,
          options: [
            VlSegmentOption(
              value: VlAccentScheme.standard,
              label: sMsg.accentDefault,
            ),
            VlSegmentOption(
              value: VlAccentScheme.swapped,
              label: sMsg.accentSwapped,
            ),
          ],
          onSelectWithOrigin: (acc, origin) =>
              ctrl.theme.setAccentScheme(acc, origin: origin),
          onChanged: (_) {},
        ),
        const SizedBox(height: 16),
        _SectionLabel(oi.paletteSectionLabel),
        Container(
          color: t.bgSurface,
          padding: const EdgeInsets.all(12),
          child: VlPalettePicker(
            themeController: ctrl.theme,
            locale: ctrl.locale.locale,
            compact: true,
          ),
        ),
      ],
    );
  }

  Widget _buildFocusStep(BuildContext context, ValenceAppController ctrl) {
    final t = context.vl;
    final scale = context.vlScale;
    final oi = ctrl.messages.onboardingInventory;
    final current = ctrl.prefs.usageFocus;

    return Column(
      key: const ValueKey('onboarding-step-focus'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          oi.focusSubtitle,
          style: TextStyle(
            color: t.textSecondary,
            fontSize: scale.fontSm,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 14),
        _FocusOptionCard(
          key: const ValueKey('onboarding-focus-comprehensive'),
          icon: 'sparkles',
          title: oi.focusComprehensiveTitle,
          description: oi.focusComprehensiveDesc,
          selected: current == UsageFocus.comprehensive,
          accentColor: t.primary.base,
          onTap: () => ctrl.prefs.setUsageFocus(UsageFocus.comprehensive),
        ),
        const SizedBox(height: 10),
        _FocusOptionCard(
          key: const ValueKey('onboarding-focus-feelings-only'),
          icon: 'compass',
          title: oi.focusFeelingsOnlyTitle,
          description: oi.focusFeelingsOnlyDesc,
          selected: current == UsageFocus.feelingsOnly,
          accentColor: t.secondary.base,
          onTap: () => ctrl.prefs.setUsageFocus(UsageFocus.feelingsOnly),
        ),
      ],
    );
  }

  Widget _buildFeaturesStep(BuildContext context, ValenceAppController ctrl) {
    final t = context.vl;
    final scale = context.vlScale;
    final tl = ctrl.messages.timelineHome;
    final ls = ctrl.messages.librarySafety;
    final oi = ctrl.messages.onboardingInventory;

    return Column(
      key: const ValueKey('onboarding-step-features'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          oi.featuresSubtitle,
          style: TextStyle(
            color: t.textSecondary,
            fontSize: scale.fontSm,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 14),
        _SectionLabel(tl.mobileHomeStyleLabel),
        VlSegmentedControl<MobileHomeStyle>(
          key: const ValueKey('onboarding-home-style-seg'),
          value: ctrl.prefs.mobileHomeStyle,
          variant: VlSegmentVariant.morphGrid,
          columns: 2,
          options: [
            VlSegmentOption(
              value: MobileHomeStyle.timeline,
              label: tl.mobileHomeStyleTimeline,
            ),
            VlSegmentOption(
              value: MobileHomeStyle.dashboard,
              label: tl.mobileHomeStyleDashboard,
            ),
          ],
          onChanged: ctrl.prefs.setMobileHomeStyle,
        ),
        const SizedBox(height: 14),
        _SharpFeatureToggleCard(
          switchKey: const ValueKey('onboarding-feat-state-notes'),
          icon: 'compass',
          accentColor: t.secondary.base,
          title: tl.toggleStateNotesTitle,
          description: tl.toggleStateNotesDesc,
          value: ctrl.prefs.timelineShowStateNotes,
          onChanged: ctrl.prefs.setTimelineShowStateNotes,
        ),
        if (!ctrl.prefs.isFeelingsOnlyMode) ...[
          const SizedBox(height: 8),
          _SharpFeatureToggleCard(
            switchKey: const ValueKey('onboarding-feat-tolerance-card'),
            icon: 'sparkles',
            accentColor: t.warning.base,
            title: tl.toggleToleranceCardTitle,
            description: tl.toggleToleranceCardDesc,
            value: ctrl.prefs.timelineShowToleranceCard,
            onChanged: ctrl.prefs.setTimelineShowToleranceCard,
          ),
          const SizedBox(height: 8),
          _SharpFeatureToggleCard(
            switchKey: const ValueKey('onboarding-feat-effect-curve'),
            icon: 'curve',
            accentColor: t.primary.base,
            title: ls.showEffectCurveTitle,
            description: ls.showEffectCurveDesc,
            value: ctrl.prefs.showEffectCurve,
            onChanged: ctrl.prefs.setShowEffectCurve,
          ),
          const SizedBox(height: 8),
          _SharpFeatureToggleCard(
            switchKey: const ValueKey('onboarding-feat-tol-attenuation'),
            icon: 'sliders',
            accentColor: t.info.base,
            title: ls.toleranceAttenuationTitle,
            description: ls.toleranceAttenuationDesc,
            value: ctrl.prefs.toleranceAttenuationEnabled,
            onChanged: ctrl.prefs.setToleranceAttenuationEnabled,
          ),
          const SizedBox(height: 8),
          _SharpFeatureToggleCard(
            switchKey: const ValueKey('onboarding-feat-auto-deduct'),
            icon: 'archive',
            accentColor: t.success.base,
            title: oi.autoDeductTitle,
            description: oi.autoDeductDesc,
            value: ctrl.prefs.inventoryAutoDeduct,
            onChanged: ctrl.prefs.setInventoryAutoDeduct,
          ),
        ],
      ],
    );
  }

  Widget _buildLibrariesStep(BuildContext context, ValenceAppController ctrl) {
    final t = context.vl;
    final scale = context.vlScale;
    final dlm = ctrl.messages.drugLibraries;

    return Column(
      key: const ValueKey('onboarding-step-libraries'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          dlm.onboardingLibrariesIntro,
          style: TextStyle(
            color: t.textSecondary,
            fontSize: scale.fontSm,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          color: t.bgSurface,
          padding: const EdgeInsets.all(14),
          child: DrugLibrariesPanel(ctrl: ctrl, hideTitle: true),
        ),
        const SizedBox(height: 10),
        Text(
          dlm.onboardingSkipHint,
          style: TextStyle(
            color: t.textMuted,
            fontSize: scale.fontXs,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.vl;
    final scale = context.vlScale;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: t.textSecondary,
          fontSize: scale.fontXs,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _FocusOptionCard extends StatelessWidget {
  const _FocusOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  final String icon;
  final String title;
  final String description;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.vl;
    final scale = context.vlScale;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: selected ? accentColor.withValues(alpha: 0.10) : t.bgSurface,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              color: (selected ? accentColor : t.textMuted).withValues(
                alpha: 0.14,
              ),
              child: Center(
                child: VlIcon(
                  icon,
                  size: 16,
                  color: selected ? accentColor : t.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: scale.fontBase,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(
                      color: t.textSecondary,
                      fontSize: scale.fontXs,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 20,
              height: 20,
              color: selected ? accentColor : t.bgChip,
              child: selected
                  ? Center(
                      child: VlIcon('check', size: 12, color: t.bgBase),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _SharpFeatureToggleCard extends StatelessWidget {
  const _SharpFeatureToggleCard({
    required this.switchKey,
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String icon;
  final Color accentColor;
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.vl;
    final scale = context.vlScale;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Container(
        color: t.bgSurface,
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              color: (value ? accentColor : t.textMuted).withValues(
                alpha: 0.12,
              ),
              child: Center(
                child: VlIcon(
                  icon,
                  size: 15,
                  color: value ? accentColor : t.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: scale.fontBase,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: TextStyle(
                      color: t.textSecondary,
                      fontSize: scale.fontXs,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            VlSwitch(key: switchKey, value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
