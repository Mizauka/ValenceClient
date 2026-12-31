# 30 数据集与 DDI

数据集与 DDI 配置的正文在外部包 `valence_drug_data_list`，引擎在 `valence_pkpd`。这里只写本仓依赖的部分：解析严格度、必填字段、本仓会读的键。

## §30.1 数据集资产

- 自 §10.9 起，客户端运行时默认不内置任何药物数据集，所有药物与 DDI 均由用户通过 §30.9 外部药物库（仓库链接 / ZIP / JSON）或手建自定义单药导入。
- `valence_drug_data_list` 仍作为 `dev_dependencies` 跨包契约测试夹具与首个标准外部药物库示范仓：已完成 RC/黑区清理（7 个数据集共 588 种药物与 510 份说明书，见 §10.9），当前契约测试固定在 `v0.3.0-alpha.4`。
- 每个数据集都是一个 JSON 数组或 `{ "drugs": [...] }`；字段命名 snake_case。

## §30.2 `DrugRecord` 必填字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `drug_id` | string | 非空；**跨全部数据集全局唯一** |
| `name` | string | 非空 |
| `routes` | array | 非空 |
| `parameters` | object | 见 §30.3 |
| `model_type` | string | `multiCompartment`、`trackedOnly` 等，见 `ModelType` |
| `tracked_only` | bool | 仅记录、不参与 PK 模拟 |
| `is_parent` | bool | 可选；显式声明该记录为同 `group_id` 物质族的母体基准，消除字典遍历顺序依赖 |

用户自定义药在引擎里标记为 `DrugSource.custom`，导出时走 `toRawJson()`。

## §30.3 参数要求

除 `tracked_only` / `ModelType.trackedOnly` 外：

| 条件 | 要求 |
| --- | --- |
| 所有 PK 记录 | `volume_of_distribution > 0` |
| `model_type == multiCompartment` | `k1_fast`、`k1_slow`、`hydrolysis_k2`、`formation_frac`、`depot_clearance` 全部 `> 0` |
| 其他模型 | `half_life > 0`、`ka > 0`、`bioavailability ∈ (0, 1]` |

以上由 `test/contract/dataset_engine_contract_test.dart` 逐条断言。

## §30.4 严格解析

- 内置数据集一律 `DrugRecord.fromRawJson(map, strict: true)`：缺字段或类型不对直接 `FormatException`，**不允许静默回退**。
- 用户备份里的自定义药是唯一例外，按 §20.8 先严格、后宽容。
- 改数据集时，契约测试必须整体通过；单条数据修不好就留在原仓修，不要在本仓加兼容分支。

## §30.5 剂量分级与 24 小时负荷

- 分级：轻 / 常用 / 强 / 危险。
- 给药表单按已登记剂量和 24 小时累计负荷做高危拦截。
- 具体阈值和判定函数在 `valence_pkpd`，本仓不重复定义。要在本仓展示新档位，先确认引擎已有对应 API。
- 无分级条目以顶层字段声明原因，引擎解析为 `DrugRecord.tiersNotApplicable` / `tiersStatus`，并以 `tiersUnavailableReason` 暴露：`tiers_not_applicable` 为原因键（如 `inhaled_mac`、`topical_local`、`metabolite_no_dosing`，开放词汇、原样保留）；`tiers_status: "no_verifiable_data"` 表示无可核实分级数据。两者与显式 `dosage_tiers` 并存时显式分级优先；无显式分级时引擎不合成估算分级（`getDosageTiers` 返回 `null`），客户端展示无分级文案。

## §30.6 DDI 配置加载

- 运行时 DDI 规则来自用户已安装并启用的外部药物库（§30.9 `ddi[]`），由 `lib/state/engine_store.dart` 合并去重后经 `DdiConfig.fromJson` 加载；未安装药物库时为空（`DdiConfig.empty`）。
- 跨包契约测试继续以 `DdiConfig.fromJson(json, strict: true)` 校验 `valence_drug_data_list` 中的参考 DDI 配置。
- 解析失败或资源缺失时退化为 `DdiConfig.empty`，UI 显示为空，不让应用崩溃。
- 界面只展示用户已启用分类/数据集中的类别。

## §30.7 严重度

`DdiSeverity` 取值（按严重度从低到高，与引擎 `_kSeverityRank` 一致）：

| 值 | 含义 | 运行时告警行为 |
| --- | --- | --- |
| `lowRisk` | 低风险 / 参考提示 | 仅在 DDI 查询表展示，不触发时间轴主动弹窗告警 |
| `synergy` | 协同 | 触发提示告警 |
| `caution` | 谨慎 | 触发注意告警 |
| `unsafe` | 不安全 / 应避免 | 触发高风险告警 |
| `danger` | 危险 / 禁忌 | 触发最高级危险拦截告警 |

证据降权：仅当规则 `sources` 全部以 `UNVERIFIED` 为前缀时（引擎 `DdiInteraction.unverifiedOnly`）才降权：不改变 `severity`、不删除规则，查询表仍展示（灰色 + 未经核实标注）；但与 `lowRisk` 一样不触发主动弹窗告警，也不进入多药聚合。同时带 FDA/文献来源的混合规则不降权，正常主动告警。当前 245 条中主动告警 233 条，仅查询展示 12 条（6 条 lowRisk + 6 条纯 UNVERIFIED）。

颜色与文案分别由 `ddiSeverityColor` / `ddiSeverityLabel` 决定，不要在页面里另写一套映射。

## §30.8 DDI 规则字段

每条规则支持跨类（`a != b`）与显式类内（`a == b`，如 `mood_stabilizer_anticonvulsant × mood_stabilizer_anticonvulsant`）配对，至少带：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `severity` | `DdiSeverity` | 见 §30.7 |
| `mechanism` | string | 机制键：`cns_sedation` / `serotonin_toxicity` / `seizure_threshold` / `cardiovascular_stimulant` / `lithium_toxicity` / `metabolic_hepatic` / `psychedelic_modulation` / `cyp_metabolic` / `qt_prolongation` / `hypotension` / `anticholinergic` / `other` |
| `sources` | array | 来源文献或链接；UI 在详情里展示 |
| `reviewed_at` | string | 最近复核日期 |

缺少 `sources` 或 `reviewed_at` 的规则不允许进数据集。

## §30.9 标准药物库包规范（`valence_library.json`）

自 §10.9 起，客户端安装后默认不加载任何内置药物，所有外部药物库通过统一的清单文件 `valence_library.json`（位于仓库根目录或 ZIP 根目录 / 单层包裹目录内）描述：

```json
{
  "schema_version": 1,
  "id": "valence-official-core",
  "name": "Valence Standard Drug Library",
  "version": "0.3.0",
  "description": "Curated HRT, OTC, general prescription, psychiatric & scheduled reference library (no RCs).",
  "author": "Mizauka",
  "homepage": "https://github.com/Mizauka/ValenceDrugDataList",
  "license": "CC-BY-SA-4.0",
  "datasets": [
    {
      "id": "hrt",
      "name": "HRT / Endocrine",
      "path": "assets/data/hrtDrugs.json",
      "kind": "hrt",
      "default_enabled": true
    }
  ],
  "ddi": [
    "assets/data/ddi/base.json",
    "assets/data/ddi/journal.json"
  ],
  "inserts": [
    "assets/data/inserts/hrt.json"
  ]
}
```

解析与导入规则：
- `schema_version`：当前支持 `1`，高于支持上限抛 `FormatException` 拒绝导入。
- `datasets[]`：每项指定 `id`、`name`、`path`（相对清单路径）、可选 `kind`（`hrt` / `general_otc` / `general_prescription` / `journal_common` / `journal_prescription` / `journal_class2` / `journal_class1` / `custom`）、可选 `journal_group` 与 `default_enabled`；药物条目走 `DrugRecord.fromRawJson`。
- `ddi[]`：可选 DDI JSON 相对路径列表，多库导入时按 `classes` 与 `(a, b)` 规则合并去重。
- `inserts[]`：可选说明书分片相对路径列表（`{ "<drug_id>": { ... } }`），导入后由 `PackageInsertRepository` 按 `drug_id` 索引。
- **来源解析**：
  - GitHub 仓库链接（`https://github.com/<owner>/<repo>`、`https://github.com/<owner>/<repo>/tree/<ref>`、`owner/repo`）：优先通过 `https://raw.githubusercontent.com/<owner>/<repo>/<ref>/valence_library.json` 拉取清单及引用文件（兼容原生与 Flutter Web CORS），未指定分支时依次尝试 `main`、`master`；
  - 直链清单 JSON URL（以 `.json` 结尾）：拉取清单并按同目录相对路径拉取引用文件，若目标本身为药物数组 JSON 则封装为单数据集库；
  - 直链 `.zip` URL 或本地 `.zip` 文件：解压后定位 `valence_library.json`（兼容 GitHub Download ZIP 的单层顶层目录）；若 ZIP 内无清单则自动扫描包内 `.json` 药物数组文件打包为药物库；
  - 本地 `.json` 文件：继续兼容旧版扁平 JSON 药物数组，自动封装为单个药物库。
- **ID 冲突策略**：同库 `id` 重复导入视为覆盖更新；跨库重复 `drug_id` 按启用库列表顺序后载入覆盖或保留原始 `drug_id`（以便与已记录剂量和 DDI 匹配），用户手建单药（`DrugSource.custom`）始终独立保存。

## §30.10 药理洗脱期字段（`ddi_washout_h`）

`DrugRecord` 可选顶层数值字段，用于为长洗脱或不可逆抑制剂声明超出主观药效时程的 DDI 活跃保护期（单位：小时）：

| 字段 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- |
| `ddi_washout_h` | number | 否 | 存在且非 `null` 时必须为有限正数（`> 0`）；覆盖氟西汀/去甲氟西汀（数周洗脱）或不可逆 MAOI（336 h / 14 天）等临床洗脱期 |

校验与计算规则：
- 严格模式（`strict: true`）：字段存在但非数值、非有限数或 `<= 0` 时直接抛 `FormatException`。
- 用户自定义药（§20.8 宽容恢复）：无效值丢弃并记警告，不阻断药物主体解析。
- DDI 活跃窗口判定：单次给药的活跃截止时间取 `max(effectOverH, pkClearanceEndH, doseTimeH + ddi_washout_h)`（缺省 `ddi_washout_h` 时取前两项最大值）。

## §30.11 活性代谢物链路字段（`active_metabolite`）

`DrugRecord` 可选顶层对象字段，用于描述「母药 → 活性代谢物」一阶串联转化（如氟西汀 → 去甲氟西汀、文拉法辛 → ODV、利培酮 → 9-OH-利培酮、地西泮 → 去甲地西泮、右美沙芬 → DXO），由引擎经 `stable3StepAmount` 求解：

| 字段 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- |
| `name` | string | 是 | 代谢物非空英文名 |
| `zh_name` | string | 否 | 代谢物中文展示名 |
| `formation_frac` | number | 是 | 母药转化为该活性代谢物的分数，`∈ (0, 1]` |
| `half_life` | number | 是 | 代谢物消除半衰期（小时），`> 0` |
| `volume_of_distribution` | number | 是 | 代谢物表观分布容积（L/kg），`> 0` |
| `molecular_weight` | number | 否 | 代谢物分子量（g/mol），存在时须 `> 0` |
| `k_form` | number | 否 | 母药转化速率常数（`h⁻¹`），存在时须 `> 0`；缺省时沿用母药消除速率 $k_e$ |
| `potency_ratio` | number | 否 | 相对母药的药效等效权重，存在时须 `> 0`；缺省 `1.0` |
| `ddi_class` | string | 否 | 代谢物独立所属的 DDI 类别 ID；若填写则必须存在于已加载的 DDI 类别表中 |

校验规则：
- 严格模式（`strict: true`）：字段存在且非 `null` 时必须为对象，缺任一必填子字段或数值越界直接抛 `FormatException`；非空 `ddi_class` 在跨包契约测试中校验其归属合法性。
- 用户自定义药（§20.8 宽容恢复）：若 `active_metabolite` 损坏或越界，丢弃该子对象并记一条警告，保留母药主记录。

## §30.12 体成分分布缩放与亲脂性扩展字段（预留接口）

为配合 `UserPhysiology`（身高/BMI、体脂率、LBM/TBW）实现亲水药与亲脂药的差异化 $V_d$ / $CL$ 缩放，在 `DrugRecord` 预留以下完全可选字段（缺省时由引擎按模型类型与药物类别自动推导，且纯体重模式下与历史公式逐位一致）：

| 字段 | 位置 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- | --- |
| `vd_scaling_mode` | 顶层 | string | 否 | 枚举：`auto`、`total_weight`、`lean_body_mass`、`total_body_water`、`lipophilic_composite`；`total_weight` 显式退回纯总体重线性缩放 |
| `log_p` | 顶层或 `parameters` | number | 否 | 辛醇-水分配系数 $\log P$，合法范围 `[-6, 12]`；未声明 `adipose_partition_weight` 时用于平滑推导脂肪组织分配权重 |
| `adipose_partition_weight` | `parameters` | number | 否 | 脂肪室分配权重 `∈ [0, 1]`（`0.0` 纯瘦体重/体水，`0.25` 等效总体重，`> 0.25` 亲脂脂肪蓄积） |

校验规则：
- 严格模式（`strict: true`）：若声明了 `vd_scaling_mode` 且值不在允许枚举内，或 `log_p` 非数值/超出 `[-6, 12]`，直接抛 `FormatException`。
- 化验分组扩展：客户端与引擎校准/预测管线支持将 `group_id: "SHBG"`（默认单位 `nmol/L`）作为 E2 HRT 场景下的实测 SHBG 锚点化验记录录入与校准。

