# 30 数据集与 DDI

数据集与 DDI 配置的正文在外部包 `valence_drug_data_list`，引擎在 `valence_pkpd`。这里只写本仓依赖的部分：解析严格度、必填字段、本仓会读的键。

## §30.1 数据集资产

- 自 §10.9 起，客户端运行时默认不内置任何药物数据集，所有药物与 DDI 均由用户通过 §30.9 外部药物库（仓库链接 / ZIP / JSON）或手建自定义单药导入。
- `valence_drug_data_list` 仍作为 `dev_dependencies` 跨包契约测试夹具与首个标准外部药物库示范仓：其 `main` 分支已完成 RC/黑区清理（7 个数据集共 586 种药物与 510 份说明书，见 §10.9），在下一个正式 tag 发布并执行 `scripts/bump.sh` 前，本仓契约测试暂固定在已发 tag `v0.2.0-alpha.6`。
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

## §30.6 DDI 配置加载

- 运行时 DDI 规则来自用户已安装并启用的外部药物库（§30.9 `ddi[]`），由 `lib/state/engine_store.dart` 合并去重后经 `DdiConfig.fromJson` 加载；未安装药物库时为空（`DdiConfig.empty`）。
- 跨包契约测试继续以 `DdiConfig.fromJson(json, strict: true)` 校验 `valence_drug_data_list` 中的参考 DDI 配置。
- 解析失败或资源缺失时退化为 `DdiConfig.empty`，UI 显示为空，不让应用崩溃。
- 界面只展示用户已启用分类/数据集中的类别。

## §30.7 严重度

`DdiSeverity` 取值（按严重度从低到高）：

| 值 | 含义 |
| --- | --- |
| `lowRisk` | 低风险 |
| `caution` | 谨慎 |
| `danger` | 危险 |
| `unsafe` | 禁用 |
| `synergy` | 协同 |

颜色与文案分别由 `ddiSeverityColor` / `ddiSeverityLabel` 决定，不要在页面里另写一套映射。

## §30.8 DDI 规则字段

每条规则至少带：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `severity` | `DdiSeverity` | 见 §30.7 |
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
