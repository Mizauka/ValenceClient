import 'package:valance_ui/valance_ui.dart';

/// Four-locale copy for external Drug Libraries management (URL / ZIP / JSON
/// import, dataset toggles, update, deletion, and empty-catalog onboarding).
class DrugLibraryMessages {
  const DrugLibraryMessages({
    required this.localeKey,
    required this.sectionTitle,
    required this.sectionSubtitle,
    required this.repoUrlPlaceholder,
    required this.addFromUrlBtn,
    required this.addingBtn,
    required this.importZipBtn,
    required this.emptyInstalledTitle,
    required this.emptyInstalledHint,
    required this.sourceRepoBadge,
    required this.sourceZipBadge,
    required this.sourceJsonBadge,
    required this.drugsCountBadge,
    required this.updateBtn,
    required this.updatingBtn,
    required this.datasetsLabel,
    required this.deleteDialogTitle,
    required this.deleteDialogDesc,
    required this.deleteDialogBody,
    required this.cancelBtn,
    required this.deleteBtn,
    required this.importSuccessToast,
    required this.updateSuccessToast,
    required this.importFailedToast,
    required this.updateFailedToast,
    required this.emptyLibraryCtaTitle,
    required this.emptyLibraryCtaDesc,
    required this.openLibraryManagerBtn,
    required this.createCustomDrugBtn,
    required this.onboardingLibrariesIntro,
    required this.onboardingSkipHint,
    required this.pendingRestoreTitle,
    required this.pendingRestoreDesc,
    required this.restoreNowBtn,
    required this.restoringBtn,
    required this.dismissBtn,
    required this.pendingLocalImportHint,
    required this.pendingDeferredDosesNotice,
    required this.restoreSuccessToast,
  });

  final String localeKey;
  final String sectionTitle;
  final String sectionSubtitle;
  final String repoUrlPlaceholder;
  final String addFromUrlBtn;
  final String addingBtn;
  final String importZipBtn;
  final String emptyInstalledTitle;
  final String emptyInstalledHint;
  final String sourceRepoBadge;
  final String sourceZipBadge;
  final String sourceJsonBadge;
  final String Function(int active, int total) drugsCountBadge;
  final String updateBtn;
  final String updatingBtn;
  final String datasetsLabel;
  final String deleteDialogTitle;
  final String Function(String name) deleteDialogDesc;
  final String deleteDialogBody;
  final String cancelBtn;
  final String deleteBtn;
  final String Function(String name, int count) importSuccessToast;
  final String Function(String name, String version, int count)
  updateSuccessToast;
  final String Function(String err) importFailedToast;
  final String Function(String err) updateFailedToast;
  final String emptyLibraryCtaTitle;
  final String emptyLibraryCtaDesc;
  final String openLibraryManagerBtn;
  final String createCustomDrugBtn;
  final String onboardingLibrariesIntro;
  final String onboardingSkipHint;
  final String pendingRestoreTitle;
  final String pendingRestoreDesc;
  final String restoreNowBtn;
  final String restoringBtn;
  final String dismissBtn;
  final String pendingLocalImportHint;
  final String Function(int count) pendingDeferredDosesNotice;
  final String Function(String name, int count) restoreSuccessToast;
}

final Map<VlLocale, DrugLibraryMessages> kDrugLibraryMessages = {
  VlLocale.zhCN: DrugLibraryMessages(
    localeKey: 'zh_cn',
    sectionTitle: '药物库管理',
    sectionSubtitle:
        '客户端安装后默认不包含内置药物。可通过标准药物库仓库链接（如 GitHub 仓库）或本地 ZIP / JSON 压缩包导入药物、交互规则与说明书。',
    repoUrlPlaceholder: 'https://github.com/owner/repo 或 owner/repo',
    addFromUrlBtn: '从链接添加',
    addingBtn: '导入中…',
    importZipBtn: '选择 ZIP / JSON',
    emptyInstalledTitle: '尚未安装任何药物库',
    emptyInstalledHint:
        '在上方输入标准药物库仓库链接，或点击「选择 ZIP / JSON」手动导入压缩包，也可在药物库面板中手动新建单个自定义药物。',
    sourceRepoBadge: '仓库链接',
    sourceZipBadge: 'ZIP',
    sourceJsonBadge: 'JSON',
    drugsCountBadge: (active, total) =>
        active == total ? '$total 种药物' : '已启用 $active / $total 种',
    updateBtn: '更新',
    updatingBtn: '更新中…',
    datasetsLabel: '包含的数据集',
    deleteDialogTitle: '删除药物库？',
    deleteDialogDesc: (name) => '将移除药物库「$name」及其包含的药物与交互规则。',
    deleteDialogBody: '此操作不可撤销，但不会删除你已记录的用药历史。',
    cancelBtn: '取消',
    deleteBtn: '删除',
    importSuccessToast: (name, count) => '已添加药物库「$name」（共 $count 种药物）',
    updateSuccessToast: (name, version, count) =>
        '已更新药物库「$name」至 v$version（共 $count 种药物）',
    importFailedToast: (err) => '导入药物库失败：$err',
    updateFailedToast: (err) => '更新药物库失败：$err',
    emptyLibraryCtaTitle: '当前未加载任何药物',
    emptyLibraryCtaDesc:
        'Valence 安装后默认不内置药物数据。请通过仓库链接或本地 ZIP 导入标准药物库，或直接新建自定义药物。',
    openLibraryManagerBtn: '添加药物库',
    createCustomDrugBtn: '新建自定义药物',
    onboardingLibrariesIntro:
        'Valence 默认为空药库。你现在可以填入标准药物库仓库链接（或选择本地 ZIP / JSON）进行导入，也可以直接跳过，稍后在设置中随时添加。',
    onboardingSkipHint: '不导入药物库也可以直接完成引导，随时在「设置」或「药物库」中添加。',
    pendingRestoreTitle: '备份待恢复药物库',
    pendingRestoreDesc: '导入的备份引用了以下尚未安装的药物库，可一键重新拉取或按提示手动导入：',
    restoreNowBtn: '一键恢复',
    restoringBtn: '恢复中…',
    dismissBtn: '忽略',
    pendingLocalImportHint: '来自本地文件，请使用上方「选择 ZIP / JSON」重新导入',
    pendingDeferredDosesNotice: (count) =>
        '另有 $count 条旧版用药记录等待匹配药物库，安装对应库后将自动恢复并重算曲线。',
    restoreSuccessToast: (name, count) => '已恢复药物库「$name」（共 $count 种药物）',
  ),
  VlLocale.zhTW: DrugLibraryMessages(
    localeKey: 'zh_tw',
    sectionTitle: '藥物庫管理',
    sectionSubtitle:
        '用戶端安裝後預設不包含內建藥物。可透過標準藥物庫儲存庫連結（如 GitHub 儲存庫）或本機 ZIP / JSON 壓縮檔匯入藥物、交互規則與仿單。',
    repoUrlPlaceholder: 'https://github.com/owner/repo 或 owner/repo',
    addFromUrlBtn: '從連結新增',
    addingBtn: '匯入中…',
    importZipBtn: '選擇 ZIP / JSON',
    emptyInstalledTitle: '尚未安裝任何藥物庫',
    emptyInstalledHint:
        '在上方輸入標準藥物庫儲存庫連結，或點擊「選擇 ZIP / JSON」手動匯入壓縮檔，也可在藥物庫面板中手動建立單一自訂藥物。',
    sourceRepoBadge: '儲存庫連結',
    sourceZipBadge: 'ZIP',
    sourceJsonBadge: 'JSON',
    drugsCountBadge: (active, total) =>
        active == total ? '$total 種藥物' : '已啟用 $active / $total 種',
    updateBtn: '更新',
    updatingBtn: '更新中…',
    datasetsLabel: '包含的資料集',
    deleteDialogTitle: '刪除藥物庫？',
    deleteDialogDesc: (name) => '將移除藥物庫「$name」及其包含的藥物與交互規則。',
    deleteDialogBody: '此操作無法復原，但不會刪除你已記錄的用藥歷史。',
    cancelBtn: '取消',
    deleteBtn: '刪除',
    importSuccessToast: (name, count) => '已新增藥物庫「$name」（共 $count 種藥物）',
    updateSuccessToast: (name, version, count) =>
        '已更新藥物庫「$name」至 v$version（共 $count 種藥物）',
    importFailedToast: (err) => '匯入藥物庫失敗：$err',
    updateFailedToast: (err) => '更新藥物庫失敗：$err',
    emptyLibraryCtaTitle: '目前尚未載入任何藥物',
    emptyLibraryCtaDesc:
        'Valence 安裝後預設不內建藥物資料。請透過儲存庫連結或本機 ZIP 匯入標準藥物庫，或直接建立自訂藥物。',
    openLibraryManagerBtn: '新增藥物庫',
    createCustomDrugBtn: '建立自訂藥物',
    onboardingLibrariesIntro:
        'Valence 預設為空藥庫。你現在可以填入標準藥物庫儲存庫連結（或選擇本機 ZIP / JSON）進行匯入，也可以直接略過，稍後在設定中隨時新增。',
    onboardingSkipHint: '不匯入藥物庫也可以直接完成引導，隨時在「設定」或「藥物庫」中新增。',
    pendingRestoreTitle: '備份待恢復藥物庫',
    pendingRestoreDesc: '匯入的備份引用了以下尚未安裝的藥物庫，可一鍵重新拉取或依提示手動匯入：',
    restoreNowBtn: '一鍵恢復',
    restoringBtn: '恢復中…',
    dismissBtn: '略過',
    pendingLocalImportHint: '來自本機檔案，請使用上方「選擇 ZIP / JSON」重新匯入',
    pendingDeferredDosesNotice: (count) =>
        '另有 $count 條舊版用藥記錄等待配對藥物庫，安裝對應庫後將自動恢復並重算曲線。',
    restoreSuccessToast: (name, count) => '已恢復藥物庫「$name」（共 $count 種藥物）',
  ),
  VlLocale.en: DrugLibraryMessages(
    localeKey: 'en',
    sectionTitle: 'Drug Libraries',
    sectionSubtitle:
        'Valence ships with zero built-in drugs by default. Add standardized libraries from a GitHub repository URL or import a local ZIP / JSON package.',
    repoUrlPlaceholder: 'https://github.com/owner/repo or owner/repo',
    addFromUrlBtn: 'Add from URL',
    addingBtn: 'Importing…',
    importZipBtn: 'Choose ZIP / JSON',
    emptyInstalledTitle: 'No drug libraries installed',
    emptyInstalledHint:
        'Paste a standardized library repository URL above, choose a local ZIP/JSON archive, or create individual custom drugs manually.',
    sourceRepoBadge: 'Repo URL',
    sourceZipBadge: 'ZIP',
    sourceJsonBadge: 'JSON',
    drugsCountBadge: (active, total) =>
        active == total ? '$total drugs' : '$active / $total enabled',
    updateBtn: 'Update',
    updatingBtn: 'Updating…',
    datasetsLabel: 'Included datasets',
    deleteDialogTitle: 'Remove drug library?',
    deleteDialogDesc: (name) =>
        'This removes "$name" along with its drug records and DDI rules.',
    deleteDialogBody:
        'This action cannot be undone, but your logged dose history will remain intact.',
    cancelBtn: 'Cancel',
    deleteBtn: 'Remove',
    importSuccessToast: (name, count) =>
        'Installed library "$name" ($count drugs)',
    updateSuccessToast: (name, version, count) =>
        'Updated "$name" to v$version ($count drugs)',
    importFailedToast: (err) => 'Failed to import library: $err',
    updateFailedToast: (err) => 'Failed to update library: $err',
    emptyLibraryCtaTitle: 'No drugs in catalog yet',
    emptyLibraryCtaDesc:
        'Valence installs with an empty drug catalog. Import a drug library from a repository URL or ZIP archive, or create a custom drug.',
    openLibraryManagerBtn: 'Add Drug Library',
    createCustomDrugBtn: 'New Custom Drug',
    onboardingLibrariesIntro:
        'Valence starts with an empty drug catalog. You can install a standardized drug library now via repository URL or local ZIP/JSON, or skip and configure it later in Settings.',
    onboardingSkipHint:
        'You can finish setup with an empty catalog and add libraries or custom drugs anytime.',
    pendingRestoreTitle: 'Libraries from Backup',
    pendingRestoreDesc:
        'Your imported backup references libraries not yet installed here. Restore from URL or re-import locally:',
    restoreNowBtn: 'Restore',
    restoringBtn: 'Restoring…',
    dismissBtn: 'Dismiss',
    pendingLocalImportHint:
        'Imported from a local file — use "Choose ZIP / JSON" above to re-import',
    pendingDeferredDosesNotice: (count) =>
        '$count legacy dose record(s) are queued for a matching drug library and will auto-restore once installed.',
    restoreSuccessToast: (name, count) =>
        'Restored library "$name" ($count drugs)',
  ),
  VlLocale.ja: DrugLibraryMessages(
    localeKey: 'ja',
    sectionTitle: '薬物ライブラリ管理',
    sectionSubtitle:
        'クライアントは初期状態で内蔵薬物を含みません。標準薬物ライブラリのリポジトリ URL（GitHub など）またはローカルの ZIP / JSON パッケージから追加できます。',
    repoUrlPlaceholder: 'https://github.com/owner/repo または owner/repo',
    addFromUrlBtn: 'URL から追加',
    addingBtn: 'インポート中…',
    importZipBtn: 'ZIP / JSON を選択',
    emptyInstalledTitle: 'インストール済みの薬物ライブラリはありません',
    emptyInstalledHint:
        '上にリポジトリ URL を入力するか「ZIP / JSON を選択」で取り込んでください。個別のカスタム薬を手動作成することもできます。',
    sourceRepoBadge: 'リポジトリ',
    sourceZipBadge: 'ZIP',
    sourceJsonBadge: 'JSON',
    drugsCountBadge: (active, total) =>
        active == total ? '$total 種の薬物' : '$active / $total 種有効',
    updateBtn: '更新',
    updatingBtn: '更新中…',
    datasetsLabel: '含まれるデータセット',
    deleteDialogTitle: '薬物ライブラリを削除しますか？',
    deleteDialogDesc: (name) => '「$name」および含まれる薬物・相互作用ルールを削除します。',
    deleteDialogBody: 'この操作は取り消せませんが、記録済みの服用履歴は保持されます。',
    cancelBtn: 'キャンセル',
    deleteBtn: '削除',
    importSuccessToast: (name, count) =>
        'ライブラリ「$name」を追加しました（$count 種の薬物）',
    updateSuccessToast: (name, version, count) =>
        '「$name」を v$version に更新しました（$count 種の薬物）',
    importFailedToast: (err) => 'インポートに失敗しました：$err',
    updateFailedToast: (err) => '更新に失敗しました：$err',
    emptyLibraryCtaTitle: '薬物がまだ登録されていません',
    emptyLibraryCtaDesc:
        'Valence は初期状態で空のカタログです。リポジトリ URL またはローカル ZIP から薬物ライブラリを追加するか、カスタム薬を作成してください。',
    openLibraryManagerBtn: '薬物ライブラリを追加',
    createCustomDrugBtn: 'カスタム薬を作成',
    onboardingLibrariesIntro:
        'Valence は初期状態で空の薬物カタログです。今すぐリポジトリ URL またはローカル ZIP / JSON から薬物ライブラリを取り込むか、スキップして後で設定から追加できます。',
    onboardingSkipHint: 'ライブラリを追加せずに完了し、後から「設定」や「薬物庫」でいつでも追加できます。',
    pendingRestoreTitle: 'バックアップから復元待ちのライブラリ',
    pendingRestoreDesc:
        'インポートしたバックアップに未インストールの薬物ライブラリが含まれています。URL から復元するかローカルから再インポートしてください：',
    restoreNowBtn: '復元',
    restoringBtn: '復元中…',
    dismissBtn: '閉じる',
    pendingLocalImportHint:
        'ローカルファイル由来です。上の「ZIP / JSON を選択」から再インポートしてください',
    pendingDeferredDosesNotice: (count) =>
        '旧形式の服用記録 $count 件が薬物ライブラリ待ちです。対応ライブラリを追加すると自動復元されます。',
    restoreSuccessToast: (name, count) =>
        'ライブラリ「$name」を復元しました（$count 種の薬物）',
  ),
};

DrugLibraryMessages getDrugLibraryMessages(VlLocale locale) =>
    kDrugLibraryMessages[locale] ?? kDrugLibraryMessages[VlLocale.zhCN]!;
