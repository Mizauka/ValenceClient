import 'package:valance_ui/valance_ui.dart';

/// Four-locale UI labels for the Reference Dosage Tiers and Official Package
/// Insert / Harm-Reduction Monograph cards inside `DrugDetailView`.
class DrugInsertMessages {
  const DrugInsertMessages({
    required this.dosageTiersTitle,
    required this.tierLight,
    required this.tierCommon,
    required this.tierStrong,
    required this.tierDanger,
    required this.tierMaxDaily,
    required this.tierScopeSingle,
    required this.tierScopeDaily,
    required this.tierMaxSingle,
    required this.tierDangerSingle,
    required this.tierEstimatedBadge,
    required this.tiersNotApplicableText,
    required this.tiersNoVerifiableDataText,
    required this.tierDefaultRoute,
    required this.insertCardTitle,
    required this.openOriginalBtn,
    required this.boxedWarningTitle,
    required this.indicationsTitle,
    required this.dosageTitle,
    required this.formsStrengthsTitle,
    required this.contraindicationsTitle,
    required this.warningsTitle,
    required this.adverseTitle,
    required this.interactionsTitle,
    required this.overdosageTitle,
    required this.pkSummaryTitle,
    required this.harmReductionTitle,
    required this.disclaimerFoot,
    required this.loadingText,
    required this.unavailableText,
  });

  final String dosageTiersTitle;
  final String tierLight;
  final String tierCommon;
  final String tierStrong;
  final String tierDanger;
  final String tierMaxDaily;
  final String tierScopeSingle;
  final String tierScopeDaily;
  final String tierMaxSingle;
  final String tierDangerSingle;
  final String tierEstimatedBadge;
  final String tiersNotApplicableText;
  final String tiersNoVerifiableDataText;
  final String tierDefaultRoute;

  final String insertCardTitle;
  final String openOriginalBtn;
  final String boxedWarningTitle;
  final String indicationsTitle;
  final String dosageTitle;
  final String formsStrengthsTitle;
  final String contraindicationsTitle;
  final String warningsTitle;
  final String adverseTitle;
  final String interactionsTitle;
  final String overdosageTitle;
  final String pkSummaryTitle;
  final String harmReductionTitle;
  final String disclaimerFoot;
  final String loadingText;
  final String unavailableText;
}

final Map<VlLocale, DrugInsertMessages> kDrugInsertMessages = {
  VlLocale.zhCN: const DrugInsertMessages(
    dosageTiersTitle: '参考用药区间',
    tierLight: '轻',
    tierCommon: '常规',
    tierStrong: '重 / 治疗上限',
    tierDanger: '危险警戒',
    tierMaxDaily: '参考日上限',
    tierScopeSingle: '单次剂量分级',
    tierScopeDaily: '每日总量分级（非单次）',
    tierMaxSingle: '参考单次上限',
    tierDangerSingle: '单次危险警戒',
    tierEstimatedBadge: '估算值',
    tiersNotApplicableText: '剂量分级不适用于该物质（如吸入/局部用药或代谢物），无分级数据。',
    tiersNoVerifiableDataText: '暂无可核实的剂量分级数据。',
    tierDefaultRoute: '通用 / 默认途径',
    insertCardTitle: '药品说明书与用药参考',
    openOriginalBtn: '查看官方原文',
    boxedWarningTitle: '黑框警告 (Boxed Warning)',
    indicationsTitle: '适应症 / 概述',
    dosageTitle: '用法用量',
    formsStrengthsTitle: '剂型与规格',
    contraindicationsTitle: '禁忌',
    warningsTitle: '注意事项与警示',
    adverseTitle: '不良反应',
    interactionsTitle: '药物相互作用',
    overdosageTitle: '药物过量与中毒处理',
    pkSummaryTitle: '药代动力学摘要',
    harmReductionTitle: '减害与安全提示',
    disclaimerFoot:
        '摘要整理自 FDA DailyMed / 药典指南 / PsychonautWiki / TripSit / PubChem 等公开来源（保留原文便于核查），仅供学习与自我记录参考，不构成医疗建议。',
    loadingText: '正在加载说明书数据…',
    unavailableText: '暂未收录该物质的公开说明书或参考专论。',
  ),
  VlLocale.zhTW: const DrugInsertMessages(
    dosageTiersTitle: '參考用藥區間',
    tierLight: '輕',
    tierCommon: '常規',
    tierStrong: '重 / 治療上限',
    tierDanger: '危險警戒',
    tierMaxDaily: '參考日上限',
    tierScopeSingle: '單次劑量分級',
    tierScopeDaily: '每日總量分級（非單次）',
    tierMaxSingle: '參考單次上限',
    tierDangerSingle: '單次危險警戒',
    tierEstimatedBadge: '估算值',
    tiersNotApplicableText: '劑量分級不適用於該物質（如吸入／局部用藥或代謝物），無分級資料。',
    tiersNoVerifiableDataText: '暫無可核實的劑量分級資料。',
    tierDefaultRoute: '通用 / 預設途徑',
    insertCardTitle: '藥品說明書與用藥參考',
    openOriginalBtn: '查看官方原文',
    boxedWarningTitle: '黑框警告 (Boxed Warning)',
    indicationsTitle: '適應症 / 概述',
    dosageTitle: '用法用量',
    formsStrengthsTitle: '劑型與規格',
    contraindicationsTitle: '禁忌',
    warningsTitle: '注意事項與警示',
    adverseTitle: '不良反應',
    interactionsTitle: '藥物交互作用',
    overdosageTitle: '藥物過量與中毒處理',
    pkSummaryTitle: '藥代動力學摘要',
    harmReductionTitle: '減害與安全提示',
    disclaimerFoot:
        '摘要整理自 FDA DailyMed / 藥典指南 / PsychonautWiki / TripSit / PubChem 等公開來源（保留原文便於核查），僅供學習與自我紀錄參考，不構成醫療建議。',
    loadingText: '正在載入說明書資料…',
    unavailableText: '暫未收錄該物質的公開說明書或參考專論。',
  ),
  VlLocale.en: const DrugInsertMessages(
    dosageTiersTitle: 'Reference Dosage Tiers',
    tierLight: 'Light',
    tierCommon: 'Common',
    tierStrong: 'Strong / High',
    tierDanger: 'Danger',
    tierMaxDaily: 'Max daily ref',
    tierScopeSingle: 'Per-dose tiers',
    tierScopeDaily: 'Daily-total tiers (not per dose)',
    tierMaxSingle: 'Max single ref',
    tierDangerSingle: 'Single-dose danger',
    tierEstimatedBadge: 'Estimated',
    tiersNotApplicableText:
        'Dosage tiers do not apply to this substance (e.g. inhaled/local use or a metabolite); no tier data.',
    tiersNoVerifiableDataText: 'No verifiable dosage-tier data available.',
    tierDefaultRoute: 'General / Default',
    insertCardTitle: 'Package Insert & Monograph',
    openOriginalBtn: 'Open Official Source',
    boxedWarningTitle: 'Boxed Warning',
    indicationsTitle: 'Indications & Overview',
    dosageTitle: 'Dosage & Administration',
    formsStrengthsTitle: 'Dosage Forms & Strengths',
    contraindicationsTitle: 'Contraindications',
    warningsTitle: 'Warnings & Precautions',
    adverseTitle: 'Adverse Reactions',
    interactionsTitle: 'Drug Interactions',
    overdosageTitle: 'Overdosage & Toxicity',
    pkSummaryTitle: 'Pharmacokinetics',
    harmReductionTitle: 'Harm Reduction Notes',
    disclaimerFoot:
        'Structured summaries from FDA DailyMed, clinical guidelines, PsychonautWiki, TripSit, and PubChem. Provided for informational self-tracking only; not medical advice.',
    loadingText: 'Loading package insert…',
    unavailableText: 'No package insert or monograph bundled for this substance.',
  ),
  VlLocale.ja: const DrugInsertMessages(
    dosageTiersTitle: '参考用量レンジ',
    tierLight: '軽度',
    tierCommon: '通常',
    tierStrong: '強 / 高用量',
    tierDanger: '危険警戒',
    tierMaxDaily: '1日上限目安',
    tierScopeSingle: '1回量レンジ',
    tierScopeDaily: '1日総量レンジ（1回量ではない）',
    tierMaxSingle: '1回上限目安',
    tierDangerSingle: '1回危険警戒',
    tierEstimatedBadge: '推定値',
    tiersNotApplicableText: 'この物質には用量レンジが適用されません（吸入・局所使用や代謝物など）。レンジ情報はありません。',
    tiersNoVerifiableDataText: '検証可能な用量レンジ情報がありません。',
    tierDefaultRoute: '標準 / 既定経路',
    insertCardTitle: '添付文書・用量リファレンス',
    openOriginalBtn: '公式原文を開く',
    boxedWarningTitle: '警告 (Boxed Warning)',
    indicationsTitle: '効能・概要',
    dosageTitle: '用法・用量',
    formsStrengthsTitle: '剤形・規格',
    contraindicationsTitle: '禁忌',
    warningsTitle: '使用上の注意・警告',
    adverseTitle: '副作用',
    interactionsTitle: '薬物相互作用',
    overdosageTitle: '過量投与・中毒',
    pkSummaryTitle: '薬物動態',
    harmReductionTitle: 'ハームリダクション',
    disclaimerFoot:
        'FDA DailyMed・臨床ガイドライン・PsychonautWiki・TripSit・PubChem 等の公開情報から整理した要約（原文保持）です。医療助言の代替ではありません。',
    loadingText: '添付文書を読み込み中…',
    unavailableText: 'この物質の添付文書・リファレンスは未収録です。',
  ),
};

DrugInsertMessages getDrugInsertMessages(VlLocale locale) =>
    kDrugInsertMessages[locale] ?? kDrugInsertMessages[VlLocale.zhCN]!;
