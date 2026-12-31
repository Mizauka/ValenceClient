# PK/PD 引擎与客户端计算待办清单（TODO）

基于对 `valence_pkpd`（`v0.2.0-alpha.6`）与 `ValenceClient` 客户端集成层的全链路审计整理，按优先级与影响面分为四个阶段。所有引擎侧改动在 `ValencePKPD` 仓实施并通过 tag 升级同步回本仓；客户端侧改动直接在本仓实施。

---

## P0：高优先级（药理事实偏差与减害安全）

- [ ] **1. 修复 `estimateSubstanceEc50` 中体重被数学抵消的缺陷**（`ValencePKPD`: `lib/src/pd/tolerance.dart`）
  - **现状**：推导急性药基准 `EC50` 时用用户当前 `weightKg` 计算 `vdMl`，但血药浓度 `C(t)` 同样除以 `vdMl`，导致绝对剂量（`mg`）在 `C(t) / EC50` 中把体重完全消掉（45 kg 与 90 kg 同剂量算出的药效和耐受驱动一致）。
  - **改进**：当 `commonUnit` 非按体重给药（非 `mg/kg` / `µg/kg`）时，用固定参考体重 `kRefWeightKg = 70.0` 将群体常规剂量换算为固定血浆参考 `EC50`，恢复体重对急性药效的真实影响；并统一 `half_life` 与 `k_clear` 优先级与 `one_comp.dart` 一致。

- [ ] **2. 对齐 DDI 活跃窗口与真实 PK 清除/药理洗脱期**（`ValencePKPD`: `lib/src/pd/ddi.dart` + `ValenceDrugDataList`）
  - **现状**：`resolveDoseActiveEndH` 对存在 `durationPhases` 或 journal 药物直接按主观药效 `course.overH` 截断（例如氯硝西泮 $t_{1/2} \approx 39.5\text{ h}$ 却在 ~9h 后判为非活跃），可能导致高危抑制剂/血清素联用漏报。
  - **改进**：活跃截止时间取 `max(effectOverH, pkClearanceEndH)`，或直接基于已计算的 `SimulationOutput` 浓度阈值判定；在数据集字段支持可选 `ddi_washout_h`（覆盖氟西汀/去甲氟西汀、不可逆 MAOI 14 天洗脱期）。
  - **前置契约**：先在 `spec/30-dataset-and-ddi.md`（§30.10，见台账 `#12`）定义 `ddi_washout_h` 字段与校验规则。

- [ ] **3. 修正精神科维持药靶点占据率与治疗窗的药理事实**（`ValencePKPD`: `lib/src/pd/therapeutic_range.dart`、`effect_curve.dart`）
  - **阿立哌唑 / 布瑞哌唑（D2 部分激动剂）**：修正 `primaryIc50`（~12 ng/mL）与临床 PET 窗（`80%–95%`），标注部分激动剂语义，避免把正常血药浓度误标为超窗。
  - **氯氮平**：修正 D2 有效参考窗为 `30%–65%`，避免正常治疗浓度被误报为低于治疗窗。
  - **窄治疗窗心境稳定剂（锂盐、丙戊酸、卡马西平、拉莫三嗪）**：不再用 Langmuir 饱和曲线把 `midMin` 硬映射为 70%（否则锂盐致死级 2.0 mmol/L 仅显示 88.6%），改用独立展示模式（线性血药治疗窗/中毒阈值归一化），且不套用 SERT 的 5 天临床适应曲线 `_integrateClinicalOnset`。
  - **靶点归属纠偏**：去甲替林主靶点改为 `NET`（SERT 为次靶点）；米氮平（$\alpha_2$/5-HT2/H1）与安非他酮（NDRI）从 SERT 70%–85% 治疗窗剥离。

- [ ] **4. 透皮贴片增加皮肤储库延迟并修复 `bioavailability` 误乘**（`ValencePKPD`: `lib/src/pk/depot.dart`、`pk_simulation.dart`）
  - **现状**：揭片瞬间输入归零（忽略角质层/皮下储库，对芬太尼贴片等强效透皮制剂有明显风险）；当指定 `releaseRateUGPerDay` 时仍会乘以 `parameters['bioavailability']`，若缺 `routeParams['patchapply']` 覆盖则会误乘口服生物利用度。
  - **改进**：揭片后引入一阶皮肤储库排空常数 `k_skin`（或按药配置）；标称释放速率入血路径默认不重复乘口服 `bioavailability`。

---

## P1：中优先级（统计校准、数值精度与架构闭环）

- [ ] **5. 升级化验校准模型并打通校准 → PD/耐受闭环**（`ValencePKPD`: `lib/src/calibration.dart` + `ValenceClient`: `lib/state/engine_store.dart`）
  - **状态空间升级**：将单 OU 过程（7 天回归零均值导致长期个体代谢特征被遗忘、单点收缩 ~45%）升级为**两分量 2×2 Kalman 平滑器** $x(t) = b_i + \epsilon(t)$（持久个体随机效应 $b_i$ + 缓慢漂移 $\epsilon(t)$）；对多化验点进一步支持个体 $(CL_i, F_i/V_i)$ MAP 贝叶斯估计。
  - **消除 +2.45% 偏置**：校准中心曲线改用后验中位数 $c_0 \exp(m)$（与对数正态 CI 中心一致），替代当前均值 $c_0 \exp(m + 0.5 p)$。
  - **闭环回灌与边界**：`EngineStore._recompute` 将校准后的浓度序列传给 `simulateEffectSeries` 与 `computeToleranceStates`，使 TDM 化验校准同步修正占据率、药效与耐受；回灌耐受驱动时应对异常单点校准倍率做生理区间夹紧并在 UI 标注已应用校准。

- [ ] **6. PK 模拟改用自适应事件锚定网格并修复长效尾部截断**（`ValencePKPD`: `lib/src/pk_simulation.dart`）
  - **现状**：固定均匀网格封顶 3000 点，1 年历史跨度下步长劣化至 ~2.9h，会削平舌下/鼻吸/IV 尖峰；`pellet` 默认 90 天佩戴期被 30–45 天 `padAfter` 截断；酒精写死 `+36h` 窗口。
  - **改进**：采用「稀疏背景网格 + 给药/揭片局部加密锚点」自适应网格；`endTime` 动态取 `max(wearH + tail, halfLife * 16)`；酒精窗口按总剂量 / `vmax` 动态延伸至归零。
  - **下游检查**：落地前须核对客户端图表抽稀、校准平滑器任意 $\Delta t_k$ 步进、`band.calibrated.length == r.timeH.length` 对齐与时间轴缓存对非均匀网格的兼容性。

- [ ] **7. 修正交叉耐受池因果性与洗脱 ETA 预测**（`ValencePKPD`: `lib/src/pd/tolerance.dart`）
  - **因果性**：以受体池本身的固定周转恢复常数 `kRec` 替代整条时间线总暴露 `ownExposure` 加权（消除未来给药回溯改变历史耐受曲线的问题，也避免长半衰期被 PK 与 `kRec` 双重计入）。
  - **准确洗脱 ETA**：`estHalf` / `estZero` 直接在已向前积分的 `tVals` 上搜索阈值交点（仅在超出 `simEndH` 后解析外推），避免忽略体内仍在起效的长半衰期残药。
  - **跨类交叉耐受**：补充酒精与苯二氮䓬在 $\text{GABA}_A$ 池的部分交叉耐受权重。

- [ ] **8. 修复效应室积分精度、$k_{e0}$ 绑定与同 `groupId` 双计**（`ValencePKPD`: `lib/src/pd/effect_curve.dart`）
  - 效应室步进从中点逼近改为**分段线性斜坡精确指数解**，消除大步长下的半步滞后误差。
  - $k_{e0}$ 绑定到分子属性（血脑屏障平衡速率），不再锁死到 `events.first` 的首条给药途径。
  - 同 `groupId` 下多种盐/酯型共享同一 PK 曲线时，避免 `buildTargetEffectChartSeries` 将同一血药浓度重复累加。

- [ ] **9. 完善二房室异速生长缩放、双指数权重与活性代谢物链路**（`ValencePKPD`: `lib/src/pk/two_comp.dart`、`special.dart`、`pk_simulation.dart`）
  - 二房室异速生长缩放同步缩放 `k10`、`k12`、`k21`（均按 $W^{-0.25}$），避免低体重下 `k21 <= beta` 分支跳变。
  - `biExponentialAmount` 解除对 `60 kg` 的硬编码并支持 `alloFactor`。
  - 利用现成 `stable3StepAmount` 支持可选 `active_metabolite`（母药 → 活性代谢物，覆盖氟西汀/去甲氟西汀、文拉法辛/ODV、利培酮/9-OH-利培酮、地西泮/去甲地西泮、DXM/DXO）；前置契约见 `spec/30-dataset-and-ddi.md`（§30.11，台账 `#12`）。

---

## P2：客户端工具、边界安全与性能优化（`ValenceClient`）

- [ ] **10. 对齐阿片 MME 换算表至单一 CDC 2022 标准**（`lib/ui/views/tools/tools_math.dart`）
  - 当前混用了 CDC 2022（曲马多 0.2、氢吗啡酮 5.0）与 CDC 2016 美沙酮分段表（4/8/10/12），统一为 CDC 2022 指南（美沙酮 4.7）并补充美沙酮非线性药代动力学与禁止直接等镇痛轮换的四语警示说明。

- [ ] **11. 改进客户端稳态计算器与体内清除 ETA**（`lib/ui/views/tools/tools_math.dart`、`lib/ui/views/insights/insights_models.dart`）
  - `computeSteadyState` 支持可选吸收速率 $k_a$（Bateman 叠加与精确稳态峰/谷/达峰时间），避免口服/缓释药物峰谷比被 IV 瞬时模型高估。
  - `computeInBodySnapshot` 的清除 ETA 改为直接扫描 `SimulationOutput` 未来曲线过阈值点（线性插值交点；若在 `simEndH` 仍未低于阈值则以终端半衰期解析外推兜底），准确支持酒精（米氏动力学）、贴片、储库注射与二房室药物。

- [ ] **12. 单位换算安全与跨途径负荷折算**（`ValencePKPD`: `units.dart`、`pharmacological_snapshot.dart`、`ddi.dart`）
  - `convertConcentration` 在 `molecularWeight <= 0` 时不再静默回退到雌二醇分子量 `272.38`，改为显式提示/拒绝摩尔换算。
  - 24h 累计负荷与 DDI 剂量加权跨途径汇总时，按途径生物利用度或等效口服系数折算后再对比分级。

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
