# 任务台账

所有任务的唯一进度记录。对话里说「做完了」不算，改这里才算。改之前先读 `.agents/rules/plan.md`。

| 序号 | 任务 | 说明 | 依赖 | 状态 |
| --- | --- | --- | --- | --- |
| 1 | 补文档缺陷 | 原 `DEFECTS.md` #1–#9（CI 权限与工作流去重、README/SDK 对齐、§10.8 Web 与 `PARITY.md`、release 日志收口、5 个超大 Dart 文件拆分）全部修复并验证，已归档删除 `DEFECTS.md` | — | 已完成 |
| 2 | 适配 Drift 加密数据库 | 全量用户与隐私偏好迁入 Drift + sqlite3mc 加密库、自动迁移并清除旧明文 JSON、支持可选应用密码锁（见 §10.7、§20.9） | — | 待验证 |
| 3 | PK/PD P0 药理事实与减害修复 | 修复 EC50 体重抵消、DDI 活跃窗口按 PK/洗脱期对齐、精神科占据率与窄治疗窗纠偏、贴片皮肤储库与生物利用度（详见 `plan/pkpd_todo.md` P0） | — | 计划中 |
| 4 | PK/PD P1 校准与数值架构升级 | 两分量 Kalman/MAP 校准并回灌 PD/耐受、PK 自适应事件网格、因果耐受池与准确洗脱 ETA、效应室精确积分、活性代谢物链路（详见 `plan/pkpd_todo.md` P1） | 3 | 计划中 |
| 5 | PK/PD P2 客户端工具与性能 | MME 统一 CDC 2022、稳态工具支持 $k_a$、清除 ETA 基于模拟曲线扫描、分子量边界校验、跨途径折算与 Worker Isolate 重算（详见 `plan/pkpd_todo.md` P2） | — | 计划中 |
| 6 | 清理 DrugDataList RC 并标准化药物库格式 | 删除 `ValenceDrugDataList` 全部实验性化学品（RC）与黑区（保留 7 个数据集共 586 种药物与 510 份说明书），新增标准 `valence_library.json` 清单规范（见 §10.9、§30.9） | — | 已完成 |
| 7 | 客户端默认空库与药物库系统升级 | 安装后默认无内置药物，自定义药物集升级为药物库管理：支持填写仓库链接（GitHub/清单/ZIP URL）或本地选择 ZIP/JSON 导入、启停、更新与删除，加密落库；自动测试全绿，待真机/实测联调验收（见 §10.9、§30.9） | 6 | 待验证 |
| 8 | PK/PD P3 混合半机理分子动力学演进 | 引入可选 `molecular_pk` 层（动态 CYP/UGT/CES 酶池与 PK 级 DDI 曲线调制、Well-Stirred 首过、Vermeulen SHBG 游离激素平衡、脑内 $K_{p,uu}$ 与 $k_{\text{on}}/k_{\text{off}}$ 滞后、个体酶活性校准，详见 `plan/pkpd_todo.md` P3 #14–#18） | 4, 5 | 计划中 |
