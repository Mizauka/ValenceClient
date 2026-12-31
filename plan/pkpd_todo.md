# PK/PD 引擎与客户端计算待办清单（TODO）

基于对 `valence_pkpd`（`v0.2.0-alpha.6` → `v0.3.0-alpha.1`）与 `ValenceClient` 客户端集成层的全链路审计整理，按优先级与影响面分为四个阶段。所有引擎侧与数据侧改动已在 `ValencePKPD` / `ValenceDrugDataList` `v0.3.0-alpha.1` 落地并通过 tag 升级同步回本仓；客户端侧改动已在本仓完成并验证。

---

## P0：高优先级（药理事实偏差与减害安全）

- [x] **1. 修复 `estimateSubstanceEc50` 中体重被数学抵消的缺陷**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pd/tolerance.dart`）
  - **现状**：推导急性药基准 `EC50` 时用用户当前 `weightKg` 计算 `vdMl`，但血药浓度 `C(t)` 同样除以 `vdMl`，导致绝对剂量（`mg`）在 `C(t) / EC50` 中把体重完全消掉（45 kg 与 90 kg 同剂量算出的药效和耐受驱动一致）。
  - **已实现**：当 `commonUnit` 非按体重给药（非 `mg/kg` / `µg/kg`）时，用固定参考体重 `kRefWeightKg = 70.0` 将群体常规剂量换算为固定血浆参考 `EC50`，恢复体重对急性药效的真实影响；并统一 `half_life` 与 `k_clear` 优先级与 `one_comp.dart` 一致。

- [x] **2. 对齐 DDI 活跃窗口与真实 PK 清除/药理洗脱期**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pd/ddi.dart` + `ValenceDrugDataList v0.3.0-alpha.1` + `ValenceClient`）
  - **现状**：`resolveDoseActiveEndH` 对存在 `durationPhases` 或 journal 药物直接按主观药效 `course.overH` 截断（例如氯硝西泮 $t_{1/2} \approx 39.5\text{ h}$ 却在 ~9h 后判为非活跃），可能导致高危抑制剂/血清素联用漏报。
  - **已实现**：活跃截止时间取 `max(effectOverH, pkClearanceEndH, ddiWashoutH)` 并支持传入模拟 `pkResults` 扫描真实 PK 清除尾；在 `ValenceDrugDataList` 补充氟西汀（840h）、不可逆 MAOI（336h）与吗氯贝胺（24h）的 `ddi_washout_h`（§30.10），并在 `ValenceClient` 重算管线与 `refreshActiveDdiWarnings` 传入 `pkResults`。

- [x] **3. 修正精神科维持药靶点占据率与治疗窗的药理事实**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pd/therapeutic_range.dart`、`effect_curve.dart` + `ValenceClient`）
  - **阿立哌唑 / 布瑞哌唑（D2 部分激动剂）**：已修正 `primaryIc50`（~12 ng/mL）与临床 PET 窗（`80%–95%`），标注 `isPartialAgonist` 并在客户端放宽图表治疗窗夹紧上限避免截断。
  - **氯氮平**：已修正 D2 有效参考窗为 `30%–65%`，避免正常治疗浓度被误报为低于治疗窗。
  - **窄治疗窗心境稳定剂（锂盐、丙戊酸、卡马西平、拉莫三嗪）**：已改用独立线性血药治疗窗归一化（`isLinearPlasmaWindow`），且不再套用 SERT 的 5 天临床适应曲线 `_integrateClinicalOnset`。
  - **靶点归属纠偏**：新增 `PdTargetGroup.net`，去甲替林主靶点改为 `NET`（SERT 为次靶点）；米氮平与安非他酮已从 SERT 70%–85% 治疗窗剥离；客户端详尽 switch 与图表配色均已适配。

- [x] **4. 透皮贴片增加皮肤储库延迟并修复 `bioavailability` 误乘**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pk/depot.dart`、`pk_simulation.dart`）
  - **已实现**：揭片后引入一阶皮肤储库排空常数 `k_skin`（支持按药配置）；标称释放速率（`releaseRateUGPerDay`）入血路径默认不重复乘口服 `bioavailability`。

---

## P1：中优先级（统计校准、数值精度与架构闭环）

- [x] **5. 升级化验校准模型并打通校准 → PD/耐受闭环**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/calibration.dart` + `ValenceClient`: `pkpd_recompute_pipeline.dart`、`engine_store.dart`、Effect/Tolerance UI）
  - **状态空间升级**：已将单 OU 过程升级为**两分量 2×2 Kalman/RTS 平滑器** $x(t) = b_i + \epsilon(t)$，并新增多化验点个体 $(CL_i, F_i/V_i)$ MAP 贝叶斯估计（`estimateIndividualPkMap`）。
  - **消除 +2.45% 偏置**：校准中心曲线已改为后验中位数 $c_0 \exp(m)$（与对数正态 CI 中心一致）。
  - **闭环回灌与边界**：`runPkpdRecomputePipeline` / `EngineStore` 通过 `applyCalibrationsToSimulationOutputs` 将生理夹紧 `[0.25x, 4.0x]` 后的校准 PK 回灌至 `simulateEffectSeries`、`computeToleranceStates`、`DayDetailView` 与 DDI 评估，并在效应与耐受 UI 补齐四语「已应用化验校准」标识。

- [x] **6. PK 模拟改用自适应事件锚定网格并修复长效尾部截断**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pk_simulation.dart`）
  - **已实现**：采用「稀疏背景网格 + 给药/揭片局部加密锚点」自适应网格；`endTime` 动态覆盖长效植片（90 天佩戴期）与 16× 半衰期；酒精窗口按总剂量 / `vmax` 动态延伸至归零；已核对客户端图表、校准平滑器与时间轴二分插值缓存对非均匀网格的兼容性。

- [x] **7. 修正交叉耐受池因果性与洗脱 ETA 预测**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pd/tolerance.dart`）
  - **已实现**：以受体池本身的固定周转恢复常数 `kRec` 替代整条时间线总暴露加权（恢复因果性并消除半衰期双重计入）；`estHalf` / `estZero` 改为在已向前积分的 `tVals` 上搜索阈值交点并按需外推；补充酒精与苯二氮䓬在 $\text{GABA}_A$ 池的部分交叉耐受权重。

- [x] **8. 修复效应室积分精度、$k_{e0}$ 绑定与同 `groupId` 双计**（`ValencePKPD v0.3.0-alpha.1`: `lib/src/pd/effect_curve.dart`）
  - **已实现**：效应室步进升级为分段线性斜坡精确指数解 `stepFirstOrderLinearRamp`；$k_{e0}$ 通过 `resolveMolecularKe0` 绑定至分子属性；同 `groupId` 多盐/酯型在 `buildTargetEffectChartSeries` 按 `pkGroupId` 去重，避免重复累加血药浓度。

- [x] **9. 完善二房室异速生长缩放、双指数权重与活性代谢物链路**（`ValencePKPD v0.3.0-alpha.1`: `two_comp.dart`、`special.dart`、`pk_simulation.dart` + `ValenceDrugDataList v0.3.0-alpha.1`）
  - **已实现**：二房室异速生长同步按 $W^{-0.25}$ 缩放 `k10`、`k12`、`k21`；`biExponentialAmount` 支持体重与异速缩放；基于 `stable3StepAmount` 支持可选 `active_metabolite`（§30.11），已在 `ValenceDrugDataList` 补充氟西汀→去甲氟西汀、文拉法辛→O-去甲基文拉法辛、利培酮→9-羟基利培酮、地西泮→去甲地西泮、右美沙芬→右啡烷。

---

## P2：客户端工具、边界安全与性能优化（`ValenceClient`）

- [x] **10. 对齐阿片 MME 换算表至单一 CDC 2022 标准**（`lib/ui/views/tools/tools_math.dart`）
  - 已移除混用的 CDC 2016 美沙酮分段表（4/8/10/12），统一采用 CDC 2022 指南系数（美沙酮 4.7）并补充美沙酮非线性药代动力学与禁止直接等镇痛轮换的四语警示说明。

- [x] **11. 改进客户端稳态计算器与体内清除 ETA**（`lib/ui/views/tools/tools_math.dart`、`lib/ui/views/insights/insights_models.dart`）
  - `computeSteadyState` 已支持可选吸收速率 $k_a$（Bateman 叠加、重根极限保护、flip-flop 主导半衰期与精确稳态峰/谷/达峰时间）及 UI 预设/输入。
  - `computeInBodySnapshot` 的清除 ETA 已改为经 `estimateClearanceEtaFromCurve` 直接扫描 `SimulationOutput` 未来曲线过阈值点（含线性插值与截断尾部终端外推兜底）。

- [x] **12. 单位换算安全与跨途径负荷折算**（`ValencePKPD v0.3.0-alpha.1`: `units.dart`、`pharmacological_snapshot.dart`、`ddi.dart` + `ValenceClient`）
  - `convertConcentration` 已移除 `molecularWeight <= 0` 时的 `272.38` 静默回退并新增 `tryConvertConcentration` 与 `mmol/L` 支持；客户端各浓度换算入口均已透传 `molecularWeight` 并改用安全回退。
  - 24h 累计负荷与 DDI 剂量加权跨途径汇总已按途径生物利用度 / 等效口服系数折算后再对比分级。

- [x] **13. 原生端 PK/PD 重算管线迁移至常驻 Worker Isolate**（`lib/state/engine_store.dart`、`lib/state/pkpd_recompute_pipeline.dart`、`lib/state/pkpd_recompute_worker*.dart`）
  - 将 `simulatePk` + `simulateEffectSeries` + `computeToleranceStates` + `evaluateActiveInteractions` 整体卸载至后台常驻 Isolate（带单调版本号防乱序、在途脏组自动合并，条件导出区分原生 IO 与 Web/调试/测试同步回退），消除长历史记录下编辑触发的 UI 主线程卡顿。

---

## 关联客户端工程待办（见 `plan/tasks.md` `#8`–`#12`）

本清单聚焦 PK/PD 计算链路；审计同步发现的客户端工程与契约隐患已统一登记到 `plan/tasks.md`：
- `#8` 空库导入备份的药物库恢复与遗留 `ester`-only 剂量暂存重解析（§20.10）
- `#9` `§10.9` 外部包 tag、契约测试与双语文档元数据同步
- `#10` Android Release 固定签名配置与 `flutter.versionName` 修复
- `#11` 分层依赖与平台桥接架构守卫测试（`test/architecture/layer_imports_hygiene_test.dart`）
- `#12` `spec/30` 药理扩展字段契约登记（§30.10 `ddi_washout_h`、§30.11 `active_metabolite`）
