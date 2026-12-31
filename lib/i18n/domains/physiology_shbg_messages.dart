import 'package:valance_ui/valance_ui.dart';

import '../../engine/index.dart';

/// Four-locale UI messages for body-composition & developmental-age PK/PD
/// physiology settings and E2 HRT dynamic SHBG / Vermeulen free estradiol
/// prediction displays.
class PhysiologyShbgMessages {
  const PhysiologyShbgMessages({
    required this.sectionTitle,
    required this.sectionHint,
    required this.weightKgLabel,
    required this.heightCmLabel,
    required this.heightCmPlaceholder,
    required this.bodyFatPctLabel,
    required this.bodyFatPctPlaceholder,
    required this.ageLabel,
    required this.ageModeUnset,
    required this.ageModeExact,
    required this.ageModeBracket,
    required this.ageExactPlaceholder,
    required this.ageBracketLabel,
    required this.ageBracketPhysiologyNote,
    required this.ageChip,
    required this.ageClearanceChip,
    required this.hormoneBaselineToggle,
    required this.albuminLabel,
    required this.albuminPlaceholder,
    required this.baselineShbgLabel,
    required this.baselineShbgPlaceholder,
    required this.saveBtn,
    required this.clearOptionalBtn,
    required this.bmiChip,
    required this.lbmChip,
    required this.bsaChip,
    required this.weightOnlyModeHint,
    required this.savedToast,
    required this.invalidHeightToast,
    required this.invalidBodyFatToast,
    required this.invalidAgeToast,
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
    required this.ageAdjustedShbgTag,
    required this.shbgDisclaimer,
  });

  final String sectionTitle;
  final String sectionHint;
  final String weightKgLabel;
  final String heightCmLabel;
  final String heightCmPlaceholder;
  final String bodyFatPctLabel;
  final String bodyFatPctPlaceholder;
  final String ageLabel;
  final String ageModeUnset;
  final String ageModeExact;
  final String ageModeBracket;
  final String ageExactPlaceholder;
  final String Function(AgeBracket bracket) ageBracketLabel;
  final String Function(AgeBracket bracket) ageBracketPhysiologyNote;
  final String Function(
    double effectiveAge,
    AgeBracket bracket, {
    required bool fromBracket,
  })
  ageChip;
  final String Function(double renalFactor, double hepaticFactor)
  ageClearanceChip;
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
  final String Function(double bsaM2) bsaChip;
  final String weightOnlyModeHint;
  final String savedToast;
  final String invalidHeightToast;
  final String invalidBodyFatToast;
  final String invalidAgeToast;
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
  final String Function(double factor) ageAdjustedShbgTag;
  final String shbgDisclaimer;
}

String _fmtAgeNum(double age) => age == age.roundToDouble()
    ? '${age.round()}'
    : double.parse(age.toStringAsFixed(1)).toString();

String _enAgeBracketLabel(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '10–13 yr · Early Puberty',
  AgeBracket.lateAdolescence => '14–17 yr · Late Adolescence',
  AgeBracket.youngAdult => '18–25 yr · Young Adult',
  AgeBracket.primeAdult => '26–39 yr · Prime Adult',
  AgeBracket.midlife => '40–59 yr · Midlife',
  AgeBracket.olderAdult => '60–74 yr · Older Adult',
  AgeBracket.advancedAge => '75+ yr · Advanced Age',
};

String _enAgeStageShort(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => 'Early Puberty',
  AgeBracket.lateAdolescence => 'Late Adolescence',
  AgeBracket.youngAdult => 'Young Adult',
  AgeBracket.primeAdult => 'Prime Adult',
  AgeBracket.midlife => 'Midlife',
  AgeBracket.olderAdult => 'Older Adult',
  AgeBracket.advancedAge => 'Advanced Age',
};

String _enAgeBracketNote(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty =>
    'Tanner I–III peripubertal stage: elevated pre-adult SHBG, higher relative TBW and weight-normalized clearance.',
  AgeBracket.lateAdolescence =>
    'Mid-to-late puberty: CYP enzymes and renal GFR approach peak adult capacity as SHBG converges downward.',
  AgeBracket.youngAdult =>
    'Somatic & organ peak: epiphyseal fusion complete, peak GFR/hepatic perfusion, prefrontal maturation through ~25 yr.',
  AgeBracket.primeAdult =>
    'PopPK adult steady-state reference plateau (30 yr anchor = 1.0 across renal, hepatic, and SHBG curves).',
  AgeBracket.midlife =>
    'Metabolic transition: gradual sarcopenia at constant BMI, linear GFR & hepatic blood-flow decline, gentle SHBG rise.',
  AgeBracket.olderAdult =>
    'Early geriatric physiology: renal GFR reserve ~25–35% below peak, lower Phase I hepatic clearance and TBW.',
  AgeBracket.advancedAge =>
    'Advanced age: markedly lower renal & hepatic perfusion reserve, higher hydrophilic peaks, longer lipophilic half-life.',
};

String _zhTwAgeBracketLabel(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '10–13 歲 · 青春早期',
  AgeBracket.lateAdolescence => '14–17 歲 · 青春中後期',
  AgeBracket.youngAdult => '18–25 歲 · 青年成熟期',
  AgeBracket.primeAdult => '26–39 歲 · 成年穩定期',
  AgeBracket.midlife => '40–59 歲 · 中年過渡期',
  AgeBracket.olderAdult => '60–74 歲 · 老年早期',
  AgeBracket.advancedAge => '75+ 歲 · 高齡期',
};

String _zhTwAgeStageShort(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '青春早期',
  AgeBracket.lateAdolescence => '青春中後期',
  AgeBracket.youngAdult => '青年成熟期',
  AgeBracket.primeAdult => '成年穩定期',
  AgeBracket.midlife => '中年過渡期',
  AgeBracket.olderAdult => '老年早期',
  AgeBracket.advancedAge => '高齡期',
};

String _zhTwAgeBracketNote(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty =>
    'Tanner I–III 發育啟動期：SHBG 尚高於成人基線，相對體液與單位體重代謝率偏高。',
  AgeBracket.lateAdolescence =>
    '生長與性成熟過渡期：肝酶與腎小球濾過率趨近成人峰值，SHBG 逐步回落。',
  AgeBracket.youngAdult =>
    '生理峰值期：骨骺閉合、腎臟 GFR 與肝血流處峰值，前額葉發育成熟至約 25 歲。',
  AgeBracket.primeAdult =>
    '成年穩態期：群體藥動學成人基準段（30 歲為 1.0 基準錨點），體成分與肝腎清除平穩。',
  AgeBracket.midlife =>
    '中年過渡期：40 歲起肌少症體脂緩增，GFR 與肝血流開始線性緩降，SHBG 緩升。',
  AgeBracket.olderAdult =>
    '老年早期：腎濾過儲備較峰值下降約 25–35%，I 相肝清除與體液占比回落。',
  AgeBracket.advancedAge =>
    '高齡期：腎清除與肝血流儲備顯著下降，親水藥峰值偏高、親脂藥半衰期延長。',
};

String _jaAgeBracketLabel(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '10〜13 歳 · 思春期前期',
  AgeBracket.lateAdolescence => '14〜17 歳 · 思春期中後期',
  AgeBracket.youngAdult => '18〜25 歳 · 青年成熟期',
  AgeBracket.primeAdult => '26〜39 歳 · 成人安定期',
  AgeBracket.midlife => '40〜59 歳 · 中年移行期',
  AgeBracket.olderAdult => '60〜74 歳 · 高齢前期',
  AgeBracket.advancedAge => '75 歳以上 · 高齢後期',
};

String _jaAgeStageShort(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '思春期前期',
  AgeBracket.lateAdolescence => '思春期中後期',
  AgeBracket.youngAdult => '青年成熟期',
  AgeBracket.primeAdult => '成人安定期',
  AgeBracket.midlife => '中年移行期',
  AgeBracket.olderAdult => '高齢前期',
  AgeBracket.advancedAge => '高齢後期',
};

String _jaAgeBracketNote(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty =>
    'Tanner I〜III 期：SHBG は成人基準より高く、体液比および体重当たり代謝率がやや高い段階です。',
  AgeBracket.lateAdolescence =>
    '思春期中後期：CYP 酵素および腎 GFR が成人ピークへ収束し、SHBG が成人水準へ低下します。',
  AgeBracket.youngAdult =>
    '生理的ピーク期：骨端線閉鎖・腎 GFR と肝血流が最大水準にあり、前頭前野の成熟が約 25 歳まで進みます。',
  AgeBracket.primeAdult =>
    '成人安定基準期：母集団 PK の標準基準帯（30 歳を係数 1.0 の基準点）です。',
  AgeBracket.midlife =>
    '中年移行期：40 歳頃から加齢に伴う筋量低下・体脂肪率微増および GFR・肝血流の緩やかな低下が始まります。',
  AgeBracket.olderAdult =>
    '高齢前期：腎 GFR 予備能がピーク比で約 25〜35% 低下し、第 I 相肝クリアランスと体液比が減少します。',
  AgeBracket.advancedAge =>
    '高齢後期：腎・肝血流予備能が大きく低下し、水溶性薬のピーク上昇と脂溶性薬の半減期延長が顕著になります。',
};

String _zhCnAgeBracketLabel(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '10–13 岁 · 青春早期',
  AgeBracket.lateAdolescence => '14–17 岁 · 青春中后期',
  AgeBracket.youngAdult => '18–25 岁 · 青年成熟期',
  AgeBracket.primeAdult => '26–39 岁 · 成年稳定期',
  AgeBracket.midlife => '40–59 岁 · 中年过渡期',
  AgeBracket.olderAdult => '60–74 岁 · 老年早期',
  AgeBracket.advancedAge => '75+ 岁 · 高龄期',
};

String _zhCnAgeStageShort(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty => '青春早期',
  AgeBracket.lateAdolescence => '青春中后期',
  AgeBracket.youngAdult => '青年成熟期',
  AgeBracket.primeAdult => '成年稳定期',
  AgeBracket.midlife => '中年过渡期',
  AgeBracket.olderAdult => '老年早期',
  AgeBracket.advancedAge => '高龄期',
};

String _zhCnAgeBracketNote(AgeBracket b) => switch (b) {
  AgeBracket.earlyPuberty =>
    'Tanner I–III 发育启动期：SHBG 尚高于成人基线，相对体液与单位体重代谢率偏高。',
  AgeBracket.lateAdolescence =>
    '生长与性成熟过渡期：CYP 肝酶与肾小球滤过率趋近成人峰值，SHBG 逐步回落。',
  AgeBracket.youngAdult =>
    '生理峰值期：骨骺闭合、肾脏 GFR 与肝血流达峰值，前额叶髓鞘化成熟至约 25 岁。',
  AgeBracket.primeAdult =>
    '成年稳态期：群体药动学成人基准段（30 岁为 1.0 基准锚点），体成分与肝肾清除平稳。',
  AgeBracket.midlife =>
    '中年过渡期：40 岁起出现肌少症体脂缓增，GFR 与肝血流开始线性缓降，SHBG 缓升。',
  AgeBracket.olderAdult =>
    '老年早期：肾滤过储备较峰值下降约 25–35%，I 相肝清除与体液占比明显回落。',
  AgeBracket.advancedAge =>
    '高龄期：肾清除与肝血流储备显著下降，亲水药峰值偏高、亲脂药消除半衰期延长。',
};

final Map<VlLocale, PhysiologyShbgMessages> kPhysiologyShbgMessages = {
  VlLocale.en: PhysiologyShbgMessages(
    sectionTitle: 'Body Composition & Physiology',
    sectionHint:
        'Height (BMI), body fat %, and exact or developmental-stage age refine Vd, renal/hepatic CL scaling, and SHBG baseline. Leave optional fields blank to keep classic weight-only PK.',
    weightKgLabel: 'Weight (kg)',
    heightCmLabel: 'Height (cm)',
    heightCmPlaceholder: 'Optional (e.g. 170)',
    bodyFatPctLabel: 'Body Fat (%)',
    bodyFatPctPlaceholder: 'Optional (auto from BMI)',
    ageLabel: 'Age (Optional)',
    ageModeUnset: 'Unset',
    ageModeExact: 'Exact',
    ageModeBracket: 'Stage',
    ageExactPlaceholder: '10–120 yr (e.g. 28)',
    ageBracketLabel: _enAgeBracketLabel,
    ageBracketPhysiologyNote: _enAgeBracketNote,
    ageChip: (age, bracket, {required bool fromBracket}) => fromBracket
        ? _enAgeBracketLabel(bracket)
        : '${_fmtAgeNum(age)} yr · ${_enAgeStageShort(bracket)}',
    ageClearanceChip: (renal, hepatic) =>
        'Renal ×${renal.toStringAsFixed(2)} · Hepatic ×${hepatic.toStringAsFixed(2)}',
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
    bsaChip: (bsaM2) => 'BSA ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint:
        'Weight-only PK mode active (add height, body fat %, or age to enable physiological scaling)',
    savedToast: 'Physiology profile saved and PK/PD updated',
    invalidHeightToast: 'Height must be between 80 and 260 cm',
    invalidBodyFatToast: 'Body fat must be between 3% and 70%',
    invalidAgeToast: 'Age must be between 10 and 120 years',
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
    ageAdjustedShbgTag: (f) => 'Age SHBG ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        'Theoretical Vermeulen equilibrium & 7-day SHBG turnover trend (not a clinical diagnosis). Log an SHBG lab result to anchor.',
  ),
  VlLocale.zhTW: PhysiologyShbgMessages(
    sectionTitle: '體重與體成分（PK/PD 生理參數）',
    sectionHint:
        '填寫身高（BMI）、體脂率及精確年齡或發育階段區間後，系統將依親水/親脂特性與腎肝清除路徑縮放分布容積與消除速率，並動態修飾 SHBG 基線；留空則保持純體重相容算法。',
    weightKgLabel: '體重 (kg)',
    heightCmLabel: '身高 (cm)',
    heightCmPlaceholder: '選填（如 170）',
    bodyFatPctLabel: '體脂率 (%)',
    bodyFatPctPlaceholder: '選填（預設依 BMI 估算）',
    ageLabel: '年齡（選填）',
    ageModeUnset: '不填',
    ageModeExact: '精確',
    ageModeBracket: '區間',
    ageExactPlaceholder: '10–120 歲（如 28）',
    ageBracketLabel: _zhTwAgeBracketLabel,
    ageBracketPhysiologyNote: _zhTwAgeBracketNote,
    ageChip: (age, bracket, {required bool fromBracket}) => fromBracket
        ? _zhTwAgeBracketLabel(bracket)
        : '${_fmtAgeNum(age)} 歲 · ${_zhTwAgeStageShort(bracket)}',
    ageClearanceChip: (renal, hepatic) =>
        '腎清除 ×${renal.toStringAsFixed(2)} · 肝清除 ×${hepatic.toStringAsFixed(2)}',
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
    bsaChip: (bsaM2) => '體表面積 ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint:
        '目前為純體重 PK 模式（補充身高、體脂率或年齡可啟用生理縮放）',
    savedToast: '生理與體成分檔案已儲存，已重算 PK/PD',
    invalidHeightToast: '身高須介於 80 – 260 cm 之間',
    invalidBodyFatToast: '體脂率須介於 3% – 70% 之間',
    invalidAgeToast: '年齡須介於 10 – 120 歲之間',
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
    ageAdjustedShbgTag: (f) => '年齡基線係數 ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        '基於 Vermeulen 游離平衡與 7 天 SHBG 周轉動力的理論趨勢估算，非臨床診斷；錄入 SHBG 血檢可自動錨定校準。',
  ),
  VlLocale.ja: PhysiologyShbgMessages(
    sectionTitle: '体組成と生理プロファイル',
    sectionHint:
        '身長（BMI）・体脂肪率・正確な年齢または発達段階区分を入力すると、親水性/脂溶性に応じた分布容積、腎・肝クリアランス補正、および SHBG ベースライン調整が有効になります。未入力時は従来の体重基準で計算します。',
    weightKgLabel: '体重 (kg)',
    heightCmLabel: '身長 (cm)',
    heightCmPlaceholder: '任意（例: 170）',
    bodyFatPctLabel: '体脂肪率 (%)',
    bodyFatPctPlaceholder: '任意（BMI から自動推定）',
    ageLabel: '年齢（任意）',
    ageModeUnset: '未設定',
    ageModeExact: '正確',
    ageModeBracket: '区分',
    ageExactPlaceholder: '10〜120 歳（例: 28）',
    ageBracketLabel: _jaAgeBracketLabel,
    ageBracketPhysiologyNote: _jaAgeBracketNote,
    ageChip: (age, bracket, {required bool fromBracket}) => fromBracket
        ? _jaAgeBracketLabel(bracket)
        : '${_fmtAgeNum(age)} 歳 · ${_jaAgeStageShort(bracket)}',
    ageClearanceChip: (renal, hepatic) =>
        '腎 CL ×${renal.toStringAsFixed(2)} · 肝 CL ×${hepatic.toStringAsFixed(2)}',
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
    bsaChip: (bsaM2) => 'BSA ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint:
        '体重のみの PK モード（身長・体脂肪率・年齢の入力で生理補正が有効になります）',
    savedToast: '生理プロファイルを保存し PK/PD を再計算しました',
    invalidHeightToast: '身長は 80〜260 cm の範囲で入力してください',
    invalidBodyFatToast: '体脂肪率は 3〜70% の範囲で入力してください',
    invalidAgeToast: '年齢は 10〜120 歳の範囲で入力してください',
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
    ageAdjustedShbgTag: (f) => '年齢補正 ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        'Vermeulen 平衡式と 7 日間 SHBG 代謝回転による理論傾向推定であり、臨床診断ではありません。SHBG 検査値を記録すると自動補正されます。',
  ),
  VlLocale.zhCN: PhysiologyShbgMessages(
    sectionTitle: '体重与体成分（PK/PD 生理参数）',
    sectionHint:
        '填写身高（BMI）、体脂率以及精确年龄或人体发育阶段区间后，引擎将按亲水/亲脂特性与肾肝清除路径精细缩放分布容积与消除速率，并动态修饰 SHBG 基线；留空则保持纯体重兼容算法。',
    weightKgLabel: '体重 (kg)',
    heightCmLabel: '身高 (cm)',
    heightCmPlaceholder: '选填（如 170）',
    bodyFatPctLabel: '体脂率 (%)',
    bodyFatPctPlaceholder: '选填（默认按 BMI 估算）',
    ageLabel: '年龄（选填）',
    ageModeUnset: '不填',
    ageModeExact: '精确',
    ageModeBracket: '区间',
    ageExactPlaceholder: '10–120 岁（如 28）',
    ageBracketLabel: _zhCnAgeBracketLabel,
    ageBracketPhysiologyNote: _zhCnAgeBracketNote,
    ageChip: (age, bracket, {required bool fromBracket}) => fromBracket
        ? _zhCnAgeBracketLabel(bracket)
        : '${_fmtAgeNum(age)} 岁 · ${_zhCnAgeStageShort(bracket)}',
    ageClearanceChip: (renal, hepatic) =>
        '肾清除 ×${renal.toStringAsFixed(2)} · 肝清除 ×${hepatic.toStringAsFixed(2)}',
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
    bsaChip: (bsaM2) => '体表面积 ${bsaM2.toStringAsFixed(2)} m²',
    weightOnlyModeHint:
        '当前为纯体重 PK 模式（补充身高、体脂率或年龄可启用生理缩放）',
    savedToast: '生理与体成分档案已保存，已重算 PK/PD',
    invalidHeightToast: '身高须介于 80 – 260 cm 之间',
    invalidBodyFatToast: '体脂率须介于 3% – 70% 之间',
    invalidAgeToast: '年龄须介于 10 – 120 岁之间',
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
    ageAdjustedShbgTag: (f) => '年龄基线系数 ×${f.toStringAsFixed(2)}',
    shbgDisclaimer:
        '基于 Vermeulen 游离平衡与 7 天 SHBG 周转动力的理论趋势估算，非临床诊断；录入 SHBG 血检可自动锚定校准。',
  ),
};

PhysiologyShbgMessages getPhysiologyShbgMessages(VlLocale locale) =>
    kPhysiologyShbgMessages[locale] ?? kPhysiologyShbgMessages[VlLocale.zhCN]!;
