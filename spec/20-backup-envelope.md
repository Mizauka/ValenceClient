# 20 备份信封

本仓导入/导出的 JSON 信封。实现在 `lib/state/engine_persistence.dart`，行为由 `test/engine/backup_compatibility_test.dart` 固定。

**信封版本与应用版本号无关。** 应用 `pubspec.yaml` 的 `3.0.0-alpha.x` 不影响这里的 `version`。

## §20.1 版本常量

| 常量 | 值 | 位置 |
| --- | --- | --- |
| `minSupportedBackupVersion` | `1` | `EnginePersistence` |
| `currentBackupVersion` | `2` | `EnginePersistence` |
| `maxSupportedBackupVersion` | `2` | `EnginePersistence` |

导出时写 `currentBackupVersion`。

## §20.2 读取顺序与校验

1. `meta` 是对象且含 `version` → 取 `meta.version`。
2. 否则看根上的 `version`；**存在但不是整数时静默忽略**，按 v1 处理。
3. 两者都没有 → 按 v1 处理（兼容 Vue / 早期 2.0 导出）。

取值规则：

- `int` 接受；`num` 且等于自己的四舍五入值也接受（`2.0` → `2`）。
- 其他类型 → `FormatException('Invalid backup meta.version: …')`。
- `< minSupportedBackupVersion` → `FormatException`。
- `> maxSupportedBackupVersion` → `UnsupportedBackupVersionException`，带 `foundVersion` 与 `maxSupportedVersion`，不尝试读取。

## §20.3 顶层结构

核心保留键（`coreBackupKeys`），其他顶层键不归本模块所有：

| 键 | 类型 | 导出条件 | 说明 |
| --- | --- | --- | --- |
| `meta` | object | 总是 | `version`、`exportedAt`（UTC ISO-8601）；v1 迁移后另有 `migratedFromVersion` |
| `weight` | number | 总是 | 体重 kg |
| `events` | array | 总是 | 剂量事件，见 §20.4 |
| `customDrugs` | array | `includeExtras` 且非空 | `DrugRecord.toRawJson()` |
| `calibration` | object | `includeExtras` | `model` + `labResults`，见 §20.6 |
| `plans` | array | `includeExtras` 且非空 | 周期方案 |

非核心的顶层键整体当作外部切片保留（`extractExternalBackupSections`），重新导出时原样带回（`extraSections`），不与核心键冲突。

## §20.4 剂量事件字段

| 字段 | 类型 | 必填 | 说明 |
| --- | --- | --- | --- |
| `id` | string | 否 | 缺失时生成 UUID |
| `route` | string | 否 | 缺失按 `oral` |
| `ester` | string | 否 | 药物名或 id，经 `engine.resolveDrugId` 解析 |
| `timeH` | number | 否 | 相对时间（小时），缺失按 `0.0` |
| `doseMG` | number | 否 | 剂量（mg），缺失按 `0.0` |
| `member_id` | string | 否 | 也可写在 `extras` 里 |
| `extras` | object | 否 | 见 §20.5 |

药物 id 解析顺序：`extras.drug_id` → `ester` 经引擎解析。两者都拿不到，该事件跳过并记一条警告。

## §20.5 剂量附加字段（`extras`）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `drug_id` | string | 首选药物 id |
| `input_unit` | string | 用户输入的原始单位 |
| `member_id` | string | 成员归属 |
| `sublingual_tier` | string | 舌下档位 id |
| `sublingual_hold_min` | number | 含服时长（分钟） |
| `sublingual_theta` | number | 舌下吸收系数 |
| `gel_site` | string | 凝胶涂抹部位 id |
| `release_rate_ug_day` | number | 贴片标称释放速率；`<= 0` 丢弃 |
| `patch_wear_h` | number | 贴片佩戴时长；`<= 0` 丢弃 |
| `meal_state` | string | 口服给药进食状态枚举 ID：`fasted`（空腹）、`light`（轻食）、`full`（饱餐）；非法值忽略（见 §10.11、§30.15） |
| `consumption_duration_h` | number | 持续摄入时长（小时，如慢饮/缓慢滴注）；`<= 0` 丢弃 |

旧导出里的 camelCase 也认：`sublingualTier`、`gelSite`、`sublingualTheta`、`releaseRateUGPerDay`、`patchWearH`、`mealState`、`consumptionDurationH`。数字型旧档位按枚举下标收敛到合法范围。

全部字段都缺失或无效时，`extras` 解析为 `null`。

## §20.6 校准与化验

```json
"calibration": {
  "model": "<CalibrationModelType.id>",
  "labResults": [ "<LabResult.toJson()>" ]
}
```

## §20.7 v1 → v2 迁移

导入 v1 时自动迁移：

1. `weight_kg` → `weight`（仅当 `weight` 为空）。
2. `calibration` 是字符串，或为空但存在根上的 `lab_results` / `calib_model` → 经 `ValenceUserData.fromJson` 重建为 `{model, labResults}`。
3. 写 `meta.version = 2`、`meta.migratedFromVersion = 1`。

## §20.8 导入的宽容恢复与诊断

**内置数据集严格失败**（见 §30.4）；**用户自带的自定义药**先严格解析，失败再尝试恢复：

| 情况 | 处理 |
| --- | --- |
| `drug_id` 与 `name` 都为空 | 跳过，记警告 |
| `drug_id` 为空 | 由 `name` 生成 `custom_recovered_<slug>`，slug 为空则用 UUID |
| `name` 为空 | 用 `drug_id` 顶替 |
| 没有可用的数值参数且不是 `tracked_only` | 降级为 `tracked_only` + `model_type: tracked_only` |
| 恢复后仍解析失败 | 跳过，记警告 |

剂量事件逐条独立导入：单条坏数据只跳过该条，不影响后续事件。

导入报告 `BackupImportReport` 字段：

| 字段 | 说明 |
| --- | --- |
| `doses` / `drugs` / `labs` | 成功导入数 |
| `repairedDrugs` | 被修复的自定义药数 |
| `skippedDrugs` / `skippedDoses` | 跳过数 |
| `deferredDoses` | 因当前药物库为空或尚未安装对应库而暂存待重解析的旧版 `ester`-only 剂量数（见 §20.10） |
| `sourceVersion` | 源信封版本 |
| `warnings` | 逐条警告 |
| `hasDiagnostics` | 上面任一非零，或 `warnings` 非空 |

## §20.9 本地存储键（历史迁移键）

自 §10.7 起，下列 `SharedPreferences` 键仅作为旧版升级时的**一次性只读迁移源**；应用在首次打开加密 Drift 数据库并完成事务迁移后会自动删除这些明文键，不再向其中写入明文 JSON：

| 常量 | 键 |
| --- | --- |
| `userStorageKey` | `valence_user_json` |
| `customDrugsStorageKey` | `valence_custom_drugs_json` |
| `customDrugSetsStorageKey` | `valence_custom_drug_sets_json` |
| `dosesStorageKey` | `valence_doses_json` |
| `plansStorageKey` | `valence_plans_json` |
| `weightCacheKey` | `valence-weight-kg` |

## §20.10 外部药物库备份切片与空库遗留剂量暂存

为适配 §10.9 默认空药物库下的跨设备备份恢复与旧版升级，补充以下规则（不改变 `version = 2` 核心保留键 `coreBackupKeys`）：

1. **外部顶层切片 `drugLibraries`**（按 §20.3 作为非核心切片随全量备份导出，数组非空时写入）：
   每条记录保存已安装药物库的轻量元数据与启停偏好，不内嵌完整药物数组：
   | 字段 | 类型 | 必填 | 说明 |
   | --- | --- | --- | --- |
   | `id` | string | 是 | 药物库清单 `id`（见 §30.9） |
   | `name` | string | 是 | 展示名称 |
   | `version` | string | 否 | 导出时的库版本 |
   | `sourceKind` | string | 否 | `repo_url` / `zip` / `json` / `legacy_set` |
   | `sourceUrl` | string | 否 | 仓库或归档 URL（存在时支持导入后一键拉取恢复） |
   | `enabled` | bool | 否 | 整库启停状态，缺省 `true` |
   | `enabledDatasetIds` | array | 否 | 库内已启用的数据集 ID 列表 |
2. **导入与一键恢复**：
   - 导入含 `drugLibraries` 的备份时，已安装的同 `id` 药物库自动同步其 `enabled` 与合法的 `enabledDatasetIds`；尚未安装的库写入加密 KV（`pending_library_restores_v1`），并在药物库管理界面展示一键从 URL 恢复或本地重新导入引导。
   - 用户安装对应 `id` 或同源 URL 的药物库后，自动应用备份中记录的启停配置并清除对应待恢复条目。
3. **空库旧版 `ester`-only 剂量暂存**：
   - 导入缺少 `extras.drug_id` 但含非空 `ester` 的旧版剂量事件（或 §20.9 历史迁移产出的 `pending_legacy_doses_v1`）时，若当前已加载药物库无法解析该 `ester`，不得直接丢弃或提前删除 `pending_legacy_doses_v1`；应将其保留于加密 KV `pending_legacy_doses_v1` 并在 `BackupImportReport.deferredDoses` 中汇报。
   - 后续每当用户安装/启用药物库或新增自定义药物时，引擎自动重试解析暂存事件，解析成功即写入加密剂量表并重算曲线，仅在全部暂存事件解析完成后删除 `pending_legacy_doses_v1`。

## §20.11 生理体成分与激素结合档案切片（`physiology`）

为支持身高/BMI、体脂率驱动的 PK/PD 体成分缩放及 E2 HRT 场景下的 SHBG 与游离激素平衡预测，补充可选非核心顶层切片 `physiology`（不改变 `version = 2` 核心保留键 `coreBackupKeys`，旧版备份缺失该切片时按纯体重模式无损兼容）：

| 字段 | 类型 | 必填 | 约束与说明 |
| --- | --- | --- | --- |
| `height_cm` | number | 否 | 身高（cm），合法范围 `[80, 260]`；用于推导 BMI、Mosteller BSA 与性别中性 Janmahasatian FFM |
| `body_fat_percent` | number | 否 | 体脂率（%），合法范围 `[3, 70]`；存在时优先于 BMI 估算值 |
| `lean_body_mass_kg_override` | number | 否 | 预留的直接去脂体重 / LBM 实测覆盖值（kg），合法范围 `[15, 200]` |
| `albumin_g_l` | number | 否 | 血清白蛋白浓度（g/L），合法范围 `[15, 65]`，缺省 `43.0`（仅非默认值时导出） |
| `baseline_shbg_nmol_l` | number | 否 | 用户未用药/基线 SHBG（nmol/L），合法范围 `[5, 300]`；缺省时由中性基线与 BMI/体脂修饰推导 |
| `age_years` | number | 否 | 精确年龄（岁），合法范围 `[10, 120]`；同时存在 `age_bracket` 时以 `age_years` 为准 |
| `age_bracket` | string | 否 | 基于客观人体发育与药代动力学里程碑划分的年龄区间枚举 ID：`early_puberty`（10–13 岁）、`late_adolescence`（14–17 岁）、`young_adult`（18–25 岁）、`prime_adult`（26–39 岁）、`midlife`（40–59 岁）、`older_adult`（60–74 岁）、`advanced_age`（75+ 岁）；详见 §10.10 |
| `cyp_phenotypes` | object | 否 | 预留药物基因组酶表型映射（如 `{"CYP2D6": "IM"}`），衔接 P3 M5 |

导出与导入规则：
- 仅当至少存在一项非默认扩展生理字段（`UserPhysiology.hasExtendedProfile == true`）时在全量备份顶层写入 `physiology` 对象，同时在文件夹同步的 `user.json` 中通过 `ValenceUserData` 同口径持久化。
- 导入时宽容过滤越界或非数值字段（不中断核心剂量/化验恢复），并与根级 `weight` 合并写入加密数据库 `DbUserProfiles`（schema v3，扩展字段序列化在 `physiology_extras_json`）。
