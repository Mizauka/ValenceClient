import 'package:valance_ui/valance_ui.dart';

/// Four-locale UI messages for body-composition PK/PD physiology settings and
/// E2 HRT dynamic SHBG / Vermeulen free estradiol prediction displays.
class PhysiologyShbgMessages {
  const PhysiologyShbgMessages({
    required this.sectionTitle,
    required this.sectionHint,
    required this.weightKgLabel,
    required this.heightCmLabel,
    required this.heightCmPlaceholder,
    required this.bodyFatPctLabel,
    required this.bodyFatPctPlaceholder,
    required this.hormoneBaselineToggle,
    required this.albuminLabel,
    required this.albuminPlaceholder,
    required this.baselineShbgLabel,
    required this.baselineShbgPlaceholder,
    required this.saveBtn,
    required this.clearOptionalBtn,
    required this.bmiChip,
    required this.lbmChip,
    required this.lbmEstimatedSuffix,
    required this.bsaChip,
    required this.weightOnlyModeHint,
    required this.savedToast,
    required this.invalidHeightToast,
    required this.invalidBodyFatToast,
    required this.invalidAlbuminToast,
    required this.invalidBaselineShbgToast,
    required this.shbgCardTitle,
    required this.shbgPredictedLabel,
    required this.shbgSteadyStateHint,
    required this.freeE2Label,
    required this.bioavailableE2Label,
    required this.labAnchoredBadge,
    required this.e2CalibratedBadge,
    required this.routeOralFirstPassTag,
    required this.routeMixedFirstPassTag,
    required this.routeParenteralTag,
    required this.bmiAdjustedTag,
    required this.shbgDisclaimer,
  });

  final String sectionTitle;
  final String sectionHint;
  final String weightKgLabel;
  final String heightCmLabel;
  final String heightCmPlaceholder;
  final String bodyFatPctLabel;
  final String bodyFatPctPlaceholder;
  final String hormoneBaselineToggle;
  final String albuminLabel;
  final String albuminPlaceholder;
  final String baselineShbgLabel;
  final String baselineShbgPlaceholder;
  final String saveBtn;
  final String clearOptionalBtn;
  final String Function(double bmi) bmiChip;
  final String Function(double lbmKg, double bfPct, {required bool estimated})
  lbmChip;
  final String lbmEstimatedSuffix;
  final String Function(double bsaM2) bsaChip;
  final String weightOnlyModeHint;
  final String savedToast;
  final String invalidHeightToast;
  final String invalidBodyFatToast;
  final String invalidAlbuminToast;
  final String invalidBaselineShbgToast;

  final String shbgCardTitle;
  final String shbgPredictedLabel;
  final String Function(double steadyShbg) shbgSteadyStateHint;
  final String freeE2Label;
  final String bioavailableE2Label;
  final String labAnchoredBadge;
  final String e2CalibratedBadge;
  final String routeOralFirstPassTag;
  final String Function(int pct) routeMixedFirstPassTag;
  final String routeParenteralTag;
  final String Function(double factor) bmiAdjustedTag;
  final String shbgDisclaimer;
}

final Map<VlLocale, PhysiologyShbgMessages> kPhysiologyShbgMessages = {
  VlLocale.en: PhysiologyShbgMessages(
    sectionTitle: 'Body Composition & Physiology',
    sectionHint:
        'Height (BMI) and body fat % refine hydrophilic vs. lipophilic Vd/CL scaling and SHBG baseline. Leave optional fields blank to keep classic weight-only PK.',
    weightKgLabel: 'Weight (kg)',
    heightCmLabel: 'Height (cm)',
    heightCmPlaceholder: 'Optional (e.g. 170)',
    bodyFatPctLabel: 'Body Fat (%)',
    bodyFatPctPlaceholder: 'Optional (auto from BMI)',
    hormoneBaselineToggle: 'Hormone Binding Baseline (Optional)',
    albuminLabel: 'Albumin (g/L)',
    albuminPlaceholder: '43.0',
    baselineShbgLabel: 'Baseline SHBG (nmol/L)',
    baselineShbgPlaceholder: 'Auto',
    saveBtn: 'Save Profile',
    clearOptionalBtn: 'Reset Optional',
    bmiChip: (bmi) => 'BMI ${bmi.toStringAsFixed(1)}',
    lbmChip: (lbmKg, bfPct, {required bool estimated}) =>
        'LBM ${lbmKg.toStringAsFixed(1)} kg · BF ${bfPct.toStringAsFixed(0)}%${estimated ? ' (est.)' : ''}',
    lbmEstimatedSuffix: '(est.)',
    bsaChip: (bsaM2) => 'BSA ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint: 'Weight-only PK mode active (add height or body fat % to enable body-composition scaling)',
    savedToast: 'Body composition profile saved and PK/PD updated',
    invalidHeightToast: 'Height must be between 80 and 260 cm',
    invalidBodyFatToast: 'Body fat must be between 3% and 70%',
    invalidAlbuminToast: 'Albumin must be between 15 and 65 g/L',
    invalidBaselineShbgToast: 'Baseline SHBG must be between 5 and 300 nmol/L',
    shbgCardTitle: 'E2 HRT SHBG & Free Estradiol',
    shbgPredictedLabel: 'Predicted SHBG',
    shbgSteadyStateHint: (ss) => 'Steady-state ~${ss.toStringAsFixed(0)} nmol/L',
    freeE2Label: 'Free E2',
    bioavailableE2Label: 'Bioavailable E2',
    labAnchoredBadge: 'SHBG lab-anchored',
    e2CalibratedBadge: 'Calibrated E2',
    routeOralFirstPassTag: 'Oral hepatic first-pass',
    routeMixedFirstPassTag: (pct) => 'Partial hepatic ($pct% swallowed)',
    routeParenteralTag: 'Parenteral systemic',
    bmiAdjustedTag: (f) => 'BMI SHBG ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        'Theoretical Vermeulen equilibrium & 7-day SHBG turnover trend (not a clinical diagnosis). Log an SHBG lab result to anchor.',
  ),
  VlLocale.zhTW: PhysiologyShbgMessages(
    sectionTitle: '體重與體成分（PK/PD 生理參數）',
    sectionHint:
        '填寫身高（BMI）或體脂率後，系統將依親水/親脂特性精細縮放分布容積與清除率，並動態修飾 SHBG 基線；留空則保持純體重相容算法。',
    weightKgLabel: '體重 (kg)',
    heightCmLabel: '身高 (cm)',
    heightCmPlaceholder: '選填（如 170）',
    bodyFatPctLabel: '體脂率 (%)',
    bodyFatPctPlaceholder: '選填（預設依 BMI 估算）',
    hormoneBaselineToggle: '激素結合基線參數（選填）',
    albuminLabel: '血清白蛋白 (g/L)',
    albuminPlaceholder: '43.0',
    baselineShbgLabel: '基線 SHBG (nmol/L)',
    baselineShbgPlaceholder: '自動估算',
    saveBtn: '儲存檔案',
    clearOptionalBtn: '清除選填',
    bmiChip: (bmi) => 'BMI ${bmi.toStringAsFixed(1)}',
    lbmChip: (lbmKg, bfPct, {required bool estimated}) =>
        '去脂體重 ${lbmKg.toStringAsFixed(1)} kg · 體脂 ${bfPct.toStringAsFixed(0)}%${estimated ? '（估算）' : ''}',
    lbmEstimatedSuffix: '（估算）',
    bsaChip: (bsaM2) => '體表面積 ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint: '目前為純體重 PK 模式（補充身高或體脂率可啟用體成分縮放）',
    savedToast: '生理與體成分檔案已儲存，已重算 PK/PD',
    invalidHeightToast: '身高須介於 80 – 260 cm 之間',
    invalidBodyFatToast: '體脂率須介於 3% – 70% 之間',
    invalidAlbuminToast: '血清白蛋白須介於 15 – 65 g/L 之間',
    invalidBaselineShbgToast: '基線 SHBG 須介於 5 – 300 nmol/L 之間',
    shbgCardTitle: 'E2 HRT · SHBG 與游離雌二醇預測',
    shbgPredictedLabel: '預測 SHBG',
    shbgSteadyStateHint: (ss) => '穩態趨勢約 ${ss.toStringAsFixed(0)} nmol/L',
    freeE2Label: '游離 E2',
    bioavailableE2Label: '生物可利用 E2',
    labAnchoredBadge: '已用 SHBG 化驗錨定',
    e2CalibratedBadge: '已校準 E2',
    routeOralFirstPassTag: '口服肝首過誘導',
    routeMixedFirstPassTag: (pct) => '混合途徑（吞嚥首過 $pct%）',
    routeParenteralTag: '非口服全身途徑',
    bmiAdjustedTag: (f) => 'BMI 基線係數 ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        '基於 Vermeulen 游離平衡與 7 天 SHBG 周轉動力的理論趨勢估算，非臨床診斷；錄入 SHBG 血檢可自動錨定校準。',
  ),
  VlLocale.ja: PhysiologyShbgMessages(
    sectionTitle: '体組成と生理プロファイル',
    sectionHint:
        '身長（BMI）や体脂肪率を入力すると、親水性/脂溶性に応じた分布容積・クリアランス補正および SHBG ベースライン調整が有効になります。未入力時は従来の体重基準で計算します。',
    weightKgLabel: '体重 (kg)',
    heightCmLabel: '身長 (cm)',
    heightCmPlaceholder: '任意（例: 170）',
    bodyFatPctLabel: '体脂肪率 (%)',
    bodyFatPctPlaceholder: '任意（BMI から自動推定）',
    hormoneBaselineToggle: 'ホルモン結合ベースライン（任意）',
    albuminLabel: 'アルブミン (g/L)',
    albuminPlaceholder: '43.0',
    baselineShbgLabel: '基準 SHBG (nmol/L)',
    baselineShbgPlaceholder: '自動推定',
    saveBtn: '保存',
    clearOptionalBtn: '任意項目をクリア',
    bmiChip: (bmi) => 'BMI ${bmi.toStringAsFixed(1)}',
    lbmChip: (lbmKg, bfPct, {required bool estimated}) =>
        '除脂肪体重 ${lbmKg.toStringAsFixed(1)} kg · 体脂肪 ${bfPct.toStringAsFixed(0)}%${estimated ? '（推定）' : ''}',
    lbmEstimatedSuffix: '（推定）',
    bsaChip: (bsaM2) => 'BSA ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint: '体重のみの PK モード（身長または体脂肪率の入力で体組成補正が有効になります）',
    savedToast: '体組成プロファイルを保存し PK/PD を再計算しました',
    invalidHeightToast: '身長は 80〜260 cm の範囲で入力してください',
    invalidBodyFatToast: '体脂肪率は 3〜70% の範囲で入力してください',
    invalidAlbuminToast: 'アルブミンは 15〜65 g/L の範囲で入力してください',
    invalidBaselineShbgToast: '基準 SHBG は 5〜300 nmol/L の範囲で入力してください',
    shbgCardTitle: 'E2 HRT · SHBG と遊離エストラジオール予測',
    shbgPredictedLabel: '予測 SHBG',
    shbgSteadyStateHint: (ss) => '定常状態予測 約 ${ss.toStringAsFixed(0)} nmol/L',
    freeE2Label: '遊離 E2',
    bioavailableE2Label: '生物学的利用可能 E2',
    labAnchoredBadge: 'SHBG 検査値アンカー済み',
    e2CalibratedBadge: 'E2 校正済み',
    routeOralFirstPassTag: '経口初回通過誘導',
    routeMixedFirstPassTag: (pct) => '複合経路（嚥下分 $pct%）',
    routeParenteralTag: '非経口（注射・経皮）',
    bmiAdjustedTag: (f) => 'BMI 補正 ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        'Vermeulen 平衡式と 7 日間 SHBG 代謝回転による理論傾向推定であり、臨床診断ではありません。SHBG 検査値を記録すると自動補正されます。',
  ),
  VlLocale.zhCN: PhysiologyShbgMessages(
    sectionTitle: '体重与体成分（PK/PD 生理参数）',
    sectionHint:
        '填写身高（BMI）或体脂率后，引擎将按亲水/亲脂特性精细缩放分布容积与清除率，并动态修饰 SHBG 基线；留空则保持纯体重兼容算法。',
    weightKgLabel: '体重 (kg)',
    heightCmLabel: '身高 (cm)',
    heightCmPlaceholder: '选填（如 170）',
    bodyFatPctLabel: '体脂率 (%)',
    bodyFatPctPlaceholder: '选填（默认按 BMI 估算）',
    hormoneBaselineToggle: '激素结合基线参数（选填）',
    albuminLabel: '血清白蛋白 (g/L)',
    albuminPlaceholder: '43.0',
    baselineShbgLabel: '基线 SHBG (nmol/L)',
    baselineShbgPlaceholder: '自动估算',
    saveBtn: '保存档案',
    clearOptionalBtn: '清除选填',
    bmiChip: (bmi) => 'BMI ${bmi.toStringAsFixed(1)}',
    lbmChip: (lbmKg, bfPct, {required bool estimated}) =>
        '去脂体重 ${lbmKg.toStringAsFixed(1)} kg · 体脂 ${bfPct.toStringAsFixed(0)}%${estimated ? '（估算）' : ''}',
    lbmEstimatedSuffix: '（估算）',
    bsaChip: (bsaM2) => '体表面积 ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint: '当前为纯体重 PK 模式（补充身高或体脂率可启用体成分缩放）',
    savedToast: '生理与体成分档案已保存，已重算 PK/PD',
    invalidHeightToast: '身高须介于 80 – 260 cm 之间',
    invalidBodyFatToast: '体脂率须介于 3% – 70% 之间',
    invalidAlbuminToast: '血清白蛋白须介于 15 – 65 g/L 之间',
    invalidBaselineShbgToast: '基线 SHBG 须介于 5 – 300 nmol/L 之间',
    shbgCardTitle: 'E2 HRT · SHBG 与游离雌二醇预测',
    shbgPredictedLabel: '预测 SHBG',
    shbgSteadyStateHint: (ss) => '稳态趋势约 ${ss.toStringAsFixed(0)} nmol/L',
    freeE2Label: '游离 E2',
    bioavailableE2Label: '生物可利用 E2',
    labAnchoredBadge: '已用 SHBG 化验锚定',
    e2CalibratedBadge: '已校准 E2',
    routeOralFirstPassTag: '口服肝首过诱导',
    routeMixedFirstPassTag: (pct) => '混合途径（吞咽首过 $pct%）',
    routeParenteralTag: '非口服全身途径',
    bmiAdjustedTag: (f) => 'BMI 基线系数 ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        '基于 Vermeulen 游离平衡与 7 天 SHBG 周转动力的理论趋势估算，非临床诊断；录入 SHBG 血检可自动锚定校准。',
  ),
};

PhysiologyShbgMessages getPhysiologyShbgMessages(VlLocale locale) =>
    kPhysiologyShbgMessages[locale] ?? kPhysiologyShbgMessages[VlLocale.zhCN]!;
