import 'package:valance_ui/valance_ui.dart';

import '../../engine/index.dart';

/// Localized pharmacological / clinical chart badges, target-window labels,
/// and lab biomarker group names.
class ClinicalUiMessages {
  const ClinicalUiMessages({
    required this.isZh,
    required this.isEn,
    required this.occupancyShortLabel,
    required this.therapeuticWindowLabel,
    required this.cautionThresholdLabel,
    required this.highRiskBadgeLabel,
    required this.inWindowBadge,
    required this.belowWindowBadge,
    required this.aboveWindowBadge,
    required this.steadyOnsetPeakSub,
    required this.planTodayAdherenceBadge,
    required this.ddiLoadErrorTitle,
    required this.ddiLoadErrorPrefix,
    required this.ddiReviewedAtLabel,
    required this.ddiSourcesLabel,
    required this.ddiUnverifiedBadge,
    required this.ddiUnverifiedNotice,
    required this.unsupportedBackupVersionError,
    required this.importDiagnosticsSuffix,
    required this.defaultLabGroupLabels,
    required this.labCalibratedPdBadge,
  });

  final bool isZh;
  final bool isEn;
  final String occupancyShortLabel;
  final String therapeuticWindowLabel;
  final String Function(int pct) cautionThresholdLabel;
  final String highRiskBadgeLabel;
  final String inWindowBadge;
  final String belowWindowBadge;
  final String aboveWindowBadge;
  final String Function(int peakPct, String peakTime, int onsetPct)
  steadyOnsetPeakSub;
  final String Function(int taken, int total) planTodayAdherenceBadge;
  final String ddiLoadErrorTitle;
  final String ddiLoadErrorPrefix;
  final String Function(String date) ddiReviewedAtLabel;
  final String ddiSourcesLabel;
  final String ddiUnverifiedBadge;
  final String ddiUnverifiedNotice;
  final String Function(int foundVersion, int maxSupportedVersion)
  unsupportedBackupVersionError;
  final String Function(
    int repairedDrugs,
    int skippedDrugs,
    int skippedDoses, {
    int deferredDoses,
  })
  importDiagnosticsSuffix;
  final Map<String, String> defaultLabGroupLabels;
  final String labCalibratedPdBadge;

  String therapeuticZoneLabel(TherapeuticZoneStatus zone) => switch (zone) {
    TherapeuticZoneStatus.inRange => inWindowBadge,
    TherapeuticZoneStatus.below => belowWindowBadge,
    TherapeuticZoneStatus.above => aboveWindowBadge,
  };

  String targetGroupLabel(PdTargetGroup group) =>
      targetGroupDisplayName(group, isZh: isZh);

  String pickZhOrEn({required String zh, required String en}) =>
      isEn ? en : zh;
}

final Map<VlLocale, ClinicalUiMessages> kClinicalUiMessages = {
  VlLocale.en: ClinicalUiMessages(
    isZh: false,
    isEn: true,
    occupancyShortLabel: 'Occ.',
    therapeuticWindowLabel: 'Therapeutic',
    cautionThresholdLabel: (pct) => 'Caution $pct%',
    highRiskBadgeLabel: 'High Risk',
    inWindowBadge: 'In Window',
    belowWindowBadge: 'Below Window',
    aboveWindowBadge: 'Above Window',
    steadyOnsetPeakSub: (peakPct, peakTime, onsetPct) =>
        'Peak $peakPct% ($peakTime) · Steady $onsetPct%',
    planTodayAdherenceBadge: (taken, total) => 'Today $taken/$total',
    ddiLoadErrorTitle: 'Interaction Safety Rules Unavailable',
    ddiLoadErrorPrefix:
        'DDI safety database failed to load (warnings inactive): ',
    ddiReviewedAtLabel: (date) => 'Last reviewed: $date',
    ddiSourcesLabel: 'References',
    ddiUnverifiedBadge: 'Unverified evidence',
    ddiUnverifiedNotice:
        'Evidence for this pair is solely unverified (community reports / class extrapolation) with no FDA/literature source; shown for reference only and does not trigger active alerts.',
    unsupportedBackupVersionError: (found, max) =>
        'This backup uses a newer data format (v$found; max supported v$max). Please upgrade the app before importing.',
    importDiagnosticsSuffix: (
      repairedDrugs,
      skippedDrugs,
      skippedDoses, {
      int deferredDoses = 0,
    }) {
      final parts = <String>[
        if (repairedDrugs > 0) '$repairedDrugs legacy drug(s) auto-repaired',
        if (skippedDrugs > 0) '$skippedDrugs invalid drug(s) skipped',
        if (skippedDoses > 0) '$skippedDoses invalid dose(s) skipped',
        if (deferredDoses > 0)
          '$deferredDoses legacy dose(s) queued for drug library',
      ];
      return parts.isEmpty ? '' : ' (${parts.join(', ')})';
    },
    defaultLabGroupLabels: const {
      'E2': 'Estradiol (E2)',
      'SHBG': 'Sex Hormone-Binding Globulin (SHBG)',
      'T': 'Testosterone (T)',
      'CPA': 'Cyproterone Acetate (CPA)',
      'BICA': 'Bicalutamide (BICA)',
      'P4': 'Progesterone (P4)',
    },
    labCalibratedPdBadge: 'Lab calibrated',
  ),
  VlLocale.zhTW: ClinicalUiMessages(
    isZh: true,
    isEn: false,
    occupancyShortLabel: '佔有率',
    therapeuticWindowLabel: '治療窗',
    cautionThresholdLabel: (pct) => '高風險警戒 $pct%',
    highRiskBadgeLabel: '過度鎮靜',
    inWindowBadge: '治療窗內',
    belowWindowBadge: '低於治療窗',
    aboveWindowBadge: '高於治療窗',
    steadyOnsetPeakSub: (peakPct, peakTime, onsetPct) =>
        '峰值 $peakPct% ($peakTime) · 穩態起效 $onsetPct%',
    planTodayAdherenceBadge: (taken, total) => '今日 $taken/$total',
    ddiLoadErrorTitle: '藥物交互作用安全規則載入失敗',
    ddiLoadErrorPrefix: '交互作用安全資料庫載入失敗（目前無法提供高危聯用警告）：',
    ddiReviewedAtLabel: (date) => '最後覆核：$date',
    ddiSourcesLabel: '參考來源',
    ddiUnverifiedBadge: '證據未經核實',
    ddiUnverifiedNotice: '該配對僅有未經核實的證據（社群報告／類別外推），無 FDA／文獻來源，僅供查詢參考，不觸發主動告警。',
    unsupportedBackupVersionError: (found, max) =>
        '此備份來自更新的資料格式版本（v$found，目前最高支援 v$max），請升級應用程式後再匯入。',
    importDiagnosticsSuffix: (
      repairedDrugs,
      skippedDrugs,
      skippedDoses, {
      int deferredDoses = 0,
    }) {
      final parts = <String>[
        if (repairedDrugs > 0) '$repairedDrugs 種舊版自訂藥已自動相容修復',
        if (skippedDrugs > 0) '$skippedDrugs 條損壞藥物已略過',
        if (skippedDoses > 0) '$skippedDoses 條損壞記錄已略過',
        if (deferredDoses > 0) '$deferredDoses 條舊版記錄待安裝藥物庫後恢復',
      ];
      return parts.isEmpty ? '' : '（${parts.join('、')}）';
    },
    defaultLabGroupLabels: const {
      'E2': '雌二醇 (E2)',
      'SHBG': '性激素結合球蛋白 (SHBG)',
      'T': '睾酮 (T)',
      'CPA': '醋酸環丙孕酮 (CPA)',
      'BICA': '比卡魯胺 (BICA)',
      'P4': '黃體酮 (P4)',
    },
    labCalibratedPdBadge: '已套用化驗校準',
  ),
  VlLocale.ja: ClinicalUiMessages(
    isZh: false,
    isEn: false,
    occupancyShortLabel: '占有率',
    therapeuticWindowLabel: '治療域',
    cautionThresholdLabel: (pct) => '過鎮静警戒 $pct%',
    highRiskBadgeLabel: '過鎮静警戒',
    inWindowBadge: '治療域内',
    belowWindowBadge: '治療域未満',
    aboveWindowBadge: '治療域超過',
    steadyOnsetPeakSub: (peakPct, peakTime, onsetPct) =>
        'ピーク $peakPct% ($peakTime) · 定常 $onsetPct%',
    planTodayAdherenceBadge: (taken, total) => '今日 $taken/$total',
    ddiLoadErrorTitle: '併用相互作用の安全ルールを読み込めませんでした',
    ddiLoadErrorPrefix: '相互作用データベースの読み込みに失敗しました（併用警告が無効）：',
    ddiReviewedAtLabel: (date) => '最終確認：$date',
    ddiSourcesLabel: '参照元',
    ddiUnverifiedBadge: '根拠未検証',
    ddiUnverifiedNotice: 'この組み合わせの根拠は未検証のみ（コミュニティ報告・クラス外挿）で、FDA／文献の出典がありません。参照用にのみ表示され、能動的警告は発しません。',
    unsupportedBackupVersionError: (found, max) =>
        'このバックアップはより新しいデータ形式（v$found、対応上限 v$max）です。アプリを更新してからインポートしてください。',
    importDiagnosticsSuffix: (
      repairedDrugs,
      skippedDrugs,
      skippedDoses, {
      int deferredDoses = 0,
    }) {
      final parts = <String>[
        if (repairedDrugs > 0) '旧形式の薬剤 $repairedDrugs 件を自動修復',
        if (skippedDrugs > 0) '破損した薬剤 $skippedDrugs 件をスキップ',
        if (skippedDoses > 0) '破損した記録 $skippedDoses 件をスキップ',
        if (deferredDoses > 0) '旧形式の記録 $deferredDoses 件はライブラリ追加後に復元待機',
      ];
      return parts.isEmpty ? '' : '（${parts.join('・')}）';
    },
    defaultLabGroupLabels: const {
      'E2': 'エストラジオール (E2)',
      'SHBG': '性ホルモン結合グロブリン (SHBG)',
      'T': 'テストステロン (T)',
      'CPA': '酢酸シプロテロン (CPA)',
      'BICA': 'ビカルタミド (BICA)',
      'P4': 'プロゲステロン (P4)',
    },
    labCalibratedPdBadge: '検査値校正済み',
  ),
  VlLocale.zhCN: ClinicalUiMessages(
    isZh: true,
    isEn: false,
    occupancyShortLabel: '占有率',
    therapeuticWindowLabel: '治疗窗',
    cautionThresholdLabel: (pct) => '高风险警戒 $pct%',
    highRiskBadgeLabel: '过度镇静',
    inWindowBadge: '治疗窗内',
    belowWindowBadge: '低于治疗窗',
    aboveWindowBadge: '高于治疗窗',
    steadyOnsetPeakSub: (peakPct, peakTime, onsetPct) =>
        '峰值 $peakPct% ($peakTime) · 稳态起效 $onsetPct%',
    planTodayAdherenceBadge: (taken, total) => '今日 $taken/$total',
    ddiLoadErrorTitle: '药物联用安全规则加载失败',
    ddiLoadErrorPrefix: '药物联用安全库加载失败（当前无法提供高危联用警告）：',
    ddiReviewedAtLabel: (date) => '最后复核：$date',
    ddiSourcesLabel: '参考来源',
    ddiUnverifiedBadge: '证据未经核实',
    ddiUnverifiedNotice: '该配对仅有未经核实的证据（社区报告/类别外推），无 FDA/文献来源，仅供查询参考，不触发主动告警。',
    unsupportedBackupVersionError: (found, max) =>
        '此备份来自更新的数据格式版本（v$found，当前最高支持 v$max），请升级应用后再导入。',
    importDiagnosticsSuffix: (
      repairedDrugs,
      skippedDrugs,
      skippedDoses, {
      int deferredDoses = 0,
    }) {
      final parts = <String>[
        if (repairedDrugs > 0) '$repairedDrugs 种旧版自定义药已自动兼容修复',
        if (skippedDrugs > 0) '$skippedDrugs 条损坏药物已跳过',
        if (skippedDoses > 0) '$skippedDoses 条损坏记录已跳过',
        if (deferredDoses > 0) '$deferredDoses 条旧版记录待安装药物库后恢复',
      ];
      return parts.isEmpty ? '' : '（${parts.join('、')}）';
    },
    defaultLabGroupLabels: const {
      'E2': '雌二醇 (E2)',
      'SHBG': '性激素结合球蛋白 (SHBG)',
      'T': '睾酮 (T)',
      'CPA': '醋酸环丙孕酮 (CPA)',
      'BICA': '比卡鲁胺 (BICA)',
      'P4': '黄体酮 (P4)',
    },
    labCalibratedPdBadge: '已应用化验校准',
  ),
};

ClinicalUiMessages getClinicalUiMessages(VlLocale locale) =>
    kClinicalUiMessages[locale] ?? kClinicalUiMessages[VlLocale.zhCN]!;
