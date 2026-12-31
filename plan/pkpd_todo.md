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
  - 将 `simulatePk` + `simulateEffectSeries` + `computeToleranceStates` + `evaluateActiveInteractions` 整体卸载至后台常驻 Isolate（带单调版本号防乱序、在途脏组自动合并、单在途 + 1 槽位最新待发 conflation，条件导出区分原生 IO 与 Web/调试/测试同步回退），消除长历史记录下编辑触发的 UI 主线程卡顿。

---

## P3：中长期演进 — 混合半机理分子动力学 PK/PD 架构（Agent 设计参考）

> **目标**：在不抛弃临床隔室底盘、不引发参数地狱的前提下，引入分子层面的**酶解/水解代谢、血浆蛋白/SHBG 游离平衡、血脑屏障分配与靶点结合动力学（$k_{\text{on}}/k_{\text{off}}$）**，使引擎能够预测传统线性多室模型无法表达的非线性饱和、动态 PK 级药物相互作用（DDI 曲线畸变）、前药水解生成与受体慢解离滞后。

### 架构原则与红线（Agent 实施前必读）

1. **微观反应 × 宏观输运分层**：分子级酶动力学与受体结合不是为了取代隔室模型，而是替代传统模型中写死的线性常数清除率 $k_e = \ln 2 / t_{1/2}$ 与瞬时效应假设；物理分布与吸收骨架仍采用轻量生理/隔室 ODE。
2. **明确不做端侧原子模拟**：禁止引入全原子 MD / QM-MM，也不以低精度离线 QSAR 取代已有临床实测 PK 参数（典型 IVIVE/QSAR 预测误差 2–5 倍）。
3. **零破坏渐进增强（Opt-in）**：所有分子机理字段在数据集里均为**可选**。未声明分子机理字段的药物自动回退到 P0/P1 临床隔室模型，确保第三方或精简外部药物库 100% 兼容。
4. **先改契约再改代码**：任何新增药物 JSON 字段必须在 `spec/30-dataset-and-ddi.md` 登记后，再分别在 `ValencePKPD`、`ValenceDrugDataList` 与 `ValenceClient` 落地。

---

### 核心数学模型规范

#### M1. 动态酶池与代谢路径调制（CYP450 / UGT / CES / ADH）

为常见关键代谢酶维护全局共享状态变量（相对基础酶活性 $E_j(t)$，稳态基线为 $1.0$，优先覆盖 `CYP3A4`、`CYP2D6`、`CYP2C19`、`CYP2C9`、`CYP1A2`、`UGT1A4`、`UGT2B7`、`CES1`、`CES2`、`ADH`）：

1. **酶量动态方程（诱导 + 机理型自杀抑制 MBI）**：
   $$\frac{dE_j}{dt} = k_{\text{deg},j}\left(1 + \sum_i \frac{E_{\max,ij} \cdot C_{u,i}(t)}{EC_{50,ij} + C_{u,i}(t)}\right) - \left(k_{\text{deg},j} + \sum_i \frac{k_{\text{inact},ij} \cdot C_{u,i}(t)}{K_{I,ij} + C_{u,i}(t)}\right) E_j(t)$$
   - 典型酶降解常数 $k_{\text{deg},j}$ 参考值（文献中位数）：CYP3A4 $\approx 0.0193\text{ h}^{-1}$（$t_{1/2,\text{deg}} \approx 36\text{ h}$），CYP2D6 $\approx 0.0136\text{ h}^{-1}$（~51 h），CYP2C19 $\approx 0.0267\text{ h}^{-1}$（~26 h），CYP1A2 $\approx 0.0178\text{ h}^{-1}$（~39 h）。
   - 该方程天然刻画**卡马西平 1–2 周自身/交叉诱导爬坡**，以及**氟西汀/帕罗西汀/克拉霉素 MBI 停药后酶活性需数日恢复**的真实动力学。

2. **有效清除率（可逆抑制 + 可选米氏饱和）**：
   对药物 $d$ 的每条代谢途径 $j$（基础占比 $f_{m,dj}$，满足 $\sum_j f_{m,dj} + f_{e,\text{renal}} = 1$）：
   $$CL_{\text{int},dj}(t) = CL_{\text{int},d,0} \cdot f_{m,dj} \cdot \frac{E_j(t)}{\left(1 + \sum_{i} \frac{C_{u,i}(t)}{K_{i,ij}}\right) \cdot \left(1 + \frac{C_{u,d}(t)}{K_{m,dj}}\right)}$$
   - 当药物未配置 `km_uM`（常规线性药物）时，$C_{u,d}/K_{m,dj} \equiv 0$；当仅服用单药且无自抑制/自诱导时，自动精确退化回临床基础 $CL_0$。
   - **首过代谢联动（Well-Stirred 肝脏模型）**：对口服途径且存在显著肝首过清除（$E_h > 0.2$）的药物，肝提取率与口服肝逃逸率同步随 $CL_{\text{int},d}(t)$ 动态更新：
     $$E_h(t) = \frac{f_{u,b} \cdot CL_{\text{int},d}(t)}{Q_h + f_{u,b} \cdot CL_{\text{int},d}(t)}, \qquad F_h(t) = 1 - E_h(t)$$
     其中成人参考肝血流量 $Q_h \approx 90\text{ L/h} \cdot (W/70)^{0.75}$。由此自动区分**口服 vs 舌下/肌注/透皮**在遭遇 CYP3A4 抑制剂时的暴露放大倍数差异。
   - **活性代谢物通量耦合**：当药物声明 `active_metabolite` 且指定生成酶通道 $j^*$（如可待因 $\xrightarrow{\text{CYP2D6}}$ 吗啡、DXM $\xrightarrow{\text{CYP2D6}}$ DXO、文拉法辛 $\xrightarrow{\text{CYP2D6}}$ ODV）时，代谢物生成项直接取 $v_{\text{met},j^*}(t)$，从而自然预测「强 CYP2D6 抑制剂使前药失效、使母药蓄积」的双重效应。

#### M2. 血浆蛋白与 SHBG 动态游离平衡（QSSA 解析层）

1. **常规小分子游离浓度**：$C_u(t) = f_{u,p} \cdot C_{\text{total}}(t)$；对极高结合率且易饱和药物（如丙戊酸、苯妥英）可选启用单结合位点白蛋白饱和解析解（Scatchard / 二次方程 QSSA），消除刚性同时刻画高剂量下 $f_u$ 攀升。
2. **HRT 专属 SHBG + 白蛋白竞争平衡（Vermeulen 解析模型）**：
   - 以血浆总浓度 $C_{\text{E2}}, C_{\text{T}}$、用户白蛋白浓度（默认 $43\text{ g/L}$）与 SHBG 浓度（默认按性别/化验输入，可选由口服雌激素暴露驱动慢速肝脏 SHBG 合成响应）求解游离激素 $C_{u,\text{E2}}, C_{u,\text{T}}$ 与生物可利用激素。
   - 结合速率远快于 PK 消除速率，必须采用**准稳态解析代换（QSSA）**在每个时间点闭式求解，避免将秒级结合常数塞进 ODE 导致步长坍缩。

#### M3. 酯类前药储库与羧酸酯酶（CES1/CES2）水解链

- 针对 HRT 肌注油剂（EV / EEn / EC / TU 等）与精神科长效针剂（如帕利哌酮棕榈酸酯）：
  - 区分「注射部位油水分配释放速率 $k_{\text{rel}}$（受溶剂介质与酯链 $\log P$ 控制）」与「入血后血浆/组织羧酸酯酶水解速率 $k_{\text{hyd}}$（可受 CES1 饱和或抑制剂如乙醇调制）」两步级联；
  - 储库释放后的未水解前药室（$A_{\text{ester}}$）经 $v_{\text{hyd}}(t)$ 流入游离母体室（$A_{\text{active}}$），解决当前多室模型无法表达酯类水解延迟与前药竞争的问题。

#### M4. 血脑屏障分配与靶点结合动力学（$k_{\text{on}}/k_{\text{off}}$ 与 TMDD 边界）

1. **小分子默认解耦模式（推荐，99% 药物适用）**：
   - 体内小分子摩尔量远超中枢单受体总量，靶点结合对血浆 PK 反作用可忽略；直接以游离脑浓度 $C_{u,\text{brain}}(t) = K_{p,uu} \cdot C_{u,\text{plasma}}(t)$（含血脑屏障平衡速率 $k_{\text{bbb}}$ 或 P-gp 外排修正）驱动靶点占据率 ODE：
     $$\frac{d\theta_r}{dt} = k_{\text{on},r} \cdot C_{u,\text{brain}}(t) \cdot (1 - \theta_r) - k_{\text{off},r} \cdot \theta_r$$
   - 当未提供 $k_{\text{on}}/k_{\text{off}}$ 时退化回平衡态 Langmuir/Hill 占据 $\theta = C_u / (K_i + C_u)$；当提供慢解离常数（如丁丙诺啡 $\mu$-OR、LSD 5-HT2A、部分 D2 拮抗剂）时，自然产生**顺时针/逆时针药效滞后环（Hysteresis）**。
   - 受体耐受状态 $R_r(t)$ 由实际靶点占据率 $\theta_r(t)$ 而非粗糙血药比值驱动，显著提升跨药物同受体池（如多药共同作用 $\text{GABA}_A$ 或 $\mu$-OR）的交叉耐受精度。
2. **完整 TMDD 耦合模式（仅限 `tmdd_enabled: true` 的生物制剂/极微量高亲和配体）**：
   - 开启游离药物消耗项 $-k_{\text{on}} C_u R_{\text{free}} + k_{\text{off}} RC$ 及复合物内化清除 $k_{\text{int}} RC$，防止小分子误开启造成无谓刚性计算开销。

#### M5. 化验校准与个体酶活性 / 基因型反演

- 衔接 P1 #5 的两分量 MAP 贝叶斯校准：
  - 支持可选的用户药物基因组表型配置（`CYP2D6` / `CYP2C19` / `CYP3A4`：PM / IM / EM / UM，分别对应基础活性先验系数，如 PM $\approx 0.05\text{–}0.15$、IM $\approx 0.5$、EM $= 1.0$、UM $\approx 1.8\text{–}2.5$）；
  - 当用户录入血检值后，在后验估计中同步更新该药主代谢酶的个体活性缩放因子 $\alpha_j$（受先验正则化约束防过拟合），实现「一次血检校准同酶通道趋势」的长期个性化预测。

---

### 建议的可选数据契约扩展（未来写入 `spec/30-dataset-and-ddi.md`）

在单条 `DrugRecord` JSON 中新增完全可选的 `molecular_pk` 对象（全部字段缺省安全）：

```json
{
  "molecular_pk": {
    "fu_plasma": 0.05,
    "kp_uu_brain": 0.85,
    "hepatic_extraction_baseline": 0.45,
    "metabolic_pathways": {
      "CYP2D6": 0.80,
      "CYP3A4": 0.15,
      "renal": 0.05
    },
    "saturable_km_uM": null,
    "enzyme_interactions": [
      {
        "enzyme": "CYP2D6",
        "kind": "reversible_inhibition",
        "ki_uM": 0.06
      },
      {
        "enzyme": "CYP3A4",
        "kind": "induction",
        "emax": 4.5,
        "ec50_uM": 12.0
      }
    ],
    "ester_hydrolysis": {
      "enzyme": "CES1",
      "k_hyd_per_h": 0.45,
      "active_drug_id": "hrt_e2"
    },
    "target_kinetics": [
      {
        "target": "MOR",
        "ki_nM": 0.22,
        "k_on_per_nM_h": 0.12,
        "k_off_per_h": 0.026,
        "intrinsic_efficacy": 0.45
      }
    ],
    "tmdd_enabled": false
  }
}
```

---

### 数值求解器设计与端侧性能预算

| 场景 | 状态数 $S$ | 推荐求解策略 | 目标耗时预算（移动端 / Wasm） |
| :--- | :---: | :--- | :---: |
| 单药无线/无酶耦合 | 1–3 | 保留解析闭式解（零回退开销） | `< 0.1 ms` |
| 多药 CYP/UGT 酶池 + 饱和 + 慢解离（无秒级快速结合） | 10–40 | 自适应 **Dormand-Prince RK45**（快速蛋白/SHBG 平衡走 QSSA 解析代换） | `1 – 10 ms`（7–30 天） |
| 含强刚性项（高 $k_{\text{on}}$ 靶点 / 开启 TMDD / 极速吸收） | 15–50 | 隐式 **TR-BDF2** 或 **2 阶 Rosenbrock**（带解析/有限差分雅可比 + 小矩阵稠密 LU $O(S^3)$） | `5 – 25 ms`（Worker Isolate） |

**数值实现关键约束（Agent 必须遵守）**：
- **硬事件断点（Event Breakpoints）**：每次给药时间点、贴片揭片时间点必须切分为积分分段边界（在断点处离散注入剂量/切换边界条件后再重启自适应步长），禁止让 ODE 求解器跨越给药瞬间导致误差爆炸或漏峰。
- **自动拓扑分块（Connected Components）**：在开始 ODE 积分前，按「共享代谢酶 / 共享母药-代谢物 / 共享受体池」将活跃药物划为连通分量；**互不耦合的药物各自独立求解**（常规单药仍走闭式解析解），确保引入机理层后不拖慢无关药物的计算速度。
- **非负性与质量守恒**：步进后对微小浮点负值（如 `-1e-15`）钳位至 `0.0`，并在单元测试中校验单药无相互作用时的总清除质量守恒误差 `< 1e-4`。
- **绝对不阻塞主线程**：所有耦合 ODE 积分必须运行在 P2 #13 的常驻 Worker Isolate 中（Web 端可降级分帧或 Web Worker），UI 滑块拖动时优先展示上一帧或低精度预览，防卡顿。

---

### P3 分阶段实施子任务与金标准验收测试

- [ ] **14. 定义 `molecular_pk` 契约与核心纯函数基础层**（`spec/30-dataset-and-ddi.md` + `ValencePKPD`）
  - 在 `spec/30-dataset-and-ddi.md` 固化 `molecular_pk` Schema 与必填边界（`fu_plasma ∈ (0, 1]`、$\sum f_m \le 1$、$K_i > 0$、$k_{\text{deg}} > 0$）。
  - 在 `ValencePKPD` 实现连通分量划分器、硬事件分段自适应 RK45 与 TR-BDF2 求解器（纯 Dart，零外部重依赖）。
  - **验收**：对单室/二室/Bateman 模型与闭式解析解对比，最大相对误差 `< 1e-4`；40 状态 30 天测试耗时 `< 20 ms`。

- [ ] **15. 实现 CYP/UGT 动态酶池与 PK 级动态 DDI 调制**（`ValencePKPD` + `ValenceDrugDataList` + `ValenceClient`）
  - 在 `ValencePKPD` 实现 M1 动态酶池 $E_j(t)$、Well-Stirred 肝脏首过 $F_h(t)$ 与活性代谢物酶通道耦合。
  - 在 `ValenceDrugDataList` 首批为高频高风险药物补充 `molecular_pk`（氟西汀、帕罗西汀、氟伏沙明、安非他酮、卡马西平、右美沙芬、可待因、曲马多、阿立哌唑、利培酮、地西泮、阿普唑仑、雌二醇、丙戊酸、拉莫三嗪、酒精）。
  - 在 `ValenceClient` 图表层新增「无相互作用基线（虚线）vs 酶动力学调制后预测曲线（实线）」对比展示及酶活性状态提示。
  - **临床金标准验收测试**：
    - 氟西汀稳态 + 右美沙芬：模拟 AUC 显著抬升（数量级对齐临床 CYP2D6 强抑制 5–15x 趋势），同时 DXO 生成显著压低；
    - 卡马西平连服 14 天：CYP3A4 $E(t)$ 从 $1.0$ 渐进爬坡，自身与共服 CYP3A4 底物半衰期明显缩短；
    - 单药常规剂量下，与原临床 $t_{1/2}$ 基线偏差 `< 1%`。

- [ ] **16. 实现 HRT 游离激素（Vermeulen SHBG 平衡）与酯类水解链路**（`ValencePKPD` + `ValenceClient`）
  - 实现 Vermeulen 游离 E2 / 游离 T QSSA 解析求解器与可选 SHBG 输入（兼容用户血检 SHBG 录入）。
  - 为 EV / EEn / EC / TU 等酯类补充 `ester_hydrolysis` 参数，区分储库释放与血浆酯酶水解速率。
  - **临床金标准验收测试**：Vermeulen 公式输出与国际标准临床参考计算器对比误差 `< 0.5%`；高 SHBG（如口服雌激素场景）下游离 T/E2 比例下降趋势与生理一致。

- [ ] **17. 实现小分子脑内游离分配（$K_{p,uu}$）与靶点 $k_{\text{on}}/k_{\text{off}}$ 滞后引擎**（`ValencePKPD`）
  - 对配置了 `target_kinetics` 的药物以游离脑浓度驱动 $\theta_r(t)$ ODE，自动生成慢解离滞后曲线，并用实际 $\theta_r(t)$ 驱动受体耐受池。
  - 保留 `tmdd_enabled: true` 扩展钩子供未来大分子/单抗使用。
  - **临床金标准验收测试**：丁丙诺啡/LSD 等慢解离配体在血药下降阶段呈现清晰滞后（占据率消退显著慢于血药浓度）；无 `target_kinetics` 药物完全兼容原路径。

- [ ] **18. 打通贝叶斯个体酶活性校准与可选药物基因组表型**（`ValencePKPD` + `ValenceClient`）
  - 在 `ValenceClient` 用户生理档案中支持可选 CYP2D6 / CYP2C19 / CYP3A4 基因型表型选择（默认未知/EM）。
  - 将血检化验 MAP 校准与酶活性缩放因子 $\alpha_j$ 联动，并在 UI 清晰标注「理论趋势估计，非临床诊断」。

---

## 关联客户端工程待办（见 `plan/tasks.md` `#8`–`#13`）

本清单聚焦 PK/PD 计算链路；审计同步发现的客户端工程与契约隐患已统一登记到 `plan/tasks.md`：
- `#8` 空库导入备份的药物库恢复与遗留 `ester`-only 剂量暂存重解析（§20.10）
- `#9` `§10.9` 外部包 tag、契约测试与双语文档元数据同步
- `#10` Android Release 固定签名配置与 `flutter.versionName` 修复
- `#11` 分层依赖与平台桥接架构守卫测试（`test/architecture/layer_imports_hygiene_test.dart`）
- `#12` `spec/30` 药理扩展字段契约登记（§30.10 `ddi_washout_h`、§30.11 `active_metabolite`）
- `#13` PK/PD P3 混合半机理分子动力学演进（`plan/pkpd_todo.md` P3 `#14`–`#18`）
