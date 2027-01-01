# 10 决策记录

每条记录回答一个问题：为什么这样设计。改契约时，如果推翻了之前的决定，新写一条，旧的那条标「已被 §10.N 取代」，不要删。

## §10.1 三个包走 Git tag，不走路径依赖

- 日期：2026-12-04
- 决定：`valance_ui`、`valence_pkpd`、`valence_drug_data_list` 在 `pubspec.yaml` 里只写 `git:` + `ref:`，不写 `path:`。
- 原因：CI 和发版要能复现同一个构建；本地 workspace 联调会让人不知不觉提交路径依赖，换台机器就断。`melos.yaml` 只在开发时连工作区，`scripts/bump.sh` 统一改写 ref 并在提交前重生成 CI-clean 的 lock。
- 影响：§20 不涉及；`.agents/rules/dependencies.md`。

## §10.2 备份信封版本与应用版本号解耦

- 日期：2026-12-04
- 决定：备份信封用自己的整数 `version`（当前 2），不跟随 `pubspec.yaml` 的 `3.0.0-alpha.x`。
- 原因：应用版本每个 alpha 都在动，数据结构并不是。绑在一起会让每次发版都像改了一次数据格式，导入端无法判断兼容性。
- 影响：§20.1、§20.2。

## §10.3 过新的备份直接拒绝，不做前向兼容

- 日期：2026-12-04
- 决定：`version > maxSupportedBackupVersion` 抛 `UnsupportedBackupVersionException`，不尝试读取。
- 原因：读不懂的字段静默丢弃，用户会以为导入成功，实际已经丢数据。宁可让用户升级应用，也不做半截导入。
- 影响：§20.2。

## §10.4 内置数据集严格失败，用户自定义药宽容恢复

- 日期：2026-12-04
- 决定：内置数据集解析失败必须让测试和构建挂掉；用户备份里的自定义药先严格解析，失败后按 §20.8 修复或跳过。
- 原因：内置数据是本仓能修的，坏了要立刻发现；用户的历史数据修不了源，一条坏记录不能让整份备份全部作废。
- 影响：§20.8、§30.4。

## §10.5 文案集中到 `lib/i18n/`，用架构测试守门

- 日期：2026-12-04
- 决定：所有 `VlLocale.*` 分支只能出现在 `lib/i18n/`；领域文案拆进 `lib/i18n/domains/`。
- 原因：散落在页面里的三目表达式没人能保证四语齐全，后续模块（Feelings 等）也会各写一套。用 `test/architecture/i18n_hygiene_test.dart` 把这条规则变成测试，比写在文档里可靠。
- 影响：`.agents/rules/i18n.md`。

## §10.6 客户端不提供 Web / PWA 目标（已被 §10.8 取代）

- 日期：待补
- 决定：Flutter 客户端只构建 Windows、Android、iOS；不做 Web。
- 原因：待补。
- 影响：`README.md` 的平台表；`PARITY.md` 里残留的 Web/PWA 描述已不适用。
- 状态：**已被 §10.8 取代。**

## §10.7 本地用户数据改用 Drift + SQLite3MultipleCiphers 全库加密

- 日期：2026-12-12
- 决定：
  1. 本地用户与隐私偏好数据（用药记录、体重与化验校准、自定义药物与集合、周期计划、情绪感受、库存、自定义物质颜色、已提醒槽位、隐私应用偏好与工作台布局）不再以明文 JSON 存入 `SharedPreferences`，统一迁入由 `drift` + `sqlite3`（`sqlite3mc` 构建钩子 / Web 端 `sqlite3mc.wasm`）驱动的全库加密 SQLite 数据库。
  2. 仅保留启动首帧外观所需的非敏感键（主题 `valence-theme-v1` 与语言 `valence-locale-v1`）在 `SharedPreferences`，确保解锁界面与首屏即时应用用户主题与语言。
  3. 密钥采用信封加密架构：随机生成 256-bit 数据库主密钥（DEK）执行 `PRAGMA key = "x'...'"`；默认将 DEK 存入平台安全存储（Windows Credential Manager / Android Keystore / iOS Keychain / Web 安全存储）实现无感加密；用户在设置中开启可选「应用密码锁」时，用 PBKDF2-HMAC-SHA256 + AES-256-GCM 口令派生密钥包裹 DEK 并删除未加密 DEK，启动时必须输入口令解锁。
  4. 升级首次打开时在单个数据库事务内自动迁移 `SharedPreferences` 中遗留的明文 JSON 键，提交成功后立即清除明文键。
  5. 手动导入/导出仍遵循 §20 v1/v2 JSON 备份信封；桌面文件夹同步维持现有行为。
- 原因：本地明文 JSON 存在隐私泄露风险，且单键整包覆盖缺乏事务性与表级查询能力；`sqlite3mc` 原生通过 Dart build hooks 覆盖全平台且兼容 Web Wasm，DEK 信封架构可在无需整库 `PRAGMA rekey` 的前提下安全开启/修改/关闭应用口令锁。
- 影响：§20.9、`lib/services/database/`、`lib/state/`、`lib/features/feelings/state/`、`pubspec.yaml`。

## §10.8 支持 Flutter Web（Wasm + JS）与 GitHub Pages 部署

- 日期：2026-12-12
- 决定：
  1. 取代 §10.6，将 Flutter Web（`--wasm` 编译，带 CanvasKit JS 自动回退）列为正式交付平台之一，由 `.github/workflows/pages.yml` 在 `main` 分支自动部署到 GitHub Pages，并由 `.github/workflows/build.yml` 的 `web` job 打包 `valence-web.zip` 随 Release 发布。
  2. Web 端复用与原生一致的全库加密架构（`sqlite3mc.wasm` + IndexedDB VFS + WebCrypto 不可导出密钥，见 §10.7）。
  3. 明确 Web 端能力边界：提供浏览器文件导入/导出（`file_selector`），不包含 PWA 安装提示、Web File System Access 文件夹同步、系统通知或原生托盘/后台调度。
- 原因：免安装在线体验和跨设备临时访问价值高，且 Flutter 3.50 Wasm + `sqlite3mc.wasm` 可在纯浏览器内完整保持本地加密与离线计算，无需引入后端。
- 影响：取代 §10.6；`CLAUDE.md`、`README.md`、`README.zh-CN.md`、`PARITY.md`、`.github/workflows/build.yml`、`.github/workflows/pages.yml`、`.agents/rules/dependencies.md`。

## §10.9 安装默认空药物库 + 标准化外部药物库协议（仓库链接 / ZIP）

- 日期：2026-12-31
- 决定：
  1. `ValenceClient` 安装并首次启动后**默认不包含任何内置药物、DDI 规则或说明书**，不再在运行时自动加载 `valence_drug_data_list` 的内置资产（该包不再作为运行时默认数据来源，仅作为可选测试夹具或独立标准药物库仓库存在）。
  2. 原「自定义药物集（`CustomDrugSets`）」升级为标准化的**「药物库（Drug Libraries）」**系统，支持：
     - 填写标准药物库仓库链接（如 `https://github.com/<owner>/<repo>`、`owner/repo`、清单 URL 或直链 `.zip`）在线拉取并导入；
     - 本地手动选择 `.zip` 药物库归档包（兼容 GitHub Download ZIP 顶层目录）或单个 `.json` 药物数组文件离线导入；
     - 在加密 Drift 数据库（`DbDrugLibraries`）中离线持久化每个库的清单、药物记录、DDI 规则与说明书分片，支持按库启停、按库内分组启停、从仓库链接一键更新及删除；
     - 个人手建自定义单药（`DbCustomDrugs`）继续独立保留，不受药物库增删影响。
  3. `ValenceDrugDataList` 仓库同步清理全部实验性化学品（RC / `black_zone`），仅保留常见 OTC/补剂、常见处方药、常见精神科药、一类/二类管制药物（临床精麻与传统经典管制物）及常见激素类药物（HRT），并在根目录提供标准 `valence_library.json` 清单，作为首个标准药物库示范仓库。
- 原因：客户端本体与药物数据解耦后，既避免应用本体默认携带任何敏感/受控物质清单，又允许用户按自身需求与合规边界自行导入、更新、组合不同药物库（含 HRT、临床精神科或自定义团队库），同时导入后全部内容保存在本机加密库内，保持 100% 离线可用。
- 影响：§30.1、§30.6、§30.9、`lib/services/database/valence_database.dart`、`lib/services/drug_library_loader.dart`、`lib/state/engine_store.dart`、`lib/state/package_insert_repository.dart`、`lib/ui/widgets/custom_drug_sets_panel.dart`、`lib/ui/views/onboarding/onboarding_flow_view.dart`。

## §10.10 年龄参数支持精确值与基于客观人体发育的 7 档年龄区间

- 日期：2026-12-31
- 决定：
  1. 在 `UserPhysiology` 与设置页生理档案中同时支持可选的**精确年龄**（`age_years`，合法范围 `[10, 120]`）与**年龄区间**（`age_bracket`），不填则保持纯体重/纯体成分历史口径无损兼容；两者同时存在时以精确年龄优先。
  2. 年龄区间不按任意整十岁切分，而是按客观人体发育与临床药代动力学（ICH E11/E7、肾小球滤过率 GFR 与肝血流随龄演化、Tanner 青春期 SHBG 跃迁与中老年肌少症拐点）划分为 7 档：
     - `early_puberty`（10–13 岁，代表龄 12 岁）：青春早期（Tanner I–III，SHBG 尚未完全降至成人基线，相对体液与单位体重代谢率偏高）
     - `late_adolescence`（14–17 岁，代表龄 16 岁）：青春中后期（生长与性成熟过渡，CYP/肾脏发育接近成人峰值）
     - `young_adult`（18–25 岁，代表龄 22 岁）：青年成熟期（骨骺闭合、GFR 与肝血流处生理峰值，前额叶髓鞘化完成至约 25 岁）
     - `prime_adult`（26–39 岁，代表龄 32 岁）：成年稳定期（PopPK 成人基准段，参考锚点 30 岁对应全部年龄乘子 = 1.0）
     - `midlife`（40–59 岁，代表龄 50 岁）：中年过渡期（40 岁起出现肌少症体脂缓增、GFR 与肝血流缓降及 SHBG 缓升）
     - `older_adult`（60–74 岁，代表龄 67 岁）：老年早期（肾滤过储备下降约 25–35%，I 相肝清除与体液占比明显回落）
     - `advanced_age`（75+ 岁，代表龄 80 岁）：高龄期（肾脏与肝血流储备显著下降，亲水药 $V_d$ 缩小、亲脂药半衰期延长、SHBG 偏高）
  3. 算法按 30 岁为 `1.0` 连续锚点，将有效年龄接入四条互不重复计数的生理通道：① 仅通过 BMI 估算 LBM 时叠加 Deurenberg 方向肌少症体脂修正（显式填写体脂率或 LBM 时不覆盖）；② 区分肾清除占比与肝 I 相 / II 相葡萄糖醛酸化路径缩放消除速率 $k_e$；③ 无体成分输入时按 Watson 体液随龄衰减修正酒精 Widmark $r$；④ 按全生命周期 SHBG 曲线（青春早期偏高、18–35 岁成人平台、35 岁后缓升）修饰未用药基线 SHBG（用户显式填写 `baseline_shbg_nmol_l` 时不覆盖）。
- 原因：兼顾隐私保护（用户无需填写精确年龄或每年手动更新）与临床药理准确性，使青春期与中老年用户的肾/肝清除差异、体液变化及 SHBG 趋势有据可循。
- 影响：§20.11、`valence_pkpd`（`AgeBracket`、`UserPhysiology`、`predictE2HrtShbg`）、`lib/state/engine_persistence.dart`、`lib/ui/widgets/physiology_settings_section.dart`、`lib/ui/widgets/e2_shbg_prediction_card.dart`、`lib/i18n/domains/physiology_shbg_messages.dart`。

## §10.11 引入 P0–P2 多尺度机理 PK/PD 扩展与平台无关穿戴体征接口

- 日期：2027-01-01
- 决定：
  1. 在不破坏现有临床 HRT 储库/体成分/血检 OU-Kalman 底盘且完全向后兼容（全部新字段可选）的前提下，参考同为 GPL-3.0 的 Piru 机理模型，在 `valence_pkpd` 落地 P0–P2 六项定量升级：
     - **三层对数耐受与差异化安全终点**：支持 `acute`（会话内快速脱敏）、`adaptive`（日-周级适应）、`deep`（月级深层神经适应，受「剂量超治疗上限 × 慢性占空比」双重平滑门控，防止常规治疗量误触发）及慢 5-HT 合成耗竭池 `synthesis`；支持 Gaddum 同靶点竞争占据叠加、耐受调制边 $\mu_R(t)$ 与独立恢复速率的呼吸/心血管/认知安全终点（显式量化断药后耐受不对称恢复导致的复吸过量缺口）。
     - **多相缓释制剂与口服进食延迟**：剂量附加字段 `extras.meal_state`（`fasted` / `light` / `full`，见 §20.5）与药物可选 `release_profile` / `meal_lag_scale`（见 §30.15），以质量守恒闭式核精确叠加一阶/慢吸收半衰期/零级与升序渗透泵（如 Concerta、Ritalin LA、Adderall XR）。
     - **通用米氏饱和清除与饱和前药活化**：泛化 RK4 固定/事件分段积分器，同时支持容量限制清除（乙醇、苯妥英、GHB）与容量限制前药生物活化（可待因、二甲磺酸赖右苯丙胺），自动展现出剂量天花板与拖尾延长（见 §30.16）。
     - **CYP/UGT/转运体机械 DDI、实时动态清除缩放与时变联合中枢抑制负荷**：支持可选 `cyp_roles`（底物 $f_m$ / 强中弱抑制剂 / 诱导剂 / `prodrug_activation` / MBI 洗脱期，见 §30.17），双向推导前药失活 vs 毒性蓄积警告、在多药耦合模拟中动态缩放清除率 `clMult`，并输出时变联合呼吸/CNS 抑制负荷曲线与峰值时刻。
     - **Borbély 启发式双过程睡眠地平线与 3 点 Gauss-Hermite IIV 置信带**：耦合过程 S（含腺苷 $A_{2A}$ 拮抗衰减）与过程 C（昼夜节律 + 褪黑素相位修饰）预测最早可持续入睡时刻，以及 $3 \times 3 \times 3$ 精确 Gauss-Hermite 正交求积（节点 $\pm\sqrt{3}, 0$，权重 $1/6, 2/3, 1/6$）P10/P50/P90 个体变异区间（含删失占比与 `p90Censored` 显式标记）。
  2. **穿戴设备生理与运动数据分层解耦（当前为预留接口）**：
     - 在纯 Dart 引擎（`valence_pkpd`）定义平台无关的标准化时间序列模型（心率/静息心率/$\Delta\text{HR}$、睡眠时段与入睡时刻、运动负荷/步数/能耗、结构化主观打卡；入口内置生理边界清洗、Huber 鲁棒残差与 30 分钟中位数降采样）及阻尼 Levenberg–Marquardt 经验贝叶斯（MAP）个体参数反演器 $(\eta_{CL}, \eta_{\text{lag}}, \eta_{EC50})$（含运动心率混杂剔除、非提示自发打卡默认 MNAR 降权及删失睡眠下界铰链残差）。
     - 在客户端 `lib/services/wearable_telemetry_bridge.dart` 预留统一的 `WearableTelemetrySource` / `WearableTelemetryRegistry` 多源适配器接口（预留 Apple HealthKit、Android Health Connect、Garmin/Oura/第三方导入扩展点），在 `lib/state/pkpd_recompute_pipeline.dart` 贯通穿戴 MAP 后验回灌至未血检校准药物的主 PK/PD/DDI 管线；**当前未接入真实原生穿戴插件、也未在生产 UI 开启睡眠地平线 / IIV 置信带 / 穿戴设置入口**，自动化测试以合成与夹具数据覆盖全链路，待后续各平台适配器完成后再开放 UI。
- 原因：吸收 GPL-3.0 生态（Piru `0cbcb99`）成熟的急性 CNS 耐受、多相剂型、CYP 机械互作与穿戴闭环校准能力，同时保持纯 Dart 引擎跨 6 端零原生依赖与默认离线隐私边界。
- 影响：§20.5、§30.15–§30.18、`THIRD_PARTY_LICENSES.md`、`valence_pkpd`、`valence_drug_data_list`、`lib/services/wearable_telemetry_bridge.dart`、`lib/state/pkpd_recompute_pipeline.dart`。

