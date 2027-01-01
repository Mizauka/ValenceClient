# 任务台账

所有任务的唯一进度记录。对话里说「做完了」不算，改这里才算。改之前先读 `.agents/rules/plan.md`。

| 序号 | 任务 | 说明 | 依赖 | 状态 |
| --- | --- | --- | --- | --- |
| 1 | 补文档缺陷 | 原 `DEFECTS.md` #1–#9（CI 权限与工作流去重、README/SDK 对齐、§10.8 Web 与 `PARITY.md`、release 日志收口、5 个超大 Dart 文件拆分）全部修复并验证，已归档删除 `DEFECTS.md` | — | 已完成 |
| 2 | 适配 Drift 加密数据库 | 全量用户与隐私偏好迁入 Drift + sqlite3mc 加密库、自动迁移并清除旧明文 JSON、支持可选应用密码锁（见 §10.7、§20.9） | — | 待验证 |
| 3 | PK/PD P0 药理事实与减害修复 | 已在 `valence_pkpd` / `valence_drug_data_list` `v0.3.0-alpha.1` 落地并同步本仓：EC50 70 kg 参考体重、DDI PK 清除尾与 `ddi_washout_h`（§30.10）、精神科 D2 部分激动剂 / `PdTargetGroup.net` / 窄治疗窗线性窗、贴片皮肤储库 `k_skin` 与生物利用度修复（详见 `plan/pkpd_todo.md` P0） | 12 | 已完成 |
| 4 | PK/PD P1 校准与数值架构升级 | 已在 `valence_pkpd` / `valence_drug_data_list` `v0.3.0-alpha.1` 与本仓落地：2×2 两分量 Kalman/MAP 校准中位数中心、校准后 PK（`[0.25x, 4.0x]` 夹紧）闭环回灌 PD/耐受及四语 UI 标注、PK 自适应事件网格、因果耐受池与前向洗脱 ETA、效应室精确斜坡积分、二房室异速生长与活性代谢物链路（§30.11）（详见 `plan/pkpd_todo.md` P1） | 3, 12 | 已完成 |
| 5 | PK/PD P2 客户端工具与性能 | 已完成 CDC 2022 统一 MME、稳态计算器 $k_a$ Bateman 叠加、体内清除曲线扫描 ETA、摩尔换算分子量显式校验与跨途径负荷折算（`v0.3.0-alpha.1`）、客户端全链路安全换算防护及原生常驻 Worker Isolate 重算（详见 `plan/pkpd_todo.md` P2） | — | 已完成 |
| 6 | 清理 DrugDataList RC 并标准化药物库格式 | 删除 `ValenceDrugDataList` 全部实验性化学品（RC）与黑区（保留 7 个数据集共 586 种药物与 510 份说明书），新增标准 `valence_library.json` 清单规范（见 §10.9、§30.9） | — | 已完成 |
| 7 | 客户端默认空库与药物库系统升级 | 安装后默认无内置药物，自定义药物集升级为药物库管理：支持填写仓库链接（GitHub/清单/ZIP URL）或本地选择 ZIP/JSON 导入、启停、更新与删除，加密落库；自动测试全绿，待真机/实测联调验收（见 §10.9、§30.9） | 6 | 待验证 |
| 8 | 补齐空库导入备份的药物库恢复与遗留解析 | `spec/20` 新增 `drugLibraries` 外部切片与空库 `ester`-only 剂量暂存契约；修复默认空库导入旧备份及 `LegacyPrefsMigration` 过早丢失未解析剂量问题；安装新库后自动重解析待定剂量并提供一键恢复引导（见 §10.9、§20.10） | 7 | 已完成 |
| 9 | 同步 §10.9 外部包 tag、契约测试与双语文档 | 已同步双语 README、`pubspec.yaml`（`valence_pkpd` / `valence_drug_data_list` 升级至 `v0.3.0-alpha.2` 并重生成 `pubspec.lock`）、`spec/INDEX.md` / `spec/30` 与跨包契约测试（7 数据集 586 药、510 份说明书及 §30.10/§30.11 严格解析验证）（见 §10.9、§30.1、§30.9） | 6, 7 | 已完成 |
| 10 | 修复 Android Release 签名配置与 versionName 硬编码 | `android/app/build.gradle.kts` 改用 `flutter.versionName`、清理模板 TODO、支持 CI/本地 Keystore 环境变量固定签名（无配置时回退 debug 签名供 PR 验证）并同步 `.github/workflows/build.yml` | — | 待验证 |
| 11 | 补齐分层依赖与平台桥接架构守卫测试 | 新增 `test/architecture/layer_imports_hygiene_test.dart`，固化 `.agents/rules/architecture.md` 单向分层 import 规则与禁止 `ui/`/`features/` 直接使用 `dart:io`、`Platform.isX` 或 `MethodChannel` | — | 已完成 |
| 12 | 补齐 spec/30 药理扩展字段契约 | 在 `spec/30-dataset-and-ddi.md` 登记 `ddi_washout_h`（§30.10）与 `active_metabolite`（§30.11）字段与严格解析规则，作为 `#3`、`#4` 前置契约 | — | 已完成 |
| 13 | PK/PD P3 混合半机理分子动力学演进 | 引入可选 `molecular_pk` 层（动态 CYP/UGT/CES 酶池与 PK 级 DDI 曲线调制、Well-Stirred 首过、Vermeulen SHBG 游离激素平衡、脑内 $K_{p,uu}$ 与 $k_{\text{on}}/k_{\text{off}}$ 滞后、个体酶活性校准，详见 `plan/pkpd_todo.md` P3 #14–#18） | 4, 5 | 计划中 |
| 14 | 引入 BMI/体脂率 PK/PD 体成分接口与 E2 HRT SHBG 预测 | 升级 `valence_pkpd` 至 `v0.3.0-alpha.3`，登记 §20.11 `physiology` 切片与 §30.12 `vd_scaling_mode`/`log_p` 预留字段，落地加密数据库 v3 迁移、设置页身高/BMI/体脂率配置、SHBG 化验组录入与 E2 HRT 动态 SHBG/游离 E2 预测面板 | 2, 4, 5 | 已完成 |
| 15 | 修复体成分 PK/PD 与 E2 SHBG 审查问题 | 修复 `valence_pkpd` 门脉首过解析 Bateman 闭式解与 EV 截断、SHBG 化验窗边界与停药后指数衰减、因果 CPA/MPA 修饰、显式体脂率优先级、稳态窗去预填充、`bi_exponential` 与母体/尾窗缩放一致性；修复客户端清除选填保留扩展字段、SHBG 卡片无框风格与停药隐藏、移动端时间轴 SHBG 摘要条与血检轨过滤；已随 `valence_pkpd v0.3.0-alpha.4` 锁定并完成双仓自动化回归 | 14 | 已完成 |
| 16 | 接入精确年龄与客观人体发育年龄区间 PK/PD 模型 | 在 `valence_pkpd v0.3.0-alpha.4` 与客户端接入可选精确年龄（`10–120` 岁）与 7 档基于客观人体发育里程碑的 `AgeBracket`，覆盖 BMI 肌少症修正、肾/肝 I 相/肝 II 相清除率随龄缩放、Widmark 体液衰减与全生命周期 SHBG 基线修饰，补齐 §10.10/§20.11 契约、四语文案、设置页 UI 与双仓回归测试（已锁定 `v0.3.0-alpha.4` 且 CI-clean 自动化测试全绿，待真机 UI 验收） | 14, 15 | 待验证 |
| 17 | 药理学/PKPD 与数据集全仓审计修复 | 系统修复 `ValencePKPD`（`v0.3.0-alpha.5`：MAP 全路径清除缩放、显式 `is_parent`、未知单位与 Widmark 换算、二室退化诊断、耐受下限/EC50、活性代谢物父药 $k_e$、SHBG 平滑过渡、180d 尾窗与类内 DDI）、`ValenceDrugDataList`（`v0.3.0-alpha.3`：单位/半衰期/F/Vd/非口服途径/酯途径/重复药/`ddi_class`/`estimated_pk`/101 条 DDI 规则）及本仓 `spec/30` 严重度排序、四语外链、文档/夹具清理与 `hasUncertaintyBand` 图表守卫 | 9, 16 | 已完成 |
| 18 | 介绍页与客户端链接/数字/许可对齐及诊断标志展示 | 旧应用仓名→`ValenceClient`、DDI 101、引擎 GPL-3.0 标注与 `hasUncertaintyBand` 无不确定性带提示（四语）；`betaTargetUnreachable` 已在药物详情页接入（徽章+诊断文案四语，含表观半衰期徽章与 alias 历史匹配），本地经 gitignored `pubspec_overrides.yaml` 指向同级 `ValencePKPD`；待引擎提交打 tag 后走 `scripts/bump.sh` 锁定并删除 overrides，待数据集 manifest 三个 journal 集改 `default_enabled=false` 与 opt-in 文案对齐 | 17 | 开发中 |
| 19 | curated fallback tiers 漂移治理 | 审计引擎 `_kCuratedDosageTiers`（88 项）与数据集 `dosage_tiers`：全部 75 个重叠条目已在 `valence_pkpd v0.3.0-alpha.8` 与数据集 SSOT 逐字段对齐、13 个孤儿条目已删除，`test/contract/curated_tiers_drift_test.dart` 零漂移通过 | 18 | 已完成 |
| 20 | DDI UNVERIFIED 降权与 tiers_not_applicable 同步 | 引擎 `DdiInteraction.unverifiedOnly`（sources 全部为 `UNVERIFIED` 前缀；混合 FDA/文献来源仍主动告警）不触发主动告警/聚合、查询表灰色标注四语；`tiers_not_applicable`/`tiers_status` 解析与无分级文案四语（见 §30.5、§30.7）；已通过 `scripts/bump.sh` 锁定 `valence_pkpd v0.3.0-alpha.8` 与 `valence_drug_data_list v0.3.0-alpha.6` | 18 | 已完成 |
| 21 | 第四轮修复 D：客户端 + 介绍页 | CSV 导出 CI 守卫、betaTargetUnreachable 诊断测试、spec §30 类别表与数字契约测试、estimated_pk per-parameter 展示（§30.13）、tiers scope/maxSingle/dangerSingle 展示；已完成 Flutter 3.50 静态分析与 202 项全量测试验证 | 20 | 已完成 |
| 22 | 药理学医学事实全量审计修复与跨仓 Agent 防呆规范 | 全量修复三仓药理/PKPD/DDI/说明书事实与契约失配（锂盐与前药 `alias_of` 摩尔折算、`vd_basis` 表观容积、首过活性代谢物与物理浓度/PD 效价解耦、`ddi_class_status` 回退击穿、致命禁忌漏报与机制写反、非口服途径/半衰期/储库 `scope`、30 份 DailyMed 污染说明书、客户端次靶点 `SERT` 与 EV 回退参数、75 项 curated 分级同步），输出根因复盘写入三仓 `AGENTS.md`/`CLAUDE.md`/`.agents/rules/`，已锁定 `valence_pkpd v0.3.0-alpha.8` 与 `valence_drug_data_list v0.3.0-alpha.6` 并随 `v3.0.0-alpha.8` 发版（见 §30.5–§30.8、§30.10–§30.11、§30.13–§30.14） | 17, 21 | 已完成 |
| 23 | 编写药物库维护与跨仓审计/发版 Skills | 在 `ValenceDrugDataList/.agents/skills/` 落地 `add-or-edit-drug`、`edit-ddi-matrix`、`curate-package-insert`（附零依赖 Python 校验脚本，全库实跑 0 错误），在 `ValenceClient/.agents/skills/` 落地 `pharmacology-audit` 与 `cross-repo-release`，并在双仓 `CLAUDE.md` 登记索引 | 22 | 已完成 |
| 24 | 落地 P0–P2 多尺度机理 PK/PD 升级与穿戴设备通用接口 | 在 `valence_pkpd` 实现三层对数耐受+差异化安全终点+Gaddum 交叉占有+耐受调制边、多相缓释与进食/摄入时长卷积、分段 RK4 米氏饱和清除/前药活化、ICH M12 双向 CYP 酶机理 DDI+动态清除/活化缩放+时变联合呼吸抑制负荷、Borbély 睡眠地平线+求积 IIV 置信带及穿戴（心率/运动去混杂/睡眠/打卡）阻尼 LM MAP 反演核；在 `valence_drug_data_list` 补充 14 项代表药物示范元数据；在 `ValenceClient` 落地 `WearableTelemetryAdapter`/`WearableTelemetryRegistry` 多平台预留桥与流水线集成，三仓全量测试通过（见 §10.11、§20.5、§30.15–§30.18） | 13, 22, 23 | 已完成 |

