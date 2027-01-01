# 药理事实与跨仓数据守卫（根因复盘与防呆规范）

适用：修改任何药物 PK/PD 参数、剂量分级、活性代谢物、TDM 治疗窗、DDI 类别/规则、说明书分片，或新增/变更三仓（`ValenceClient`、`ValencePKPD`、`ValenceDrugDataList`）共享 JSON 字段之前。

## 一、历史药理与跨仓契约事故根因复盘

第四轮跨仓批量整改（`ValencePKPD@b7e0872`、`ValenceDrugDataList@5890a60`、`ValenceClient@5a93023`）及早期自动化入库之所以集中引入大量定量药代、DDI 机制与说明书医学事实错误，根本原因并非单点笔误，而是以下四类系统性工程失守：

1. **三仓多 Agent 隔离并行开发，无工具链联调且未升 Tag 跑跨包契约测试**
   - 当时多个子 Agent 在无 Dart/Flutter 工具链的环境中分别修改三仓，`ValenceClient/pubspec.yaml` 仍锁在旧 tag，从未用 `pubspec_overrides.yaml` 跑过 `test/contract/dataset_engine_contract_test.dart`，甚至 `ValencePKPD` 本仓 `dart test` 已有 12 个单测破损而未被发现。
   - 直接后果：三个 Agent 各自发明字段与枚举名——数据仓写 `estimated_params`、客户端只读 `estimated_pk`；数据仓写 `vd_basis: "VdF"` / `"unknown"`、引擎 `VdBasis.tryFromId` 只认 `"Vd/F"` 并在严格模式直接抛 `FormatException`；数据仓写 `ddi_class_status: "none_confirmed"`、引擎 `classifyDrugDdiGroup` 完全忽略该字段又按 `category` 回退把碳酸氢钠、倍他司汀、普鲁卡因重新打成中枢抑制剂/兴奋剂；`base.json` 混入引用 `journal.json` 专属类的 7 条规则导致单文件严格解析失败。
2. **兄弟仓（`ValencePKPD`、`ValenceDrugDataList`）缺少 `AGENTS.md` / `CLAUDE.md` 事先阅读入口**
   - 过去只有 `ValenceClient` 放了 `CLAUDE.md` 与 `spec/30-dataset-and-ddi.md`；在引擎仓或数据仓单开工作区的 Agent 看不到 `spec/30` 真理源，自行拍脑袋设计字段语义与回退逻辑。
3. **DDI 拆类采用机械笛卡尔积脚本克隆文案与文献，缺乏药理机制校验**
   - 拆分 `stimulant`（→ `nonstimulant_adhd` / `wakefulness_agent` / `sympathomimetic`）、`ssri`（→ `serotonergic_supplement`）、`alcohol_ghb`（→ `general_anesthetic`）时，批处理脚本直接字符串替换类名并原样复制机制、剂量权重与文献：
     - 把 `"mechanism": "cns_sedation", "dose_weighted": true` 复制到全身麻醉药 × 苯丙胺/MDMA、莫达非尼/阿托莫西汀 × GHB 等兴奋/拮抗配对上；
     - 把西酞普兰 QT 延长警告复制到 5-HTP / 色氨酸 / SAM-e 上，把口服雌激素抑制 CYP1A2 文案留在已拆出雌激素后的 `hrt_endocrine`（睾酮/螺内酯）上；
     - 把 `Adderall`、`Cocaethylene (Pennings 2002)`、`Xyrem` 文献粘贴到无关配对（甚至与 `UNVERIFIED` 混写，绕过 §30.7 证据降权门控），并把内部审计批注（`（第四轮收窄适用面…）`）直接漏进用户四语文案；
     - 为消除大类误报而整类降为 `lowRisk`，却未拆出强 CYP1A2/2D6/3A4 抑制剂、Known-Risk QT 药、NSAID、PDE5 抑制剂、双硫仑与血清素能阿片，导致氟伏沙明 × 替扎尼定（AUC 33× 禁忌）/氯氮平/阿戈美拉汀、哌替啶 × MAOI、锂盐 × NSAID 等致命禁忌被静默吞掉。
4. **无过滤的 DailyMed SPL 前缀抓取与 PK 模板默认值填充**
   - 抓取脚本未按剂型、物种、NDC 类别（顺势疗法/化妆品/兽药）过滤标题，把 `HPUS`/`Suis` 顺势滴剂（水合氯醛、褪黑素、5-HTP、肌酸、苯乙胺、苯甲酸雌二醇）、猪/马/犬兽药（`Kavault` 猪抗生素当卡瓦、`Prascend` 马药、`Zoletil` 犬麻醉剂）、`SPF 30` 防晒霜/止汗露/精华液/免洗洗手液（蓝莲花、马黛茶、可可、艾地苯醌、乙醇）、滴眼液/阴道霜（口服毛果芸香碱/酮替芬/NAC、全身 `hrt_e2`）写进说明书。
   - 缺省 PK 填充器把 `routes: ["oral"]`、`F = 0.75/1.0`、`half_life = 6 h` 塞给静脉全麻药、多肽（奥曲肽）、季铵盐（甲基纳曲酮）、酯类局麻药（普鲁卡因血浆半衰期仅 ~1 分钟）；混淆前药转化半衰期与活性物消除半衰期（磷苯妥英 `0.25 h` vs 苯妥英 `18 h`）、表观分布容积 $V_d/F$ 与真实 $V_d$（布南色林 `142 L/kg` 导致 $C \propto F^2$ 低估 400 倍）、盐/前药质量与活性碱基/离子质量（碳酸锂 $\text{Li}_2\text{CO}_3 \to 2\text{ Li}^+$、二甲磺酸赖右苯丙胺 `0.2968` 右苯丙胺碱基当量），以及长效油剂单次储库剂量与 `scope: "daily"`。

## 二、强制防呆红线（所有 Agent 开工前必查）

### 1. 跨仓契约与联调红线
- **先契约后代码**：任何新增或变更字段、枚举值、DDI 类别 ID，必须先写入 `ValenceClient/spec/30-dataset-and-ddi.md`，再改 `ValencePKPD` 与 `ValenceDrugDataList`，最后改 `ValenceClient`。三仓严禁各自起名。
- **跨仓本地联调必跑**：同时改动任意两仓时，必须在 `ValenceClient` 临时创建 gitignore 的 `pubspec_overrides.yaml` 指向本地 `../ValencePKPD` 与 `../ValenceDrugDataList`，完整跑通：
  1. `ValencePKPD`：`dart analyze && dart test`
  2. `ValenceDrugDataList`：`flutter analyze && flutter test`
  3. `ValenceClient`：`flutter analyze && flutter test`（含 `test/contract/dataset_engine_contract_test.dart`、`curated_tiers_drift_test.dart`、`readme_numbers_contract_test.dart`）
  验证通过后立即删除 `pubspec_overrides.yaml` 并恢复未发版前的 `pubspec.lock`。没有跑通三仓测试前，台账状态严禁标为 `已完成`（见 `.agents/rules/plan.md`）。

### 2. 定量 PK/PD 与单位基准红线
- **给药质量基准 vs 血药/TDM 基准一致**：
  - 盐或前药必须核查给药剂量是按盐称重还是按游离碱/元素称重，正确设置 `parameters.equivalence_factor` 与双离子化学计量 `parameters.molar_stoichiometry`（如 $\text{Li}_2\text{CO}_3$ 分子量 `73.89`、含 2 个 $\text{Li}^+$ 离子、元素质量折算 `13.88 / 73.89 = 0.1879`，血锂 TDM 窗统一按元素 $\text{Li}^+$ `4.2–8.3 mg/L` = `0.6–1.2 mmol/L`）。
  - `alias_of` 归并模拟时，引擎必须保留被给药别名记录自身的 `equivalence_factor` / 分子量化学计量比，严禁直接拿盐的毫克数喂给游离碱主记录（见 §30.14）。
- **表观分布容积 $V_d/F$ 防二次乘 $F$**：文献来自口服给药的表观容积（$V_z/F$、$V_{ss}/F$、$V_1/F$）必须标注 `vd_basis: "Vd/F"`（或 `"VdF"`），由引擎按 $V_{d,\text{true}} = (V_d/F)\cdot F_{\text{oral}}$ 还原，严禁标成 `"V1"`/`"Vss"` 导致血药浓度被乘两次 $F$。
- **活性代谢物物理浓度与 PD 效价严格解耦（§30.11）**：
  - `potency_ratio` 仅允许进入 `effectConcentrations` 驱动受体占有率/主观强度与耐受，**绝对禁止**乘进物理血药浓度 `concentrations` 或 `metaboliteConcentrations`（否则可待因 10× 吗啡效价会把物理血药浓度虚增数倍并污染化验校准）。
  - 高首过口服代谢药（安非他酮、文拉法辛、右美沙芬等）必须开启 `presystemic: true` 与 `oral_absorption_frac`，否则肠肝首过生成的代谢物会被母药低 $F$ 吞没。
  - 仅在临床 TDM 明确采用「母药 + 代谢物」总和窗（如氟西汀、文拉法辛、利培酮、安非他酮、阿米替林/丙米嗪/氯米帕明）时令 `active_moiety_sum: true`；仅测母药（氯氮平、卡马西平）或异构前药（可待因、曲马多）必须设 `active_moiety_sum: false`。
- **给药途径、半衰期与储库 `scope`**：
  - 严禁给仅限静脉/肌注/皮下/局部浸润的药物（全麻诱导药、多肽、酯类局麻药）保留模板默认 `oral` 途径或 `F = 0.75`、`half_life = 6 h`。
  - 不可逆酶抑制剂与囊泡耗竭剂（不可逆 MAOI、呋喃唑酮、双硫仑、利血平、沙芬酰胺）必须显式设置 `ddi_washout_h`（如 `336.0`），不得依赖几小时的血浆半衰期判断 DDI 窗口（见 §30.10）。
  - 多周/多天肌注油剂或皮下埋植剂（如 `hrt_tu`、`hrt_ev`、`hrt_mpa` 注射途径、`hrt_t` 埋植途径）必须在途径分级显式声明 `scope: "single"`，严禁继承口服 `scope: "daily"`。
- **双靶点客户端展示对称性**：`PdTargetGroup.net`（去甲替林、地昔帕明等 NET 主靶点药物）的 `secondaryIc50` / `secondaryOccupancy` 代表 **SERT（`5-HT`）**，UI 严禁把所有次级靶点硬编码写成 `NET` / `NE`。

### 3. DDI 矩阵与说明书防污染红线
- **严禁无脑模板克隆 DDI 规则**：
  - `dose_weighted: true` **仅限** `mechanism == "cns_sedation"`（见 §30.8），其他任何机制一律 `dose_weighted: false`，引擎亦做硬拦截。
  - 拆类或调整类成员后，逐条核对四语文案与 `sources`：严禁残留内部审计备注（如 `第四轮…`、`Round-4…`），严禁把 `UNVERIFIED` 与无关 FDA 标签拼在同一条 `sources` 里伪造已核实状态，严禁把 `base.json` 规则指向 `journal.json` 专属类别。
  - 具有强跨类代谢抑制或高致死特殊机制的个体药物，必须通过独立专类（`nsaid`、`pde5_inhibitor`、`disulfiram`、`serotonergic_opioid`）或 `secondary_ddi_classes`（`cyp_inhibitor`、`qt_prolonging`、`enzyme_inducing_anticonvulsant`）精确挂载，严禁因“类平均风险低”把高危个体交互抹平为 `lowRisk`。
- **DailyMed / 外部说明书入库强校验**：
  - 入库前必须校验活性成分、给药途径与目标人群：一律拦截顺势疗法（`homeopathic`、`HPUS`、`suis`、`X`/`C` 稀释度）、兽药（`veterinary`、`for dogs/horses/swine`、`Prascend`、`Zoletil`、`Kavault`）、防晒化妆品/止汗剂/洗手液（`SPF`、`sunscreen`、`deodorant`、`hand sanitizer`、`face serum`），以及局部滴眼液/外用软膏/阴道霜冒充全身口服或注射制剂的记录。
