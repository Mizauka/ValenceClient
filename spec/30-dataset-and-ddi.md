# 30 数据集与 DDI

数据集与 DDI 配置的正文在外部包 `valence_drug_data_list`，引擎在 `valence_pkpd`。这里只写本仓依赖的部分：解析严格度、必填字段、本仓会读的键。

## §30.1 数据集资产

- 自 §10.9 起，客户端运行时默认不内置任何药物数据集，所有药物与 DDI 均由用户通过 §30.9 外部药物库（仓库链接 / ZIP / JSON）或手建自定义单药导入。
- `valence_drug_data_list` 仍作为 `dev_dependencies` 跨包契约测试夹具与首个标准外部药物库示范仓：已完成 RC/黑区清理（7 个数据集共 588 种药物与 510 份说明书，见 §10.9），当前契约测试固定在 `v0.3.0-alpha.6`。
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
- `dosage_tiers` 字段语义（引擎 `DosageTiers`）：`light`/`common`/`strong`/`danger` 为分级阈值；`scope` 为 `single`（单次剂量分级，缺省）或 `daily`（每日总量分级，**不得读作单次量**）；`max_daily` 为参考日上限，`max_single` 为参考单次上限，`danger_single` 为单次危险警戒（`≥` 该值）。`dosage_tiers.routes[route]` 子对象未显式声明 `scope` 时继承外层 `dosage_tiers.scope`，亦可通过显式 `scope` 单独覆盖（例如口服日总量药物下的长效肌注单次储库途径）。`scope == "single"` 时，若未声明 `max_daily`，24 小时累计负荷仍按 `strong`/`danger` 升级警戒；若声明了 `max_daily`，超 `max_daily` 至少判 `strong`，且当 `danger >= max_daily` 时达到 `danger` 判 `danger`。客户端分级卡必须同时展示 `scope` 与存在的 `max_single`/`danger_single`，与引擎字段判定对齐。
- 无分级条目以顶层字段声明原因，引擎解析为 `DrugRecord.tiersNotApplicable` / `tiersStatus`，并以 `tiersUnavailableReason` 暴露：`tiers_not_applicable` 为原因键（如 `inhaled_mac`、`topical_local`、`metabolite_no_dosing`，开放词汇、原样保留）；`tiers_status: "no_verifiable_data"` 表示无可核实分级数据。两者与显式 `dosage_tiers` 并存时显式分级优先；带无分级标记且无显式分级时引擎不合成估算分级（`getDosageTiers` 返回 `null`），客户端展示无分级文案。无标记也无显式分级的记录（如用户自定义药）仍走引擎 curated/类别估算回退并标注估算。

## §30.6 DDI 配置加载

- 运行时 DDI 规则来自用户已安装并启用的外部药物库（§30.9 `ddi[]`），由 `lib/state/engine_store.dart` 合并去重后经 `DdiConfig.fromJson` 加载；未安装药物库时为空（`DdiConfig.empty`）。
- 跨包契约测试继续以 `DdiConfig.fromJson(json, strict: true)` 校验 `valence_drug_data_list` 中的参考 DDI 配置。
- 解析失败或资源缺失时退化为 `DdiConfig.empty`，UI 显示为空，不让应用崩溃。
- 界面只展示用户已启用分类/数据集中的类别。
- 药物记录可选顶层字段 `ddi_class_status: "none_confirmed"`（与非空 `ddi_class` 互斥）表示经药理复核确认不归属任何主 DDI 类；引擎解析为 `DrugRecord.ddiClassConfirmedNone`，此时 `classifyDrugDdiGroup` 必须返回 `null`，**严禁**再按 `category` 或 `DrugSource` 回退映射（但仍保留显式声明的 `secondary_ddi_classes` 与 `active_metabolite.ddi_class`）。

当前参考数据集共 50 个 DDI 类别（`base.json` 37 类 + `journal.json` 13 类，后者全部为 journal-only，须用户 opt-in 启用 journal 数据集后才参与告警）。类别 ID 是契约的一部分：改名/增删必须同步本表，`test/contract/readme_numbers_contract_test.dart` 逐 ID 断言本表与数据集一致。

| 类别 ID | 中文名 | 英文名 | 来源文件 | journal-only |
| --- | --- | --- | --- | --- |
| `hrt_endocrine` | HRT / 内分泌激素 | HRT / Endocrine | `base.json` | — |
| `alcohol` | 酒精 (乙醇) | Alcohol (Ethanol) | `base.json` | — |
| `alcohol_ghb` | GHB / 巴比妥 / 强镇静催眠药 | GHB / Barbiturates / Strong Sedative-Hypnotics | `base.json` | — |
| `benzodiazepine` | 苯二氮䓬类 | Benzodiazepines | `base.json` | — |
| `ssri` | SSRI / 血清素能抗抑郁药 (处方) | SSRIs / Prescription Serotonergic Antidepressants | `base.json` | — |
| `sedating_antidepressant` | 镇静性 / 三环类抗抑郁药 (SARI / NaSSA / TCA) | Sedating / Tricyclic Antidepressants (SARI / NaSSA / TCA) | `base.json` | — |
| `maoi` | 单胺氧化酶抑制剂 (MAOI) | MAOIs | `base.json` | — |
| `caffeine` | 咖啡因 | Caffeine | `base.json` | — |
| `lithium` | 锂盐 (心境稳定剂) | Lithium | `base.json` | — |
| `mood_stabilizer_anticonvulsant` | 非酶诱导抗癫痫 / 心境稳定剂 | Non-Enzyme-Inducing Anticonvulsants / Mood Stabilizers | `base.json` | — |
| `gabapentinoid` | 加巴喷丁类 (α2δ 配体) | Gabapentinoids | `base.json` | — |
| `sedating_antihistamine` | 镇静性抗组胺药 | Sedating Antihistamines | `base.json` | — |
| `antipsychotic` | 抗精神病药 (D2 拮抗/部分激动) | Antipsychotics | `base.json` | — |
| `estrogen` | 雌激素 | Estrogens | `base.json` | — |
| `lamotrigine` | 拉莫三嗪 | Lamotrigine | `base.json` | — |
| `valproate` | 丙戊酸类 | Valproate | `base.json` | — |
| `enzyme_inducing_anticonvulsant` | 强酶诱导剂 (CYP/P-gp, 旧 id 保留) | Strong Enzyme Inducers (CYP/P-gp; legacy id) | `base.json` | — |
| `z_drug` | Z 药 (唑吡坦/佐匹克隆类) | Z-Drugs (Zolpidem/Zopiclone-like) | `base.json` | — |
| `snri` | SNRI (5-HT/NE 再摄取抑制剂) | SNRIs | `base.json` | — |
| `gaba_b_agonist` | GABA-B 激动剂 | GABA-B Agonists | `base.json` | — |
| `muscle_relaxant` | 中枢性肌松药 | Central Muscle Relaxants | `base.json` | — |
| `qt_prolonging` | QT 延长药 (非精神科类) | QT-Prolonging Agents | `base.json` | — |
| `anticholinergic_agent` | 强抗胆碱能药 | Strong Anticholinergics | `base.json` | — |
| `hypotensive_agent` | 降压 / 交感抑制药 | Hypotensive / Sympatholytic Agents | `base.json` | — |
| `cyp_inhibitor` | CYP 抑制剂 (强/中) | CYP Inhibitors (Strong/Moderate) | `base.json` | — |
| `general_anesthetic` | 全身麻醉药 (吸入/静脉) | General Anesthetics (Inhaled/IV) | `base.json` | — |
| `serotonergic_supplement` | 血清素能补充剂 / 草药 | Serotonergic Supplements / Herbal | `base.json` | — |
| `opioid_antagonist` | 阿片受体拮抗剂 (逆转剂) | Opioid Antagonists (Reversal Agents) | `base.json` | — |
| `benzodiazepine_antagonist` | 苯二氮䓬拮抗剂 (逆转剂) | Benzodiazepine Antagonist (Reversal Agent) | `base.json` | — |
| `serotonin_1a_agonist` | 5-HT1A 部分激动抗焦虑药 | 5-HT1A Partial Agonist Anxiolytics | `base.json` | — |
| `kava` | 卡瓦 (镇静草药) | Kava (Sedative Herbal) | `base.json` | — |
| `orexin_antagonist` | 食欲素受体拮抗剂 (安眠) | Orexin Receptor Antagonists | `base.json` | — |
| `neurosteroid_gaba` | 神经甾体 GABA-A 正变构调节剂 | Neurosteroid GABA-A PAMs | `base.json` | — |
| `enzyme_inducer_moderate` | 中/弱酶诱导剂 | Moderate/Weak Enzyme Inducers | `base.json` | — |
| `nsaid` | 非甾体抗炎药 (NSAID) | NSAIDs | `base.json` | — |
| `pde5_inhibitor` | PDE5 抑制剂 | PDE5 Inhibitors | `base.json` | — |
| `disulfiram` | 双硫仑 / 醛脱氢酶抑制剂 | Disulfiram / ALDH Inhibitors | `base.json` | — |
| `opioid` | 阿片类 | Opioids | `journal.json` | 是 |
| `dxm` | 右美沙芬 (DXM) | DXM | `journal.json` | 是 |
| `dissociative` | 其他解离剂 | Dissociatives | `journal.json` | 是 |
| `stimulant` | 经典兴奋剂 (苯丙胺/哌甲酯/可卡因类) | Classic Stimulants (Amphetamine/Methylphenidate/Cocaine) | `journal.json` | 是 |
| `mdma_empathogen` | MDMA / 共情剂 | MDMA / Empathogens | `journal.json` | 是 |
| `psychedelic` | 致幻剂 | Psychedelics | `journal.json` | 是 |
| `cannabis` | 大麻类 | Cannabis | `journal.json` | 是 |
| `tramadol` | 曲马多 | Tramadol | `journal.json` | 是 |
| `sympathomimetic` | 拟交感 / 儿茶酚胺类 | Sympathomimetics / Catecholamines | `journal.json` | 是 |
| `nonstimulant_adhd` | 非兴奋 ADHD / NRI·NDRI 药 | Non-Stimulant ADHD Agents (NRI/NDRI) | `journal.json` | 是 |
| `wakefulness_agent` | 促醒药 (莫达非尼类) | Wakefulness Agents (Modafinil-like) | `journal.json` | 是 |
| `mild_stimulant` | 弱兴奋 / 黄嘌呤·益智类 | Mild Stimulants / Xanthines & Nootropics | `journal.json` | 是 |
| `serotonergic_opioid` | 血清素能阿片类 | Serotonergic Opioids | `journal.json` | 是 |

## §30.7 严重度

`DdiSeverity` 取值（按严重度从低到高，与引擎 `_kSeverityRank` 一致）：

| 值 | 含义 | 运行时告警行为 |
| --- | --- | --- |
| `lowRisk` | 低风险 / 参考提示 | 仅在 DDI 查询表展示，不触发时间轴主动弹窗告警 |
| `synergy` | 协同 | 触发提示告警 |
| `caution` | 谨慎 | 触发注意告警 |
| `unsafe` | 不安全 / 应避免 | 触发高风险告警 |
| `danger` | 危险 / 禁忌 | 触发最高级危险拦截告警 |

证据降权：仅当规则不含任何可核实监管/文献来源（如 `sources` 为空或全部以 `UNVERIFIED` 为前缀，见引擎 `DdiInteraction.unverifiedOnly`）才降权：不改变 `severity`、不删除规则，查询表仍展示（灰色 + 未经核实标注）；但与 `lowRisk` 一样不触发主动弹窗告警，也不进入多药聚合。同时带 FDA/文献来源的混合规则不降权，正常主动告警。当前 445 条中主动告警 295 条，仅查询展示 150 条。

颜色与文案分别由 `ddiSeverityColor` / `ddiSeverityLabel` 决定，不要在页面里另写一套映射。

## §30.8 DDI 规则字段

每条规则支持跨类（`a != b`）与显式类内（`a == b`，如 `opioid × opioid`、`benzodiazepine × benzodiazepine`）配对，至少带：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `severity` | `DdiSeverity` | 见 §30.7 |
| `mechanism` | string | 机制键：`cns_sedation` / `serotonin_toxicity` / `seizure_threshold` / `cardiovascular_stimulant` / `lithium_toxicity` / `metabolic_hepatic` / `psychedelic_modulation` / `cyp_metabolic` / `qt_prolongation` / `hypotension` / `anticholinergic` / `other` |
| `sources` | array | 来源文献或链接；UI 在详情里展示 |
| `reviewed_at` | string | 最近复核日期 |

缺少 `sources` 或 `reviewed_at` 的规则不允许进数据集。`dose_weighted: true` 仅允许用于药效随中枢镇静剂量负荷连续累加的 `cns_sedation` 规则，绝对禁忌（如 `maoi`）与纯代谢酶/QT/锂毒性规则不得开启镇静剂量降级/升级。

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
| `ddi_washout_h` | number | 否 | 存在且非 `null` 时必须为有限正数（`> 0`）；覆盖氟西汀/去甲氟西汀（数周洗脱）或不可逆 MAOI / 双硫仑（336 h / 14 天）等临床洗脱期 |

校验与计算规则：
- 严格模式（`strict: true`）：字段存在但非数值、非有限数或 `<= 0` 时直接抛 `FormatException`。
- 用户自定义药（§20.8 宽容恢复）：无效值丢弃并记警告，不阻断药物主体解析。
- DDI 活跃窗口判定：单次给药的活跃截止时间取 `max(effectOverH, pkClearanceEndH, activeMetaboliteClearanceEndH, doseTimeH + ddi_washout_h)`。

## §30.11 活性代谢物链路字段（`active_metabolite`）

`DrugRecord` 可选顶层对象字段，用于描述「母药 → 活性代谢物」一阶串联转化（如氟西汀 → 去甲氟西汀、文拉法辛 → ODV、安非他酮 → 羟基安非他酮、氯米帕明 → 去甲氯米帕明、利培酮 → 9-OH-利培酮、地西泮 → 去甲地西泮、右美沙芬 → DXO），由引擎经 `stable3StepAmount` / 首过两步解求解：

| 字段 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- |
| `name` | string | 是 | 代谢物非空英文名 |
| `zh_name` | string | 否 | 代谢物中文展示名 |
| `formation_frac` | number | 是 | 母药（或首过提取部分）转化为该活性代谢物的分数，`∈ (0, 1]` |
| `half_life` | number | 是 | 代谢物消除半衰期（小时），`> 0` |
| `volume_of_distribution` | number | 是 | 代谢物表观分布容积（L/kg），`> 0` |
| `molecular_weight` | number | 否 | 代谢物分子量（g/mol），存在时须 `> 0` |
| `potency_ratio` | number | 否 | 相对母药的**药效学（PD）等效权重**，存在时须 `> 0`；缺省 `1.0`。**严禁**乘入物理血药浓度 `concentrations` / `metaboliteConcentrations`，仅驱动 PD 效应与耐受（`effectConcentrations`） |
| `presystemic` | bool | 否 | 缺省 `false`；为 `true` 时表示口服首过消除（$f_a - F_{\text{parent}}$）按 `formation_frac` 直接在肠道/肝脏首过转化为该活性代谢物（以吸收速率 $k_a$ 入血），解决高首过药（如安非他酮、右美沙芬、文拉法辛）代谢物被 $F_{\text{parent}}$ 漏算的问题 |
| `oral_absorption_frac` | number | 否 | 口服肠道吸收分数 $f_a \in (0, 1]$，缺省 `1.0`；配合 `presystemic: true` 计算首过生成量 $\max(0, f_a - F_{\text{parent}}) \cdot f_m$ |
| `active_moiety_sum` | bool | 否 | 物理血药曲线 `SimulationOutput.concentrations` 是否输出「母药 + 活性代谢物」未加权物理浓度总和（对应 AGNP 活性总和 TDM 窗）；缺省在 `potency_ratio == 1.0` 时为 `true`、否则为 `false`（如氯氮平 TDM 仅测母药、可待因/曲马多为异构前药，均置 `false`） |
| `ddi_class` | string | 否 | 代谢物独立所属的 DDI 类别 ID；若填写则必须存在于已加载的 DDI 类别表中，并由 `classifyDrugDdiClasses` 纳入交互判定 |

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

## §30.13 `estimated_pk` / `estimated_params` 参数置信度（per-parameter）

`DrugRecord` 可选顶层字段（等价接受键名 `estimated_pk`、`estimated_params`、`estimated_parameters`、`estimated_pk_parameters`），声明哪些 PK 参数是分类估算值而非有来源依据的实测/文献值：

| 形式 | 类型 | 语义 |
| --- | --- | --- |
| 旧格式 | bool | `true` = 全部参数为分类估算；`false`/缺省 = 无估算标记 |
| per-parameter | object / array | 对象键为 `parameters` 中的参数名（如 `half_life`、`ka`、`volume_of_distribution`、`bioavailability`），值为 `true` 或非 `measured`/`sourced` 的字符串表示该参数为估算；数组形式列出估算参数名 |

规则：
- 两种形式等价地驱动引擎 `DrugRecord.estimatedPkParameters` 与客户端展示（`lib/state/estimated_pk_detail.dart`）：旧格式显示整体估算说明；per-parameter 形式逐参数标注（参数行后缀 + 列明估算参数的置信度说明，四语）。
- 未在 per-parameter 对象中出现的参数按有来源依据处理；全部为 `false` 或对象为空时 `DrugRecord.estimatedPk` 为 `false`。

## §30.14 分布容积基准（`vd_basis`）、别名盐基/前药折算与生物效价单位

为消除表观分布容积二次乘算生物利用度（$C \propto F^2$）、盐基/前药别名丢失摩尔折算及 `IU` 单位无法换算质量的问题，规定以下可选字段契约：

| 字段 | 位置 | 类型 | 约束与语义 |
| --- | --- | --- | --- |
| `vd_basis` | 顶层或 `route_params[route]` | string | 允许值：`V1`/`Vss`/`Vz`（无 $F$ 污染的真实容积 $V_d$）；`Vd/F`/`VdF`/`vd_over_f`/`V1/F`/`Vss/F`/`Vz/F`（口服表观容积 $V_d/F$，引擎自动按 $V_{d,\text{true}} = (V_d/F)\cdot F_{\text{oral}}$ 还原，避免生物利用度二次乘算）；`unknown`（经核查文献未区分基准，解析为 `null` 并按原值处理，严格模式不报错）；其他非法值在 `strict: true` 下抛 `FormatException` |
| `vd_basis_note` | 顶层 | string | 可选文献溯源备注，原样保留 |
| `alias_of` | 顶层 | string | 指向规范主记录 `drug_id`；`simulatePk` 归并模拟时**必须保留被给药别名记录自身的盐基/前药折算系数**（`parameters.equivalence_factor`，缺省时若两记录均含有效分子量则按 $\text{MW}_{\text{target}} \cdot \text{stoichiometry} / \text{MW}_{\text{dosed}}$ 折算剂量） |
| `molar_stoichiometry` | `parameters` | number | 1 mol 给药盐/前药解离生成的活性离子摩尔数（`> 0`，缺省 `1.0`；如碳酸锂 $\text{Li}_2\text{CO}_3 \to 2\text{ Li}^+$ 为 `2.0`），参与摩尔浓度换算（`mg/L ↔ mmol/L`）与盐基等效质量推导 |
| `iu_potency_mg_per_iu` | `parameters` | number | 国际单位质量当量（`mg/IU`，`> 0`，如催产素 `0.00167`），供 `dose_unit == "IU"` 的记录精确换算质量剂量 |

## §30.15 多相制剂释药（`release_profile`）与进食延迟字段（`meal_lag_scale`）

`DrugRecord` 可选顶层字段，用于精确描述多相缓释制剂（如双峰微丸、OROS 升序渗透泵、肠道缓转化前药）及口服餐后胃排空 `Tmax` 延迟（见 §10.11）：

| 字段 | 位置 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- | --- |
| `release_profile` | 顶层 | object | 否 | 含必填非空数组 `phases` 与可选 `relative_bioavailability`（`∈ (0, 2]`，缺省 `1.0`） |
| `release_profile.phases[]` | 子项 | object | 是 | 每项含：`fraction`（`> 0`，引擎按正项总和归一化）、`lag_h`（`>= 0`，缺省 `0.0`）、`kind`（`first_order` / `first_order_half_life` / `zero_order`）；`first_order` 可选 `tmax_h > 0` 或 `ka > 0`（均缺省时继承母药口服 `ka`），`first_order_half_life` 必填 `half_life_h > 0`，`zero_order` 必填 `duration_h > 0` 与可选 `ascending: bool`（缺省 `false`） |
| `meal_lag_scale` | 顶层或 `parameters` | number | 否 | 口服餐后胃排空延迟缩放系数（`∈ [0, 5]`，缺省 `1.0`；前药血浆水解或不受食物影响制剂可设 `0.0`–`0.4`），乘以 `DoseExtras.mealState` 基准延迟（`fasted: 0 h`、`light: 0.4 h`、`full: 0.9 h`）平移口服起始吸收时刻 |

校验规则：
- 严格模式（`strict: true`）：`release_profile` 存在时必须为含至少 1 个合法相位的对象，`kind` 非法或对应必填时长/速率 `<= 0` 或出现未知键名直接抛 `FormatException`；`meal_lag_scale` 非有限数或超出 `[0, 5]` 抛 `FormatException`。
- 用户自定义药（§20.8）：损坏的子对象丢弃并记警告，回退常规单相吸收。

## §30.16 通用米氏饱和动力学字段（`saturable_kinetics`）

`DrugRecord` 可选顶层对象字段，为非 `widmark_bac` 药物声明容量限制清除（如苯妥英、GHB）或容量限制前药生物活化（如可待因 → 吗啡、二甲磺酸赖右苯丙胺 → 右苯丙胺）：

| 字段 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- |
| `mode` | string | 是 | `elimination`（中央室米氏饱和清除）或 `activation`（饱和前药转化为活性代谢物/母体） |
| `km_mg_l` | number | 是 | 米氏常数 $K_m$（mg/L，中央室浓度基准），`> 0` |
| `vmax_mg_h_kg` | number | 是 | 单位体重最大反应速率 $V_{\max}$（mg/h/kg），`> 0`，随个体清除乘子、有效体重与异速生长因子缩放 |
| `parent_renal_ke` | number | 否 | 仅 `activation` 模式可选：饱和转化之外的一阶并行非活性消除速率（$\text{h}^{-1}$，`>= 0`，缺省 `0.0`），刻画极高剂量前药饱和时原型经肾排泄造成的生物利用度封顶 |

校验规则：
- 严格模式（`strict: true`）：`mode` 非允许枚举、`km_mg_l` / `vmax_mg_h_kg <= 0`、`parent_renal_ke < 0` 或出现未知键名时直接抛 `FormatException`。
- `activation` 模式可与 §30.11 `active_metabolite` 协同：物理母药浓度与饱和生成的活性代谢物浓度均由 RK4 分段硬事件积分器输出，严格遵守物理浓度与 `potency_ratio` 解耦原则。

## §30.17 代谢酶与转运体角色字段（`cyp_roles`）

`DrugRecord` 可选顶层数组字段，供机械 PK-DDI 双向评估器（ICH M12 分级）与多药动态清除缩放核消费：

| 字段 | 类型 | 必填 | 约束与语义 |
| --- | --- | --- | --- |
| `pathway` | string | 是 | 标准酶/转运体标识：`CYP3A4`、`CYP2D6`、`CYP2C19`、`CYP2C9`、`CYP1A2`、`CYP2B6`、`CYP2E1`、`UGT1A4`、`UGT2B7`、`P_GP`、`BCRP`、`MAO_A`、`MAO_B`、`CES1`、`ALDH2`（其中 `P_GP`/`BCRP`/`MAO_A`/`MAO_B` 仅参与 DDI 告警，不乘入肝清除 `clMult`；`CYP2D6` 忽略错误声明的诱导剂） |
| `role` | string | 是 | `substrate`、`inhibitor`、`inducer` |
| `tier` | string | 严格必填 | 对 `inhibitor`/`inducer`：`weak` / `moderate` / `strong`；对 `substrate`：`substrate` / `moderate_sensitive` / `sensitive` / `narrow_ti`（严格模式缺省直接报错） |
| `fm` | number | `substrate` 严格必填 | 仅 `substrate` 使用：该通道占总清除（或前药活化）的分数 `∈ (0, 1]`；与 `narrow_ti` 临床治疗窗概念解耦（严格模式底物缺省 `fm` 直接报错） |
| `prodrug_activation` | bool | 否 | 缺省 `false`；为 `true` 时表示该底物通道负责前药生物活化（如可待因/曲马多经 `CYP2D6`）：遭遇抑制剂判定为药效丧失（`efficacy_loss`）并下调活性代谢物生成，遭遇诱导剂上调活性生成 |
| `mbi` | bool | 否 | 缺省 `false`；机理型不可逆抑制剂标记（如帕罗西汀、氟西汀、MDMA），赋予停药后 7 日酶失活洗脱窗（诱导剂为 14 日） |
| `c50_nm` / `ki_nm` | number | 否 | 抑制剂表观游离 $K_i$ 或诱导剂 $EC_{50}$（nM，`> 0`）；**仅当显式声明且分子量有效时才启用定量 PK 曲线动态清除/活化缩放**，缺省时安全降级为定性 DDI 告警（禁止拿主观中枢 $EC_{50}$ 冒充肝酶亲和力） |
| `fu_plasma` | number | 否 | 施害药血浆游离分数 $f_{u,p} \in (0, 1]$，与 `c50_nm` 联用时按游离浓度 $C_u = C_{\text{total}} \cdot f_{u,p}$ 计算酶占据度 |
| `source` | string | 否 | 可选文献/说明书溯源字符串，附加于机械 CYP 告警的 `sources` 中 |

校验规则：
- 严格模式（`strict: true`）：元素非对象、出现未知键名、`pathway`/`role`/`tier` 缺失或不在允许枚举内、`substrate` 缺少显式 `fm`、`fu_plasma ∉ (0, 1]`，或同记录全部非前药活化底物的显式 `fm` 之和 `> 1.0001` 时直接抛 `FormatException`。

## §30.18 多尺度对数耐受与睡眠/IIV 可选扩展字段（`tolerance_model`、`sleep_pharmacology`）

`DrugRecord` 可选顶层对象字段，用于精细覆盖引擎按药理类别内置的三层耐受动力学参数与睡眠/穿戴耦合参数（缺省时引擎按靶点与类别表自动匹配，100% 向后兼容）：

1. **`tolerance_model`**：
   - `receptor_class`（string，可选）：`psychedelic_5ht2a`、`mu_opioid`、`catecholamine_stimulant`、`serotonergic_releaser`、`gaba`、`nmda_antagonist`、`cannabinoid_cb1`、`adenosine`、`nicotinic`、`alpha2_agonist`、`beta_blocker`、`alpha2_delta`、`unknown`（`unknown` 不凭空生成耐受移位，`adaptiveShiftMax = 0.0`）。
   - `acute_max`、`tau_acute_h`、`adaptive_max`、`tau_adaptive_d`、`deep_max`、`tau_deep_d`、`synthesis_max`、`tau_synthesis_d`（number，可选，`max >= 0`、`tau > 0`）。
   - `heavy_ceiling_mg`（number，可选，`> 0`；缺省取 `dosage_tiers.max_daily` 或 `dosage_tiers.strong`）：深层耐受剂量升级门控分母。
   - `intrinsic_efficacy`（number，可选，`∈ [0.0, 1.0]`，缺省 `1.0`）：允许 `0.0` 表示纯竞争性拮抗剂（如纳洛酮，产生零激动剂耐受驱动并按 Gaddum 竞争降低合并激动剂驱动），`0.35` 表示部分激动剂（如丁丙诺啡）。
   - `suppresses_serotonin_synthesis`（bool，可选，缺省 `false`）：开启 MDMA 类慢速色氨酸羟化酶恢复池。
   - `modulates`（array，可选）：耐受调制边 `[{"target_class": "<receptor_class>", "mu_factor": 0.55}]`（`mu_factor ∈ [0, 2]`，`< 1` 为在体时减缓目标受体耐受发展，如 NMDA 拮抗剂调制 `mu_opioid` / `catecholamine_stimulant`）。
2. **`sleep_pharmacology`**：
   - 全部数值字段均按**逐字段覆盖（field-level merge）**合并至机制默认值上：仅声明 `iiv` 或 `hr_bpm_at_ec50` 时不会把未填通道归零。
   - `wake_drive`（`>= 0`，促醒权重）、`sedation_drive`（`>= 0`，镇静促眠权重）、`adenosine_blockade`（`∈ [0, 1]`，腺苷 $A_{2A}$ 过程 S 阻断系数，如咖啡因）、`melatonin_drive`（`>= 0`，MT1/MT2 昼夜节律推进系数）、`hr_bpm_at_ec50`（number，`∈ [-80, 80]`，单次常规 $EC_{50}$ 浓度下的预期心率偏移 $\Delta\text{HR}$，供穿戴心率校准参考）。
   - `iiv`（object，可选）：`omega_cl`、`omega_lag`、`omega_ec50`（`∈ (0, 1.5]`），供无血检时的 P10/P50/P90 3 点 Gauss-Hermite 正交求积与行为/穿戴 MAP 先验使用。
3. 严格模式（`strict: true`）：`tolerance_model`、`tolerance_model.modulates[]`、`sleep_pharmacology`、`sleep_pharmacology.iiv` 出现任意未知键名或越界数值时均直接抛 `FormatException`。

