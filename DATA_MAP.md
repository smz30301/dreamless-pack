# 配置与数据流

## 2026-11-30 · 敌方贴图

`data/core_demo/arenas.json` 的敌人目录与 `data/core_ecology/ecology.json` 的敌人、召唤物目录共用同一贴图规则。`presentation/unit_visual.gd` 以 `unit.template_id` 读取 `assets/demo/enemies/<ID>.png`，62 张敌方图统一为 96×96，透明内容底边为 y=84。素材来源登记于 `assets/demo/ASSET_LICENSE_REGISTRY.csv`。本次替换只涉及显示资源。

## 2026-11-30 · 战场池、事件文案与胜利金额

- `data/core_demo/arenas.json` 定义 M22–M30 的棋盘、出生点和道具。`data/core_maps/maps.json` 将其分入三章普通战场池，每张 3 套部署和目标。已有存档继续使用 `nodes[].battlefield` 和原来的 Seed。
- `data/core_demo/content.json` 的事件 `choices[][1]` 提供付出和所得。`core_adventure_view.gd` 根据选中的操作对象更新按钮状态，事件结算继续走 `Adventure.apply`。原部署侦察效果改为写入 `run.demo.pending_effects` 的一次开场护盾，卡特的先遣准备专精在重选后写入同一字段。
- `content.json` 的 `rewards` 定义普通 10、精英 22、首领 40。`data/core_ecology/ecology.json` 的旧生态精英奖励为 25。`core_loot.gd` 的旧独立普通战入口同样发放 10。已落盘的待领奖励沿用存档金额。

## 2026-11-30 · 技能占位与遗物结算

`departure[].skills` 保留三个 String 槽位，以空字符串表示未装备，兼容旧满配档。`data/core_demo/content.json` 登记 R13–R18。战斗限次和待结算效果保存在 `arena.unit_flags`、`arena.relic_flags` 与 `arena.defer_pending`。R18 章节限次记在 `run.demo.relic_leave_chapters`，残响变化写入经济账本。

## 普通战斗地图（2026-11-28）

| 数据 | 来源与写入 |
| --- | --- |
| 基础地图 | `data/core_demo/arenas.json` 定义 21 张普通图的六角尺寸、墙体、掩体、部署、补给与色调 |
| 章节池和布局 | `data/core_maps/maps.json` 的 `normal_pools` 分配三章各 7 张；每图有三套部署、任务与提示 |
| 节点选图 | `run/core_route.gd` 在新战役写入普通节点的 `battlefield`，同一路线上的普通节点各用一张图。敌方阵容仍读取节点的原遭遇 ID |
| 战中恢复 | `run/core_demo_save.gd` 检查节点战场归属及空间快照；旧档缺少 `battlefield` 时按原遭遇读取地图 |

## 问号事件配置与结算（2026-11-27 接入）

[逐选项参数表](design/QUESTION_EVENTS_25_PARAMETERS.md)定义 25 个事件 ID、50 个选项。`data/core_demo/content.json` 登记新目录；`core_route.gd` 为新档按章抽取 3 专属与 2 通用，旧档继续读取已保存的 E01–E06。`core_question_events.gd` 在候选状态中结算事件，选择 −1 可直接离开并留下收据；`run.demo.pending_effects` 和 `pending_ap` 在首份战斗快照成功保存时核销。G09 的 `event_encounter` 锁定遭遇，`encounter_used` 按章记录地图与敌人阵容键；卡特重选排除该键。胜利额外 14 残响经 `event_g09` 结算奖励收据领取，重复领取会拒绝。规则检查覆盖 25 房零资源基础项、50 个选项各一组可执行样例、新事件离开、旧 E 事件恢复、G09 待战存读档、base／P4 实战入口和奖金幂等；尚未覆盖所有目标、背包与压力组合。

## 三章美术 Demo（2026-11-25）

| 数据 | 来源与写入 |
| --- | --- |
| 章节与专属遭遇 | `data/core_demo/arenas.json` 定义三章和精英池。`data/core_demo/fixed_arenas.json` 按地图 ID 保存对手、章次、地面设施和首领记忆键 |
| 专属地图与机关 | `battlefield_lab/definitions/*.tres` 引用原始地格和机关。`core_demo_catalog.gd` 读取并复制棋盘。`core_fixed_map_mechanism.gd` 复用实验室的回合机关，战中保存到 `arena.fixed_map` |
| 存档兼容 | `run.demo.routes` 有两章的存档按旧章次继续，新档写入三章。首领首次击败沿用前两章的既有记忆键，第三章新增 `dread_boss` |
| 标题页 | `run/core_campaign_controller.gd` 的 `show_home()` 直接生成主标题、装饰金线和主菜单，并根据存档读取结果显示菜单项 |
| 像素图 ID | `assets/demo/` 下按角色部件、敌人/召唤物模板、图标 ID 和场景插画存储。现有战斗数据持续提供模板 ID，显示层按 ID 加载纹理 |
| 小狗外观 | 持久犬 ID 确定毛色及帽饰预设。`tools/build_demo_art.py` 中的犬种与方向锚点将帽饰、背包和独立项圈生成到统一的 64×64 画布，右向镜像左向。`presentation/demo_art.gd` 按朝向叠放部件，组队和战斗共用纹理 |
| 技能与敌人图形 | `tools/demo_art_details.py` 保存技能符号与敌人特征的像素路径，`tools/build_demo_art.py` 以现有技能或敌人 ID 生成纹理 |
| 地格显示 | `core_board_view.gd` 从现有轴向坐标和高地层级生成 2D 格顶位置，点击显示多边形后交回同一轴向坐标 |
| 战场样图 | `tools/build_battlefield_art.py` 从 `data/core_demo/arenas.json` 和 `data/core_maps/maps.json` 读取尺寸、高程与坡口，生成 `assets/demo/battlefields/M01.png` 与 `M05.png`。三个遭遇布局共用一张矩形底板。M05 边 0–3 的立面、角色、点击和战术叠层共用 13 像素每级的高差，背边维持 2 像素薄边。西坡沿 `[3,2] → [4,2] → [5,2]` 的格心连接。内墙、单位和木箱按 Y 绘制。M08 裁切夹具由 `--fit-preview` 单独生成 |
| 战场授权 | `tools/build_demo_art.py --registry-only` 以 UTF-8 重建 `assets/demo/ASSET_LICENSE_REGISTRY.csv`，登记原创底板和五项 GitHub 参考来源 |
| 存档 | `user://core_run_v1.json` 使用项目配置指定的 `DogDungeon Art Demo` 用户目录。在 Windows 默认位于 `%APPDATA%\DogDungeon Art Demo` |
| 授权和修改记录 | `assets/demo/ASSET_LICENSE_REGISTRY.csv` 由 `tools/build_demo_art.py` 导出，覆盖 PNG 和程序绘制的素材 |

## 战斗界面与奖励

| 数据 | 存储与校验 |
| --- | --- |
| 棋盘投影 | presentation/demo_art.gd 与 tools/build_battlefield_art.py 共用纵向投影比例 0.866。core_board_view.gd 对普通与专属地图使用同一套可用空间缩放，移动叠层取 Battle.action_reason |
| 战斗反馈 | `core_battle.gd` 在结算期间收集移动路径、出手、伤害、治疗和倒地动作。`presentation/core_battle_feedback.gd` 负责回放及合成短音效，`unit_visual.gd` 按回放显示血条和姿势。存档只写结算后的权威状态 |
| 敌人意图 | Battle.intent_view 按现有行动计划派生类型与显示文本。存档 intents 仍保存既有预警文本，读档校验使用同一格式。图标由 presentation/demo_art.gd 原创绘制 |
| 遗物候选 | Settlement.begin 以 Seed、战斗序号及奖励来源生成两个合法候选，写入 settlement.rewards[].options。领取时核对选项和绑定对象，保存选中的 item。候选不足两件时，以残响奖励结算 |
| 结算迁移 | core_save.gd 校验旧版形状后，将活动的 recovery、recovered 步骤迁为 complete。保留 settlement.recovery 的已确认记录与 ap_target，空记录表示无 AP 代价。旧档待领取的固定遗物会补齐候选或转换成残响 |

## 七列分岔路线（v4）

| 数据 | 存储与校验 |
| --- | --- |
| 路线结构 | `run/core_route.gd` 分别给连线和房型派生 Seed。`run.demo.routes` 逐章存储完整节点图。`entries` 保存六个入口，`col` 为固定列号 0–6，`layer` 从 0 开始 |
| 房型和预算 | 普通战 +2、精英 +5、商店 −5、营地 −7，事件和宝箱 0。固定层之外，同一父节点的多个出口房型不同。精英和随机营地从第 6 层开始，第 14 层没有营地。同类精英、商店、营地之间不能直接相连 |
| 宝箱 | `kind: chest`，`reward` 为按章的 8、10、12 残响。`run.demo.ledger` 以 `<run_id>/chest/<node_id>` 为唯一入账键，与节点完成状态一起写入 |
| 旧档 | v3 保留原节点、遭遇和连线，按原 `lane` 排布。更早的横版地图沿用历史显示规则 |

## 历史 · 可控随机路线 v3（2026-11-24）

| 数据 | 来源与写入 |
| --- | --- |
| 章节生成 | `run/core_route.gd` 从六种节点配额抽取五条基线路线，各自按 Seed 打乱。共用起始战斗、首领和章末撤离 |
| 连边 | 在相邻深度之间试加跨路线边，只有所有起点到首领路径仍同时满足节点配额和 −5 到 +5 权重区间时才保留 |
| 权重 | 普通战斗 +2、精英 +5、营地 −7、商店 −5、事件 0。权重按地图节点计算，事件实际变体在总分之外 |
| 生态预算 | 节点 `slot` 用于生态遭遇。普通战斗按前后段使用 0/1。旧档保留精英槽 2 与首领槽 3。新档精英和首领来自固定配对 |
| 事件变体 | 每个事件节点按 Seed 独立抽取 8% 普通战斗、8% 商店，其余沿用既有事件。`Route.entry_kind()` 决定实际入口 |
| 存档 | `run.demo.routes` 保存完整节点图，版本 3 附路径和难度统计。旧路线按对应样式读取 |

## 核心战役 P5（2026-11-21）

| 数据 | 来源与写入 |
| --- | --- |
| 轮廓、桥组、层级、目标与部署 | `data/core_maps/maps.json`；`core_map_catalog.gd` 用正式节点战斗 Seed 选布局，和原图资源组合 |
| 局内地形与战术 | `core_arena_grid.gd` 提供坡口、阻挡、高地视线及范围；`core_map_state.gd` 维护机关、目标、位移和桥位 |
| 版本及恢复 | `run.demo.p5` 标记新冒险；`arena.spatial` 存布局、轮次、水位、阀门冷却、目标、箱位与计数 |
| 游戏结果 | 四类目标复用战斗结果信号和战后结算，死亡和撤离流程照常 |

[地形与高度规则](design/TERRAIN_AND_HEIGHT_SYSTEM_V1.0.md)

## 核心战役 P4（2026-11-20）

| P4 数据 | 来源与读写 |
| --- | --- |
| 名册与生态 | `data/core_ecology/ecology.json` 保存新增敌人的数值、战术、反制、22 个阵型、12 组协同、8 张图的池与威胁预算 |
| 路线选阵 | `core_ecology_catalog.gd` 用 Run Seed、节点、基础遭遇及各章威胁预算选择阵型。当前选择写进节点 `content`，`p4_base` 保存原类型和首领身份 |
| 预警与执行 | `core_ecology_plans.gd` 生成同一先攻系统的计划，`core_ecology_effects.gd` 复用既有移动和伤害。未进入 P4 的旧遭遇仍用原分支 |
| 快照 | `run.demo.p4.version = 1` 选择新生态，`arena.ecology` 保存兵种状态、临时格、施放、反制和协同。V1 信封、签名和原子提交依旧 |

## 核心战役 P3（2026-11-20）

| P3 数据 | 来源与读写 |
| --- | --- |
| 名册、技能及专精 | `data/core_specials/roster.json` 保存 12 角色、33 技能与候选；`balance.json` 保存数值尺度、敌方体型、护盾、出战单位和各专精属性 |
| 新冒险 | `run.demo.p3.version = 1` 选择 P3 规则。以同一 V1 信封保存专精、岩伴状态、章节重选和种子确定的候选 |
| 战斗 | `core_special_battle.gd` 处理专属机制与辅助单位。抓取、失衡、倒地、潮湿、引信、资源、延迟效果写入 `arena.p3`；辅助单位按同一棋盘和队列快照读回 |
| 局外角色 | `run.profile.specials` 记录成功归返的身份，`run.profile.dogs` 继续保存死亡、失踪与休整。旧规则仍可读取无 P3 字段的存档 |

## P2 共用数据

| 数据 | 来源与读写 |
| --- | --- |
| Demo 内容配置 | `data/core_demo/arenas.json` 保存地图、机关参数、敌人、首领和遭遇；`content.json` 保存事件、遗物、商店和记忆规格 |
| 开局普通犬与技能 | `core_departure.gd` 读取犬舍和研究权限，再应用核心阵亡、失踪及休整记录。开局维持三槽。`core_progression.gd` 使用现有技能资源和三槽去重规则处理局内学习、局内强化及技能池解锁；职责标签只用于教习分类与展示 |
| 路线与随机性 | `core_route.gd` 生成两章有向路线。`core_demo_catalog.gd` 派生各系统的 Seed。`run.demo` 保存已生成路线、可达进度、商店库存、事件掷值、遗物和技能候选 |
| 战斗状态 | `core_battle.gd` 维护单位、回合、状态、冷却和压力；`core_arena_grid.gd` 构建实际地图；`core_arena_rules.gd` 执行机关、敌方 Intent 和首领阶段。`core_battle_result.gd` 保留结果事实 |
| 奖励与九格背包 | `core_loot.gd` 定义物品和奖励来源，`core_inventory.gd` 执行战外管理，现有战斗行动处理战中消耗。收藏品保留自己的 ID 与格子 |
| 节点与结算 | `core_adventure.gd` 协调事件、商店、营地和撤离，`core_settlement.gd` 写入本战结果、领取和恢复收据。`run.demo.battles` 保存本局已完成战斗的结算记录 |
| 双货币 | `core_economy.gd` 统一结算 `run.echoes` 与 `run.profile.memory`，账本分别在 `run.demo.ledger` 与 `run.profile.ledger`。商品、库存、扣款与收据同批提交 |
| 遗物与局外档案 | `core_relics.gd` 管理持有、绑定及触发；`run.demo.relics` 保存持有记录，战斗快照保存当场触发限次。`core_profile.gd` 记录成功、失败、记忆、解锁、收藏和犬的永久状态 |
| 核心存档 | `user://core_run_v1.json` 继续使用 `dogdungeon-core` 版本 1 和 SHA-256。新增 `run.demo.version = 1` 与 `run.profile`。提交检查当前修订并在进程租约内原子替换，旧 V1 活动档走原路径 |
| 历史战役与犬舍 | 历史入口管理 `user://campaign_save_v1`、`user://meta_state.json` 和 `user://content_integration_v1`。核心入口只读历史犬舍与研究权限，永久状态写入核心档 |

地图与内容数据在启动时校验，存档中的新结构由 `core_demo_save.gd` 校验。完整运行和档案兼容范围见 [P2 完整报告](../reports/stage_p2/STAGE_P2_COMPLETE_IMPLEMENTATION_REPORT.md)。

<!-- STAGE16B_FINAL_CLOSURE -->
## Stage16B 最终收束（2026-10-28）

中央数值已正式接入：16 NORMAL、2 SPECIAL原型、9敌人、9 Card、36 Skill；迁移前后实际数值差异0。
原26套：H 421,043 / G 422,045项；永久个体V1：H 5,815 / G 5,863项，均通过。
性能仍部分完成，存在长帧与未完全解释的内存增长。最终依据为项目外reports/stage16b/STAGE16B_FINAL_REPORT.md；以下旧阶段记录保留历史用途。
data/balance四个JSON管理现行数值；balance_data_service负责校验/缓存/同一Resource装配；history保留出生配置版本。永久ID、出生属性、RNG及Run/Meta版本不变；Meta/Run验证缓存绑定配置指纹。
<!-- /STAGE16B_FINAL_CLOSURE -->


## Stage16B 第二轮性能收尾（2026-10-27）

存储包装1/Run5/Campaign1字段和格式不变。Validator仅本次验证复用State，不静态保留Run；类型缓存只读，按allowlist及加载模型/State源码指纹失效。RunStore缓存只保留四字段身份和实际字节SHA/目录版本上下文，公开读独立解码；临时完整校验、rename后实际SHA绑定及变化时全量相等比较保持。旧版本迁移不缓存，失败失效。

结论为部分完成：保存验证复用局部State与不可变字段类型，RunStore改为四字段身份memo；结算/关闭改为同样严格的身份查询，完整SHA/字段/领域/原子提交校验保持。H/G各三轮真实十战完成，但明显长帧仍存在，内存增长未认证无泄漏。数值迁移0，不开始Stage16C/15A。

证据与恢复：../reports/stage16b/performance-followup/STAGE16B_PERFORMANCE_FOLLOWUP_FINAL.md、ACCEPTED_EVIDENCE.json、SOURCE_AUDIT.json；../backups/before-stage16b-performance-followup。旧日期章节为历史结果。

## Stage16B 当前检查点（2026-10-26）

run_save_value_codec新增validate：与encode相同类型/深度/数量限制，类型检查不再创建丢弃的编码树。run_save_validator保留完整领域校验。RunStore新增实例私有单记录缓存：实际全文件读取+SHA一致、同目录/版本上下文才复用已严格验证记录，返回深复制，错误/变化时失效；候选和临时文件仍严格验证，旧格式不缓存迁移结果。

Meta/Run/个体存档版本、编码、提交协议、恢复和幂等凭证未变。缓存不保存动态Battle目标、HP合法性或未来配置重载状态；若后续支持静态配置热重载，须将配置epoch纳入验证上下文或清除实例缓存。

只读数值资料：../reports/stage16b/gate0/effective-before.json、effective-after-fix.json及balance-audit1/RESOURCE_INVENTORY.json、NUMERIC_FIELDS.csv、dynamic-before.json。含422资源/子资源、2063标量数字字段（含枚举）、112固定Seed结果与8个实际Boss/精英机制。当前未新增正式balance配置/加载器，迁移数为0。

普通个体validate会复核Seed生成值；未来模板调整必须保持旧配置可复核，禁止令已有个体重新随机或误判损坏。原before/codec批次OS内存PID为console启动器，RSS列无效；新版工具核实游戏子进程PID再采样。


## Stage16A 性能诊断与定向修复（2026-10-26）

MetaStore每次完整读实际字节并SHA256，仅原字节/路径/模式/迁移及版本上下文相同才复用私有验证文档；公共State仍独立。候选导入→tmp/flush→完整回读→备份→rename顺序保持。Meta2/Kennel2/Run5/个体Battle2不变，无新增保存字段。功能兼容：原52组H/G 421043/422045项；普通永久个体V1各12部分 5807/5863项，均通过。性能条件部分未达：500个体Meta/Run保存P95上升约14%/25%，部分UI仍超过100ms。未认证自然全战役60FPS；未开发Stage16B/15A/SPECIAL。

最终报告：../reports/stage16a/STAGE16A_FINAL_REPORT.md；全部文件/证据：FILE_MANIFEST.md、TEST_EVIDENCE.md、SOURCE_AUDIT.json（同报告目录）。旧图形提前退出保留失败原文，最终52组采用新串行补验；历史弹窗独占错误未复现，未标记修复。Windows既有rename空窗和编辑器旧退出提示保留。


## 普通小狗永久个体系统 V1（2026-10-21）

新增正式个体专项12部分在Headless／Graphic分别通过5794／5865项；每模式99次独立进程检查点恢复，采用进程诊断均为0，583个运行源文件指纹一致。图形中断尝试与补验分别保留，完整采用索引见`../reports/normal-individual-v1/final-visual3/ACCEPTED_SUMMARY.json`。

原26套双模式兼容回归52组也全部通过：Headless421043／Graphic422045项，原断言保持，采用诊断为0。完整机器索引：`../reports/normal-individual-v1/VERIFICATION.json`；一次未复现的旧图形弹窗诊断单列于最终报告，不作为已修复记录。

恢复期例外：整个Run为ABANDONED且completed_battles为空时，正常归队者rest=0，其他恢复者不减期；整个Run完成过Battle后再放弃时，包含个人参战数为0的中途招募成员仍rest=1；其他合法终局按正常规则。DEAD/MISSING先正常归档。该确认例外阻止零战斗放弃耗尽名册后反复收容，不新增存档字段或协议版本。

NORMAL模板→PersistentDogRecord→RunPartyMember，三层ID独立；永久名册位于Meta2.kennel_data.persistent_dogs，不属于RunState。生命存储状态为ALIVE/MISSING/DEAD；可出战／恢复／冒险中由恢复期和活动token派生。

五项出生属性由normal_stat_generator的独立Seed、算法版本和配置确定，预算48–52含移动／射程及沉着项，使用有限可行集合的犬种倾向加权抽样。属性固定，了解仅改变reveal_mask。真实Battle计算不隐藏或修改数值。

检查点顺序：Run纯值校验与追加提交→永久个体幂等同步→允许继续；终局按开局恢复名单及永久参与集合归档，完成奖励／犬种记录后关闭Run。死亡旧living快照拒绝；找回必须匹配原失踪事件。

版本为Meta2、Kennel2、Build预设2、Run5、个体Battle2；storage及Campaign仍为1。旧Meta1及Run1–4显式迁移，原字节与迁移身份凭证保留。完整字段和边界：../reports/normal-individual-v1/PERSISTENT_DOG_DATA_DESIGN.md、META_RUN_MIGRATION.md。

## Stage14B 验收（2026-10-18）

活动存档storage_version=1、run_save_version=4、campaign_schema_version=1；Meta/犬舍版本仍为1。RunPhase原15个枚举不变，章节阶段独立；新Run使用survival_rules_version=3。

Run成员保存伤势/治疗凭证、Stress和FLED历史，MentalState由Stress派生。recruit_opportunities与active_recruitment_source保存来源/候选/费用；Battle保存rescue_context。恢复前交叉校验来源、权限快照、流水、成员及战斗证明。

招募：Run检查点→原犬舍同步；终局：终局检查点→奖励/犬舍→CLOSED，重复Summary不改写已关闭槽。processed_recruitments按Campaign/房间保存Run Member ID。新候选Seed由Run Seed/章节/节点/类型派生，旧缓存不重抽。格式1–4及旧Meta兼容通过；详见`../reports/stage14b/RUN_SAVE_FORMAT.md`与SOURCE_AUDIT.json。

## Stage14A（2026-10-15）

RunState → CampaignState → ChapterState（图缓存、入章快照、Boss结果、完成记录）；队伍/Supply/RunDeck仍属于RunState，Meta不保存活动战役。新增V4=3、Room ELITE=7/BOSS=8、Phase CLEAR=15/TRANSITION=16/SECRET_CHOICE=17，旧枚举数值不变。

RunSeed→Chapter→Map/Room→Encounter/Boss/Event/Reward独立域；房间ID带章节，预览不消耗RNG。私有Encounter/EnemyData承载原能力，不改正式资源。Boss计划→原EnemyIntent/Snapshot→Telegraph→原Resolver→原BattleResult→RunPersistence。

最终MetaRewardCalculator汇总所有章节的实际战斗/房间；原奖励公式和版本1不变，无叠加Boss永久奖金。Battle ID、补给receipt、章节阶段、Meta Run token与犬舍历史分别去重；旧档领取凭证不变。

25套×Headless/Graphic，共50次完整运行通过；检查407598 / 408377项。最终失败、ERROR、WARNING、释放访问、重复连接、孤立节点与运行器失败均为0。

证据：../reports/stage14a/final/summary.json。完整报告：../reports/stage14a/STAGE_14A_REPORT.md。后续各节为历史阶段记录。

## Stage13B-4 局外构筑

日期：2026-10-14

MetaState 保持顶层版本 1，新增 build_data 与 content_research 子版本 1。unlocked_content.skills/traits/cards 是永久权限；build_data.presets 是可序列化计划。Run 启动复制 skills/traits/cards/characters/build 五部分，RunMember 与 RunDeckState 独立持有实际状态。研究扣费和解锁由 research_purchase 同一事务保存；Build 服务沿用 MetaStore。

24 套 × Headless/Graphic，共 48 次完整运行通过；检查 361832 / 362539 项，Stage13B04 专项 5109 / 5126 项。最终采用结果失败、ERROR、WARNING、释放对象访问、重复信号及孤立节点诊断均为零。

正式证据：../reports/stage13b04/final/summary.json；完整说明：../reports/stage13b04/STAGE_13B04_REPORT.md。以下均为此前阶段记录；当前行为以本节为准。

## Stage13B-3 永久技能权限

Meta 顶层版本保持 1；skill_research.version 为 1，保存 initialized、origin 和 purchases 凭证。unlocked_content.skills 是唯一解锁集合；purchases 仅记录事务结果。新档初始 12 项，旧档缺少研究子结构时标记 LEGACY 并兼容开放全部 NORMAL 技能。

SkillResearchService 通过原 MetaStore 在一次候选快照中扣费并解锁，失败不提交；重复已拥有技能不收费。SkillPoolAccess 是奖励与招募共同权限过滤接口。正式 Run 开始时复制已研究集合为稳定快照，再规划开局技能、RANDOM_THREE、SMART_SYNERGY 和普通招募；SPECIAL 固定技能保留。角色装备、奖励候选、本局快照与永久权限分别管理。

23 套测试 × Headless/Graphic，共 46 次完整运行通过。检查 356723 / 357413 项；Stage13B03 专项 3925 / 3935 项。最终采用的通过记录中，失败、ERROR、WARNING、释放对象访问、重复信号、孤立节点及运行器失败均为零；早期故障另行保留，不计入最终通过。

正式证据：../reports/stage13b03/final/summary.json；验收：../reports/stage13b03/STAGE_13B03_REPORT.md。开发止于 Stage13B-3。

以下为此前阶段验收记录；当前入口和技能权限以 Stage13B-3 节为准。

## Stage13B-2 永久犬舍数据

MetaState.meta_version 保持 1；kennel_data.kennel_version 为 1。KennelState 保存 owned_characters、discovered_characters、character_history、unlocked_characters（预留）、initialized、processed_runs 和 processed_recruitments；原 members 占位数组保留兼容。

CharacterOwnershipManager 通过既有 MetaStore 加载最新快照后提交。首次初始化只执行一次，移除所有权保留发现与历史。招募候选出现后记发现、确认入队后记拥有；招募生成器及 Run Member 构造保持原实现。终局读取既有 Run 诊断，按 template_id 合并成员数据；历史与 run_token 去重凭证在同一次保存中提交。Research Point 的 pending/claimed 事务保持原时机。

每模板每局 runs 增加 1；battles、victories 按实际成员参战/获胜次数累计，同模板多成员相加；伤害和治疗使用既有战斗诊断，死亡与离队保留在档案。旧存档补齐默认字段，未知未来犬舍版本只读保护。

22 套 × Headless/Graphic，共 44 次完整运行通过；检查 352798 / 353478 项。失败、ERROR、WARNING、freed、duplicate、orphan 和 runner 失败均为零。犬舍专项 490 / 501 项；每模式 100 次重复历史提交、100 次犬舍 Save/Load、3 次独立进程重启验证。

本阶段止于普通角色所有权、档案及 Run 同步。未来解锁字段仅预留。正式证据：../reports/stage13b02/final/summary.json；完整交付：../reports/stage13b02/STAGE_13B02_REPORT.md。

以下版本内容为历史验收记录，当前行为以 Stage13B-2 节为准。

## Stage13B-0/1 永久数据（历史）

MetaState与RunState分离，Run过程中不修改Meta。`MetaRewardCalculator`只读结算快照；独立随机Run凭证不改变已有种子或run_id。`MetaService`在Run结束后保存pending，确认后一次性把余额、统计、claimed_receipt写入同一快照。`MetaStore`先写并验证.tmp，再保留.bak，最后替换正式JSON；失败不提交内存余额。默认 `user://meta_state.json`，测试仅用报告沙盒。未知未来版本只读保护，受支持版本保留未知JSON扩展字段。

Stage13B-0/1 验收完成。21 套 × Headless/Graphic，共42次完整运行通过；检查 352308 / 352977 项，所有失败、ERROR、WARNING、freed、duplicate、orphan和runner失败均为零。Meta专项 4166 / 4179 项，每模式1000次奖励计算、1000次Save/Load、1000次重复领取拒绝及3次独立Godot进程重启验证。两模式重放同一控制样本，不能叠加为自然游玩样本。

独立MetaState、JSON恢复与原子提交、Research Point奖励、持久化去重与小型奖励面板已完成。Stage13B-0/1验收时，后续内容未开始；无研究点消费、解锁、犬舍、装备、等级或永久属性强化。最终证据 `../reports/stage13b01/final/summary.json`。

## Stage13A 验收记录（历史）

Stage13A 功能及最终验收通过：20 套 × Headless/Graphic，共 40 次完整运行；检查 348142 / 348798 项，失败、ERROR、WARNING、freed、duplicate、orphan 均为零。Stage13A 九分部 53808 / 53928 项。最终证据 `../reports/stage13a/final/summary.json` 与 `verification.json`。

默认 V3 八层二十四房间，另有 START/END，固定四场 Battle。满员招募支持确认换人，DISMISSED 保留历史；食物、手动配粮、Hunger/Stress、Camp、五种 Event、有限库存 Shop、主动撤退 RETREATED 和完整结算已接入既有 Run 模型。V1/V2 保留。

生命周期每模式实际完成 100 次 Battle 创建/释放、100 次 DebugClear、50 次 Restart、50 次 Camp 和 50 次 Shop 进出；1000 资源/事件种子、1000 V3 招募种子、120 地图种子、100 满员替换。两模式重放同一组控制样本，不叠加为独立自然样本。真实截图覆盖 34 类。Gate 快照保留于 `../backups/stage13a-gate*/`。Stage13A验收时Stage13B尚未开始。

## Stage13A 当前数据流

`RunState` 持有 V3 Graph、成员历史、Supply 和房间历史；各 Model 仅持有 State，不互相引用。Controller 验证合法边 → 配粮事务 → 进入既有 Battle/Reward 或 Camp/Event/Shop → 唯一业务收据 → 完成房间。room_seed、RUN_EVENT、招募与奖励使用独立 RNG 域。`run_outcome` 独立于既有 15 个 RunPhase；RETREATED 冻结后续转移。`run_survival_config.gd` 集中参数，`run_supply_state.gd` 保存收支与移动收据。

## Stage 12C 历史数据流（2026-10-11）

业务提交 → 深复制纯值表现事件 → Presentation Queue → 视觉代理 / Tween → 幂等收尾与输入解锁。业务坐标、occupancy、实际伤害和死亡仍由原 HexGrid / EffectResolver / Battle Runtime 决定；队列不抽取业务 RNG。Run 接收纯值 BattleResult，排空表现并跨安全帧后释放 Battle、持久化一次；source / generation / phase / inside_tree 守卫阻止退出后回写。

| 源码 / 配置 | 当前职责 |
|---|---|
| presentation/animation_settings.gd | 共享速度 1 / 2 / 4、Skip、CLI 参数与持续时间换算；不设置 Engine.time_scale |
| presentation/battle_presentation_queue.gd | 纯值快照、串行事件、busy 输入锁、generation、Tween 跟踪、取消和退出清理 |
| presentation/card_animator.gd | DRAW / PLAY / DISCARD / SHUFFLE，批量抽牌错峰与牌堆视觉代理 |
| cards/deck_manager.gd / ui/hand_ui.gd / ui/card_ui.gd | 实际牌堆提交后发事件；固定槽手牌、选中状态及真实 Draw / Discard 计数 |
| presentation/unit_animator.gd / unit_visual.gd | 提交前路径快照、独立视觉根与代理、连续路径插值、位移 / 双交换 / 行动提示 |
| presentation/combat_feedback_animator.gd | 实际正伤害 / 正治疗 / 死亡反馈，复用代理租用与统一收尾 |
| scripts/hex_grid.gd / combat/combat_effect_resolver.gd | 原 BFS 和落地顺序；捕获表现数据，正治疗只发实际恢复量 |
| presentation/route_node_button.gd / run/run_route_ui.gd | 十四节点原拓扑、悬停呼吸、提交前纯值确认快照与离场清理 |
| presentation/reward_card.gd | 三卡共用固定布局、Hover、确认与不透明完整 Tooltip |
| run/reward_offer_mode.gd / run/run_state.gd | SMART_SYNERGY / RANDOM_THREE；新 Run 默认 RANDOM_THREE，运行中模式冻结并导出 |
| run/random_three_offer_planner.gd | 正式白名单 / 排重 / 已有技能与卡牌上限过滤、稳定 ID 排序、独立 RNG 无放回抽样 |
| run/run_reward_model.gd / run_card_reward_model.gd | 仅缓存未命中时按模式调用；历史记录携带模式，取消与重复读取复用原候选 |
| skills/skill_offer_planner.gd / cards/card_offer_planner.gd / traits/trait_offer_planner.gd / run/run_offer_synergy.gd | 原 SMART_SYNERGY 与 Trait 策略完整保留 |
| run/run_reward_ui.gd / run_node_ui.gd | 紧凑居中窗口，简单正面、技术 Tooltip、待替换与实际授予分离 |
| run/run_controller.gd | 各界面共享设置；战斗排空与释放、静态奖励背景、退出代次失效 |
| run/run_diagnostics.gd / run_result_ui.gd | 从真实历史区分随机 Skill/Card 候选与选择，不伪造推荐角色或联动计算 |
| tests/stage12c_* / ../tools/verify_stage12c.py | 九分部专项；最终十八套两模式，旧业务断言通过显式 Skip 保持即时口径 |

Skill 合法池仅为正式 NORMAL 主动技能并排除接收成员已有项；Card 合法池仅为正式九卡并排除已达三份上限项。候选为 0 / 1 / 2 项时原样返回，不重复补齐。RANDOM_THREE 的关系 / 推荐原因为空并明确 `synergy_evaluated=false`；原 Planner、标签和评分不删除。Trait 继续使用原规划器，不随 Skill/Card 模式切换。

最终十八套双模式：Headless 273,483 / Graphic 273,923 项通过，失败及ERROR / WARNING / freed / duplicate / orphan诊断全为零；Stage12C九分部2964 / 3099。权威总表 `../reports/stage12c/final/verification.json` 共36行并保留各行实际证据路径，摘要为 `final/summary.json`。123张采用PNG覆盖40类，完整文件清单与保护哈希分别见 `FILE_MANIFEST.md`、`SOURCE_AUDIT.json`。

证据目录 `../reports/stage12c/`：`step1-verified`、`step2-final3`、`step3-final`、`step4-final`、`step5-final`、`step6-final`、`step7-final`、`step8-final`、`step9-lifecycle-final` 为九个已通过阶段门。生命周期每模式 138 普通动画、25 Cancel、25 Skip、69 Battle创建释放、52清场、78奖励进出、30重开，3312旧运行时WeakRef释放；同相位采样稳定，static_memory包括不断累计的测试证据，不能直接等同纯游戏内存。`baseline.json` 指向修改前完整项目备份；`FILE_MANIFEST.md` 与 `SOURCE_AUDIT.json` 列全部源码改动和264个保护文件哈希。以下 Stage 12B 数据流为历史记录。

## Stage 12B 历史数据流（2026-10-09）

只读定义 → RunState（固定七层 Graph V1、本局牌库、成员与历史） → 每场全新 Battle Runtime → 纯值 BattleResult → 严格 Persistence → 原 Skill Reward → Route Selection → Card / Trait / Rest → 下一战或 Summary。选中路径为四战与三功能节点；没有保存文件、永久个体或 Meta。

| 源码 / 配置 | 当前职责与参数位置 |
|---|---|
| run/run_route_node_data.gd / run_route_graph_data.gd | BATTLE / REST / CARD_REWARD / TRAIT_REWARD；十四节点、逐层连接、可达/当前/访问/完成记录与校验 |
| run/run_route_graph_generator.gd | 固定七层两节点拓扑、独立 RNG、公开遭遇事实；功能层组合为 Rest/Card、Rest/Trait、Card/Trait |
| run/run_seed.gd | Route Graph、Battle、Skill Reward、Card Reward、Trait Reward 分域种子；不修改全局随机流 |
| run/run_state.gd | 十四阶段；Graph、本局成员、RunDeckState、技能/卡牌/特质/休息历史、debug_assisted 与纯值导出 |
| cards/card_catalog.gd | 九种正式卡白名单；initial_deck_ids() 读取 battle_test.tscn 的实际 starting_deck，不复制另一份起始牌表 |
| run/run_deck_state.gd | initial_card_ids / card_definition_ids / cards_acquired；单卡 max_copy_per_card=3；校验与深复制导出 |
| cards/deck_manager.gd / card_instance.gd | 每场重建 Draw / Hand / Discard 和独立物理卡实例；不向定义写状态 |
| run/battle_setup_data.gd / run_battle_adapter.gd | 复制本局牌定义与存活成员，注入新的 Battle；禁止 Run 内调试重开、切图和切遭遇绕过流程 |
| cards/card_data.gd / cards/data/*.tres | setup_tags / payoff_tags / package_tags；九卡仅补描述性机制元数据，成本和效果保持 |
| traits/data/*.tres | 十六 NORMAL 特质的三类机制元数据；SPECIAL_FIXED / TEST_ONLY 不进入普通奖励池 |
| run/run_offer_synergy.gd | 只读混合 Skill / Card / Trait descriptor；按成员、来源和真实 capability 检查 setup→payoff，不把描述性范围/流派冒充联动 |
| cards/card_offer_planner.gd / traits/trait_offer_planner.gd | 三个不同合法候选、局部 RNG、Complement / Bridge / Wildcard、实际角色/回退原因与真实关系事实 |
| run/run_card_reward_model.gd | node 缓存；每节点一次 ADD 或 SKIP，受三份上限约束，只改本局牌定义 |
| run/run_trait_reward_model.gd | node/member 缓存；存活 NORMAL 接收者、ADD / REPLACE / Cancel / SKIP，始终只有一个特质槽 |
| run/run_rest_model.gd | ceil(max_hp×35%) / Stress−3 / 全体 ceil(max_hp×15%)且 Stress−1；上下限、死亡排除、一次选择和 Skip |
| run/run_route_ui.gd / run_node_ui.gd | Graph 公开预览与五态；同份锁定 plan、实际份数/角色/原因、特质确认和实际休息选项 |
| run/run_controller.gd | source/generation/phase 守卫、路线与节点流程、Battle 生命周期、放弃、重新组队和诊断刷新 |
| scripts/battle_test.gd / scripts/enemy_unit.gd | debug_clear_battle()、挂起请求/安全点、DEBUG_CLEAR 死亡原因；复用死亡和胜利流程，不制造伤害 |
| run/battle_result_data.gd / run_persistence.gd | 可选清场字段兼容旧结果；严格纯值校验与原子回写；Run 标记和清场次数/敌人数 |
| run/run_diagnostics.gd | 从事实历史重建；节点访问、候选/实际角色、选择/替换/跳过、休息实际量、原战斗/Debug 指标各自统计 |
| run/run_result_ui.gd | 只读路线、技能计数及最终构筑、Card/Trait/Rest 历史、最终牌库与特质、实际诊断和样本边界 |
| tests/stage12b_* / ../tools/verify_stage12b.py | Debug / Graph / Nodes / Deck / Cards / Traits / Rest / UI / Integration / Observation 专项 |

实际起始牌库：打击×2、重咬×2、速射×2；冲刺、战术步、推击、急救、站稳、干扰吠叫各一，共十二张九种。Run 每次从场景正式定义读取；单卡上限在 RunDeckState，战斗抽/手/弃堆仍属于 Battle。技能、Trait 和 HP / Stress 跨场保留，AP / CD / Status / Memory / Trait 消耗次数不跨场。

奖励关系边界：Card 全队存活构筑加共享牌库；Trait 只读取指定接收者构筑加共享牌库。自身移动与 CARD 记忆要求同一成员；动量还需该成员有伤害技能，战术接力需数字技能。CARD 冲刺/战术步只供给 POSITION，不供给记录主动距离的 MOVE。战地医护利用自身产生的治疗；锚定不能把推敌当作自身受推；共情不能把增加压力当作为他人减压。AOE / MELEE 等描述标签不直接形成关系。复杂作用域无法证明时保守不宣称联动。

Bridge 需要共享协同包并引入当前未有机制。正式起始牌库已含全部九种卡，Card Bridge 的 introduced_tags 为空；UI 和统计记录请求 Bridge、实际 Wildcard。受控 MarkPrey-only → 干扰吠叫是单独标注的小构筑示例，未改变正式初始牌组。

统计去重：节点来自 graph.visited_node_ids，包含当前放弃节点；Card/Trait Offer 以 node/member/generation 唯一记录候选槽，缓存重放不重复计数；选择、替换和休息以 node 去重。roles 只读 selected_role；traits_selected 包括 ADD 和 REPLACE，traits_replaced 单列。hp_restored / stress_removed 取休息历史实际限幅结果，不抵减战斗承伤或压力。旧 total_damage、damage_taken、stress_applied、panic 与 partial battle 口径保持。

Debug Clear 脚本默认关闭，开发测试场景显式启用。Debug 事件和死亡原因不进入普通 EFFECT DAMAGE、护盾或伤害 Trait；BattleResult 保留 debug_clear_used / debug_enemies_cleared，Run 汇总 debug_assisted / debug_clear_count / debug_enemies_cleared_total。Summary 的 NATURAL 标签仅表示未清场；自动控制夹具仍需另行标注，不据此计算自然胜率。

最终证据：`../reports/run-stage12b/final/verification.json` 汇总十七套×两模式三十四行，含每行原始 evidence_directory 与 log_path；Headless 270,412 / Graphic 270,717，失败/ERROR/WARNING 为零。Stage12B 为 177,440 / 177,480；相同三十五组完整 Debug Run 与三十组控制生命周期分别在两模式重放，不能算七十组独立自然 Run，natural_runs=0。12A/12B 生命周期与 master 退出零 orphan 断言通过；没有独立 orphan 断言的旧套件不新增虚构测量。

交付证据：SOURCE_AUDIT.json 记录项目修改五十六、新增五十、保持四百六十七文件；FILE_MANIFEST.md 列源码与配置。screenshots/ 收纳三十九张采用原生 PNG（01～38 加卡牌 648 高布局），SCREENSHOT_INDEX.md 保留来源映射。STAGE_12B_REPORT.md、ROUTE_GRAPH_OBSERVATION.md、RUN_REWARD_OBSERVATION.md 为最终报告；step* / final/regression / final/verified 的 JSON、日志和首次失败文件为原始审计证据；quick runner、临时日志与 backups 不进入游戏导出。

旧 run_definition_data / route_*.tres 保留用于兼容和历史数据测试；当前 Run Controller 初始化七层 Graph，实际遭遇来自已选 Battle 节点。原 SkillOfferPlanner、SPECIAL、战斗数值与项目入口保持。当前参数与流程以本节为准，以下为历史数据说明。

## Stage 12A 历史数据流（2026-10-09）

共享定义（只读） → RunPartyMemberState（本次 Run） → Battle Runtime（每场全新） → BattleResultData（纯值快照） → Persistence → Reward / 下一场 / Summary。没有 Autoload、保存文件或永久个体。

| 源码 / 配置 | 职责与修改位置 |
|---|---|
| run/run_state.gd | 种子、阶段、房间索引、成员、完成战斗、奖励历史与纯值诊断；合法阶段转换 |
| run/run_party_member_state.gd | 独立成员 ID、模板 ID、HP / Stress / 生死、3 技能与特质、本次计数；永久 ID 留空 |
| run/run_definition_data.gd / run/data/route_*.tres | 四个有序遭遇节点；前三场奖励、末场索引 3 |
| run/run_catalog.gd / run/run_seed.gd | 3 路线目录、校验；Route / Reward / Battle 分域种子与局部 RNG |
| run/run_setup_ui.gd | 16 模板、36 技能、16 Trait；两槽选择、去重与快速开始、重新组队恢复 |
| run/battle_setup_data.gd / run/run_battle_adapter.gd | 复制存活成员入场数据；正式 Stats，稳定槽位和独立 Loadout；禁用调试重开接口 |
| scripts/battle_test.gd | 可选 run_mode、一次 battle_finished、Run 初始化和纯值 capture_run_progress；默认旧模式保持 |
| run/battle_result_data.gd / run/run_persistence.gd | 全入场成员、存活、死亡与诊断快照；严格校验后原子回写，避免重复结算 |
| run/run_reward_model.gd | 调用现有 Planner；room/member/generation 缓存；Add / Replace / Cancel / Skip；只改 Run 构筑 |
| run/run_reward_ui.gd | 显示同一 plan、正式效果与缩放、实际回退角色、协同原因和前后直接边 |
| run/run_controller.gd | 场景生命周期、source / generation / phase 守卫、四场流程、放弃确认、重开与诊断刷新 |
| run/run_diagnostics.gd | 从历史重算并深复制导出，不持有旧 Node / Resource，不向 CombatDiagnostics 写全局累计 |
| run/run_result_ui.gd | 只读 Summary；放弃的未完成战斗单列；重新组队仅发信号 |
| scenes/run_test.tscn / tests/stage12a_* / ../tools/verify_stage12a.py | 独立入口、七步专项、100种子 / 30重开、16组双模式回归 |

参数位置：Run 默认种子与快速开始配置在 `run_setup_ui.gd` 的 seed_input / DEFAULT_TEMPLATES / DEFAULT_SKILLS；场次与顺序在 route_*.tres。模板 HP / 攻击 / 敏捷 / 法术 / 沉着在 characters/data/*_stats.tres；AP / 移动 / 普攻范围在模板 .tres；技能消耗 / 冷却 / 范围 / Scaling 在 skills/data/*.tres。Run 沿用正式值，不添加单独平衡副本。

候选池边界：Controller.set_reward_candidate_pool(pool) 只在组队或 READY 且未生成候选时接受外部列表；当前默认正式 36 技能全解锁，未来解锁层可提供子集，本阶段不查询账号、不记录解锁或永久技能。SPECIAL / TEST_ONLY / 当前成员已装备技能不进入候选；另一个成员拥有同技能不禁止。

诊断口径：total_damage 只计玩家对敌 EFFECT DAMAGE 的 actual；damage_taken 计玩家单位实际承伤（含地形），不再次加 HAZARD；压力按玩家目标 stress_applied，恐慌按 panic_triggered，不能用压力前后差值；rooms_completed 只计胜利，single_survivor_battles 按入场人数。部分战斗快照不增胜败或通关。成员累计字段每次覆盖重算结果，不重复累加。

## Stage 11E 历史数据流（2026-10-08）

NORMAL 没有职业；模板只决定属性底盘，技能决定战斗定位。Skill Family 与 Synergy Package 只组织内容，不限制装备。Synergy 来自共享机制。未来 Run 候选在构筑连贯性 Coherence 与探索 Discovery 之间平衡，不能纯随机。

| 数据/源码 | 职责与修改位置 |
|---|---|
| characters/normal_character_catalog.gd | 16 NORMAL 模板目录；get_character/get_characters/validate_all |
| characters/data/<breed>.tres / <breed>_stats.tres / <breed>_loadout.tres | 模板行动参数、五属性、三个默认空技能与 Trait；旧 A/B 默认不变 |
| skills/skill_catalog.gd / skills/data/*.tres | 36 正式技能；AP/CD/Range/Effect/Scaling/Conditions |
| skills/skill_synergy_tag.gd / skill_synergy_package.gd / skill_synergy.gd | 20 标签、8 Package、真实 setup→payoff 边与池健康 |
| combat/combat_action_memory.gd | 单位实例实际主动移动、卡牌/技能与本轮强制移动记忆；Own Turn/Round 重置 |
| combat/combat_condition_data.gd / combat_condition_resolver.gd | 20 条件、CURRENT/ACTION_START 快照；不分支技能 ID |
| combat/combat_effect_resolver.gd / scripts/hex_grid.gd | 纯读预览与实际效果、原子交换、临时物体与 occupancy |
| combat/status_state.gd | BRACED/INSPIRED/DISRUPTED 明确状态；零位移/未执行数字不误消费 |
| traits/trait_catalog.gd / trait_data.gd / trait_resolver.gd | 16 NORMAL Trait；通用条件、数字修正和 Own/Round/Battle 次数 |
| skills/skill_offer_planner.gd | plan(candidate_pool,current_skill_ids,seed) / offer；独立 RNG、Scope 过滤、角色回退 |
| scripts/test_unit.gd / battle_test.gd / sandbox/combat_sandbox.gd | build_slot_id 与 character_id 分离；三个 override 字典通过验证后整局重建 |
| ui/character_architecture_lab.gd | 16 模板选择、联动观察、种子模拟；同份 plan 供展示与诊断，Special 只读 |
| sandbox/combat_diagnostics.gd | 12 联动指标，只记录真实成功事件 |
| tests/stage11e_* / ../tools/verify_stage11e.py | 七分部检查 + 15 组双模式回归 |

共享 .tres 为定义；HP/AP/CD/Status/Stress/Memory/Trait 使用次数与临时物体属于每次战斗的实例。壁垒 HP3，阻挡移动与 LOS，可摧毁，创建者下一自身回合开始前移除；死亡、结束与重启清理。

Formal Run、Reward、Unlock、Meta、Roster、Individual Dog、Kennel、Save、Food、Trauma 未实现。

## Stage 11D 历史数据流（2026-10-07）

NORMAL长期设计为自由构筑的永久个体路线：5项核心属性 + 3主动技能 + 1特质，18正式技能/8特质/4测试属性预设保持，无职业、Family、角色ID或属性门槛；永久名册生命周期尚未实现。SPECIAL是固定身份、固定配置、特殊规则优势与严重公开代价的Run-bound路线，不是更高稀有度NORMAL，也不进入普通构筑库。

| 数据/源码 | 职责与参数位置 |
|---|---|
| characters/character_data.gd | Kind、五属性引用、默认Loadout、special_profile及基础AP/移动/普攻 |
| characters/special/special_character_profile_data.gd | 固定3技能/固定Trait或规则、优势/负面、获取/持久化/解锁元数据校验 |
| characters/special/special_rule_data.gd | BENEFIT/LIABILITY、BATTLE/RUN/META及7种明确RuleType |
| characters/special/special_rule_resolver.gd | 只执行BATTLE规则；推拉免疫、压力状态机、纯读预览及实际计数 |
| characters/special/special_rule_runtime.gd | 每单位风险状态、armed与实际触发次数；死亡/重开清空 |
| characters/special/special_character_catalog.gd | 两正式Special独立目录，不扩普通构筑库 |
| characters/special/data/*_stats.tres | 两原型固定HP、攻击、敏捷、法术、沉着 |
| characters/special/data/heavy_mastiff.tres、killer_hound.tres | 最大AP、移动、普攻范围及AP成本 |
| characters/special/data/*_profile.tres、*_loadout.tres | Profile固定技能与Loadout必须一致；固定Trait亦在这里 |
| characters/special/rules/*.tres | 巨躯、迟缓、食物×3、捕食阈值4、Trait引用与未来Run约定 |
| traits/data/blood_scent.tres | SPECIAL_FIXED、半血敌人、+1 DIRECT、PER_OWN_TURN |
| ui/special_character_lab.gd、sandbox/combat_sandbox.gd | Scene16调试选择与只读资料；整局重建，不热改规则 |
| tests/stage11d*_checks.gd、../tools/verify_stage11d.py | 独立数据校验与14套双模式测试 |

NORMAL Library为18 Skill/8 Trait；两个旧debug技能是TEST_ONLY；嗜血是SPECIAL_FIXED，不能由NORMAL装备。Profile对三个技能的ID和顺序进行固定校验；读取Special Loadout返回副本，配置同值赋回不会恢复已消费Trait次数。

Special仍走原Skill/Scaling/EffectResolver/LOS/Pattern/Status/AP/CD/Stress/Initiative/Death与Shared Hand。没有第二套技能系统。捕食攻击source_type=LIABILITY_PREDATORY，独立友伤诊断；目标预览与真正执行都按当前邻接友军及相同排序，预览不修改资源、HP、Runtime、事件或随机数。

special_metrics按special_id记录：special_character_turns、special_rule_trigger_count、forced_move_immunity_count、predatory_risk_count、predatory_armed_count、predatory_strike_count、predatory_friendly_damage、predatory_friendly_kill、frenzy_cancelled_by_stress_recovery。

重开/切图/切遭遇保留调试special_configuration，重新建立全部战斗状态。Run相关字段只读展示和验证；未来系统尚未实际执行。115个保护资源哈希保持。十四套双模式最终验收：Headless 7,599 项、Graphic 7,783 项；Stage11D 专项 412/445 项，失败、Parser/ERROR/WARNING 均为 0。独立数据校验 81 项通过；四个入口两种模式启动均通过。专项33张原生截图完成接触图核对和关键画面原尺寸检查，中文及所需字形正常，固定配置行不与手牌重叠。

Food、Hunger、Run、正式Special招募、Meta Unlock、Kennel、Permanent Roster、Permanent Death、Run结束离队、Trauma、Save尚未实现。本阶段只建立数据契约、战斗规则和调试入口；RUN/META元数据不会影响当前战斗。

以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## Stage 11BC 数据流历史记录（2026-10-06）

ScalingTermData → CombatScalingCalculator → effect_preview/resolve；基础+floor(贡献总和)，最低0。Effect新增scaling_terms、状态/半血条件与REMOVE_STRESS=8；减压不移除Panicked。初态starting_stress直接进入StressState，incoming压力先Composure再Trait。

TraitData/data/*.tres只存定义；TraitRuntime保存used/trigger_count，每OwnTurn或Round重置，trait_generated阻止递归。SkillCatalog有六Family×三正式技能，两个旧沙盒技能不计正式目录。CharacterLoadout统一校验三技能+单Trait，无NORMAL职业/属性锁。

stat_overrides与loadout_overrides独立；四测试预设只覆盖新单位五属性，不写正式资源。合法性全通过才销毁旧局，地图/遭遇/重开传递配置，HP/AP/状态/压力/CD/Trait/选择/牌堆重新建立。

参数：正式属性 characters/data/dog_a_stats.tres、dog_b_stats.tres；基础AP/移动/普攻范围成本在dog_a.tres、dog_b.tres；技能在skills/data/技能ID.tres；Trait在traits/data/特质ID.tres；测试五属性在sandbox/stat_presets/*.tres。Scaling源码在combat/，Trait源码在traits/，Build Lab在ui/character_architecture_lab.gd；11BC测试在tests/stage11bc_test_checks.gd与外层tools/verify_stage11bc.py。

81个受保护文件哈希不变，四卡机械字段保持；预览和Runtime不写共享定义，UI文本不驱动逻辑。

最终13套双模式：Headless 7183项、Graphic 7334项；11BC专项1392/1422项，最终失败/Parser/ERROR/WARNING均0，Orphan Node=0。30张中文截图及四入口双模式启动通过。精神图形首轮限时失败/超时，独立复跑236项通过，失败记录保留。报告/观察/日志/文件清单位于 ../reports/battle-stage11bc/。

Special/固定技能/代价、正式Roster、永久个体、Level/XP、装备、解锁、存档和Meta Progression均未实现。以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## Stage 11A 角色数据流历史记录（2026-10-05）

| 文件 | 定义与修改位置 |
| --- | --- |
| `characters/character_data.gd` | 身份、NORMAL / SPECIAL、Stats、默认Loadout；max_ap、move_range、attack_range、attack_ap_cost |
| `characters/character_stats_data.gd`、`data/dog_*_stats.tres` | max_hp、attack_power、agility、spell_power、composure；敏捷是速度单一数据源，后两项仅数据 |
| `characters/character_loadout.gd`、`data/dog_*_loadout.tres` | active_skill_ids三个槽位、trait_id一个槽位；validate / validate_loadout统一检查容量、重复、存在与可装备性 |
| `skills/skill_catalog.gd` | 四个正式技能的ID查询；不按角色ID或Family限制NORMAL装备，不包含沙盒AoE测试技能 |
| `skills/skill_data.gd`、`skills/data/*.tres` | SkillFamily分类；原AP、CD、射程、目标、LOS、效果保持，Family不参加合法性判断 |
| `scripts/test_unit.gd` | 复制角色属性和Loadout；get_skill_slots保留三个位置，get_active_skills过滤空槽；HP/AP/CD/Stress/Status只在运行时保存 |
| `scripts/battle_test.gd` | loadout_overrides按character_id保存配置副本；验证后整局重建，单角色更新合并其他角色配置；沿用原技能执行器 |
| `ui/skill_ui.gd`、`ui/character_architecture_lab.gd` | 三按钮、独立特质行、属性与配置草稿；空槽清除旧metadata，UI文本不作为逻辑数据源 |
| `sandbox/combat_sandbox.gd`、`scenarios/character_architecture_lab.tres` | 第15实验室、共享配置验证、跨场景/地图配置保留、整局重建诊断 |
| `tests/stage11a_test_checks.gd`、`../tools/verify_stage11a.py` | 角色架构专项与十二套双模式回归 |

数据流：CharacterData + Stats + Default Loadout → 配置副本 → TestUnit运行实例 → AP/CD/范围/LOS/状态校验 → 原效果结算器。配置草稿通过验证后创建新战斗，旧实例被shutdown并释放；新实例重新创建牌库、状态、压力、冷却和占用。

旧 `.speed` get/set只映射运行时agility，旧 `.attack_damage`只映射attack_power；CharacterData兼容属性只读，不再序列化第二份速度或伤害值。敌人速度与原先攻公式不变。Trait仅一个配置ID，当前不解析或执行；SPECIAL尚不接受普通装备流程。

四张角色专属卡牌仍按DOG_A / DOG_B限制，**Character-specific Card Design = Legacy Design Debt**；正式技能已通用，卡牌迁移留待Skill / Card Boundary Review。两个sandbox_only AoE技能继续使用旧测试限制，独立于正式三槽。Scaling、成长、特质库、特殊角色、Meta Progression均未实现。

最终十二套headless 5755项、graphic 5876项通过，失败/ERROR/WARNING均0；资源基线与配置隔离检查通过，结果位于 `../reports/battle-stage11a/verification.json`。旧sandbox图形截图首轮超时，独立复跑174项通过，首轮记录保留。以下保留历史数据流记录。

2026-10-05 验收完成：11组双模式回归，headless 5569项、graphic 5677项，失败/ERROR/WARNING均为0；36组遭遇配置、28组沙盒配置与30次切图通过。最终报告和17张截图位于 `../reports/battle-stage10d/`。 沙盒出生解析先合并地形/物件覆盖，墙、箱、尖刺覆盖均有回退测试；鼠标测试统一等待系统定位事件入队。

## Stage 10D 地图与出生历史记录（2026-10-03）

| 文件 | 定义与修改位置 |
| --- | --- |
| `battlefields/battlefield_data.gd` | LayoutMode、offset_to_axial、axial_to_offset、valid_cells、DeploymentZone；odd-r整数转换只用于地图布局 |
| `battlefields/data/rect_*_arena.tres` | width/height、部署区列边界、terrain_placements、object_placements、玩家default_spawns、职责spawn_slots；坐标保存为axial |
| `battlefields/battlefield_manager.gd` | 四地图目录、ID查索引、按有效格集合校验、完整替换生命周期 |
| `encounters/formation_data.gd` | SpawnRole枚举与中文名称；六种阵型的职责内槽位顺序，不含绝对坐标 |
| `encounters/formation_spawn_resolver.gd` | 按敌人条目顺序输出positions/roles；同类敌人按各自条目索引区分，不以职业ID覆盖 |
| `encounters/enemy_spawn_data.gd` | spawn_role=-1继承默认、slot_priority=-1按阵型、allow_hazard_spawn=false；spawn_coordinate仅Legacy |
| `encounters/encounter_data.gd`、`data/*.tres` | formation_id、allow_center_fallback=false；18项默认rect_expanded_arena，保留Legacy坐标回归 |
| `enemy/enemy_data.gd`、`data/*.tres` | preferred_spawn_role仅默认部署偏好，与战斗职业role独立；生命、速度、伤害、技能不变 |
| `ui/deployment_overlay.gd` | 只读调试绘制，区域不是Terrain，不影响occupancy |
| `sandbox/combat_diagnostics.gd` | deployment分组记录布局事实，不计入Damage或战斗平衡 |

odd-r：q=col-((row-(row&1))>>1)，r=row；反向col=q+((r-(r&1))>>1)。Rect Compact：玩家列0—1、中立2—5、敌方6—8；Rect Expanded：玩家0—2、中立3—8、敌方9—12。

职责优先级：Encounter spawn_role → EnemyData preferred_spawn_role → FRONT。槽位索引0/1/2一般对应中/上/下，侧翼索引0/1对应前/中；显示名由职责前缀和索引+1生成。阵型顺序指定槽位索引；slot_priority可显式提前一个槽位。

加载先创建地图地形/物件，再解析、校验、配置敌人节点，最后建立占用和先攻。每分配一格立即预留；优先职责槽位，其次邻近格、相邻职责槽位，最后按行列扫描敌方区。默认排除墙、箱、已占用与尖刺。相同输入不消耗RNG且结果一致。职责内正常分配后续空槽不算fallback；障碍规避或进入其他职责/散格算fallback。无合法格返回错误，正常地图不改成中央出生。

DEPLOYMENT事件保存 battlefield_layout_mode、formation_id、enemy_spawn_zone_count、enemy_spawn_role_count、spawn_fallback_count、hazard_spawn_avoided、neutral_zone_enemy_spawns、duplicate_spawn_attempts。拒绝重复候选不会实际尝试生成单位，成功局duplicate_spawn_attempts=0。诊断不保存节点引用。

## Stage 10BC 数据流历史记录（2026-10-03）

| 文件 | 职责 / 参数位置 |
| --- | --- |
| `combat/stress_state.gd`、`scripts/test_unit.gd` | 每个玩家独立压力，默认max_stress=6、stress=0；preview_stress纯计算，add_stress实际应用，refresh_ap返回实际损失AP |
| `combat/status_state.gd` | panicked不叠加，consumed标记控制自身回合消费与结束移除；max_ap不变 |
| `combat/combat_effect_data.gd` | 枚举末尾ADD_STRESS=7，旧值保持；amount及min_starting_stress条件 |
| `combat/combat_effect_resolver.gd` | 压力独立结算，条件读取行动前压力；返回stress/stress_events/panic_trigger_count，生命伤害管线保持 |
| `enemy/data/dread_whisperer.tres`、`chain_warden.tres`、`plague_spitter.tres`、`marksman.tres` | 四种新敌人的生命、速度、移动、普攻、技能顺序与评分规则 |
| `enemy/abilities/`、`enemy/ai/` | 低语、梦魇、铁钩、锁链束缚、腐疫喷吐、瞄准、狙击资源与轻量策略；统一Effect结算 |
| `enemy/target_priority_rule.gd`、`enemy/priority_rules/` | 原六类后追加六类特征及权重，保持旧序号 |
| `enemy/target_priority_system.gd` | 接收battle/ability上下文，纯计算；Target Reason由评分产生 |
| `scripts/enemy_unit.gd` | 实例aim_target_stable_id（本战斗目标节点名）与aim_active；configure、死亡、狙击结果后清理 |
| `scripts/enemy_intent.gd` | stress_preview、panic_preview、forced_move_destination、hazard_preview、aoe_cells、affected_target_ids、aim_target_id、aim_state、failure_reason、synergy_reason；snapshot深复制预览明细 |
| `encounters/encounter_manager.gd`、`encounters/data/` | 18项目录、出生校验和实例化；新资源仍为静态axial坐标，无等级/难度缩放 |
| `sandbox/scenarios/`、`sandbox/combat_sandbox.gd` | 新战局11—14、starting_stress、0/3/5压力与聚散预设；完整重开 |
| `sandbox/combat_diagnostics.gd` | 精神与生态事实计数，压力不计入生命Damage |

压力预览/应用返回 `{before, after, amount, applied, panic}`：amount是请求量，applied是上限截断前实际增加量。例5+2达到6，applied=1，触发一次恐慌后after=3；已恐慌4+2，applied=1、after=5，不追加恐慌。梦魇条件读取同次行动开始快照：2→4不虚弱、3→5虚弱、5→恐慌回3仍虚弱。初始压力由战斗初始化调用add_stress，因此初始6同样触发恐慌。

ADD_STRESS EFFECT事件保存stress_before/after/amount/applied/panic_triggered。恐慌在自身turn start消费；PANIC_AP_LOST只记录实际少恢复的AP。压力、恐慌消费状态、瞄准、冷却、当前生命/位置、Intent Snapshot不得写入共享Resource。治疗不改压力，敌人不接受压力效果。

### 六类新增目标特征

| 特征 | 纯计算值 |
| --- | --- |
| HIGHEST_STRESS | stress / max_stress；无压力的单位为0 |
| NOT_PANICKED | 没有恐慌为1，有恐慌为0 |
| CLUSTER_VALUE | 技能Radius Pattern有效格内存活小狗数量 |
| HAZARD_PULL_VALUE | 现有can_force允许完整Pull且最终落点为危险地形时为1，否则0 |
| MELEE_ALLY_PROXIMITY_AFTER_MOVE | 合法拉拽落点距离≤1的存活其他近战敌人数，attack_range≤1 |
| LOS_EXPOSED | 既有has_los可达为1，否则0 |

继续 `score=Σ(feature×weight)`；合法目标先筛选，同分按stable_order、坐标、节点名。低语者偏高压力并降低已恐慌目标；看守偏危险落点与近战邻接；喷吐者偏命中人数；猎手偏低生命、无护盾与视线。铁钩没有新数学：沿六方向直线完整拉2格，路径或落点阻挡、定身、越界均非法。狙击锁定原瞄准ID，失败仍消耗行动并清空Aim，不重选目标。

### 当前18种遭遇

| 编号 / 资源 | 中文名 | 实际敌人组合 |
| --- | --- | --- |
| 01 first_contact | 初次接触 | 步兵×2 |
| 02 iron_wall | 钢铁壁垒 | 守护者×2、战争号令者 |
| 03 assassin_hunt | 刺客狩猎 | 暗影刺客×2、咒术法师 |
| 04 cursed_ground | 诅咒之地 | 咒术法师、战争号令者、步兵×2 |
| 05 elite_patrol | 精英巡逻 | 守护者、暗影刺客、咒术法师 |
| 06 dark_squad | 暗影小队（默认） | 守护者、暗影刺客、咒术法师、战争号令者 |
| 07 support_fortress | 支援堡垒 | 守护者、战争号令者×2 |
| 08 execution_team | 处决小队 | 暗影刺客、咒术法师、战争号令者、守护者 |
| 09 hook_and_fang | 钩与獠牙 | 锁链看守、暗影刺客、步兵 |
| 10 nightmare_hunt | 梦魇狩猎 | 恐惧低语者、暗影刺客 |
| 11 plague_line | 疫病防线 | 守护者、腐疫喷吐者×2 |
| 12 kill_zone | 猎杀区 | 守护者、猎手 |
| 13 cursed_shot | 诅咒射线 | 咒术法师、猎手、步兵 |
| 14 dragged_to_hell | 拖入地狱 | 锁链看守、守护者、步兵 |
| 15 mental_collapse | 精神崩解 | 恐惧低语者、咒术法师、步兵 |
| 16 support_battery | 火力支援 | 战争号令者、猎手、守护者 |
| 17 split_formation | 撕裂阵型 | 腐疫喷吐者、暗影刺客×2 |
| 18 dark_company | 黑暗连队 | 守护者、锁链看守、咒术法师、战争号令者、猎手 |

新遭遇默认expanded_tactical_arena；顺序使用(7,2)、(6,3)、(5,2)、(7,1)、(6,1)，按敌人数取所需点，两图共用合法定义。小狗仍用地图出生点。**Rectangular Battlefield prerequisite missing**：pointy-top axial 9×7/13×9当前为有界平行四边形，尚无Spawn Slot / Role，后续矩形阶段需要迁移坐标配置。本阶段不改现有棋盘数学。

诊断新增精神字段stress_dealt、stress_received、panic_trigger_count、panic_ap_lost、mental_attacks_used、mental_intent_changes；生态字段hook_used、hook_hazard、hook_other_intent_changes、shackles_used、plague_spit_used、plague_multi_hit_count、aim_used、snipe_hit、snipe_blocked、snipe_out_of_range、snipe_target_lost、rooted_target_aimed及各新敌人意图变化。只计真实事件，不评价协同好坏。

测试入口：`tests/stage10bc_test_checks.gd`、精神核心补充`tests/mental_core_checks.gd`、完整十组运行器`../tools/verify_stage10bc.py`；结果`../reports/battle-stage10bc/verification.json`。详细数据与观察见 [STAGE 10BC REPORT](../reports/battle-stage10bc/STAGE_10BC_REPORT.md) / [ENEMY ECOLOGY OBSERVATION](../reports/battle-stage10bc/ENEMY_ECOLOGY_OBSERVATION.md)。压力仅在本战斗存在；Wave、Elite、Boss、Persistent Sanity、Trauma、Roguelike Run均未实现。以下数据说明为历史记录。

## Stage 10A 数据流历史记录（2026-10-02）

| 文件 | 职责 / 修改位置 |
| --- | --- |
| `encounters/encounter_data.gd` | encounter_id、display_name、battlefield_id、enemy_spawns、difficulty |
| `encounters/enemy_spawn_data.gd` | enemy_type、spawn_coordinate（axial）、optional_level |
| `encounters/data/*.tres` | 八种静态遭遇；修改敌人组合、出生点和默认地图 |
| `encounters/encounter_manager.gd` | 目录、校验、复用/补建敌人节点、配置职业；不存上一局状态 |
| `enemy/target_priority_rule.gd`、`enemy/priority_rules/*.tres` | 六种特征枚举及权重资源 |
| `enemy/target_priority_system.gd` | 特征计算、加权排序、确定性同分处理、原因与候选分数 |
| `enemy/enemy_data.gd`、`enemy/data/*.tres` | player_target_rules、ally_target_rules、healing_target_rules；各职业引用组合 |
| `enemy/ai/*.gd`、`enemy/enemy_ability_resolver.gd` | 保留技能顺序；合法性过滤后调用共用目标评分 |
| `scripts/enemy_intent.gd` | target_reason、candidate_scores 纯值明细；snapshot 深复制 |
| `scripts/battle_test.gd` | 读取遭遇、注册实际参战单位、统一重开/切图、显示意图与评分 |
| `ui/encounter_controls.gd`、`ui/target_debug_panel.gd` | 中文选择/加载/重开、列表、意图快照评分显示 |
| `scenes/combat_encounter_sandbox.tscn` | 继承普通入口，启用实验室标记与固定种子 |

数据流：Encounter → 校验地图及出生点 → 配置 EnemyData → 注册占用/先攻 → 合法行动候选 → 特征加权 → EnemyIntent 预览 → snapshot 锁定 → 原执行器。运行态从不写回遭遇资源。旧沙盒显式关闭 Encounter，继续由 Scenario 生成单位；未配置 Encounter 的旧场景仍支持地图 enemy_type。

| 遭遇资源 | 中文名 | 敌人组合 | difficulty |
| --- | --- | --- | --- |
| first_contact | 初次接触 | 步兵×2 | 1 |
| iron_wall | 钢铁壁垒 | 守护者×2、战争号令者 | 2 |
| assassin_hunt | 刺客狩猎 | 暗影刺客×2、咒术法师 | 2 |
| cursed_ground | 诅咒之地 | 咒术法师、战争号令者、步兵×2 | 2 |
| elite_patrol | 精英巡逻 | 守护者、暗影刺客、咒术法师 | 3 |
| dark_squad | 暗影小队 | 守护者、暗影刺客、咒术法师、战争号令者 | 3 |
| support_fortress | 支援堡垒 | 守护者、战争号令者×2 | 3 |
| execution_team | 处决小队 | 暗影刺客、咒术法师、战争号令者、守护者 | 4 |

八种配置默认 expanded_tactical_arena，按顺序使用 (7,2)、(6,3)、(5,2)、(7,1) 中所需数量的格子，两图均通过校验。敌人坐标不再取地图 default_spawns；小狗仍使用地图出生点。

`score = Σ(feature × weight)`。LOWEST_HP = 1 - hp/max_hp；HIGHEST_DAMAGE = 最大基础单次伤害（敌人包含技能伤害效果，不计临时增益）；HIGHEST_AP = 当前 AP；NO_GUARD、BACKLINE 分别为无护盾及 attack_range>1 的0/1值；NEAREST = -hex_distance。同分依次按 stable_order、axial坐标、节点名确定，无随机抽选。

| 职业 / 用途 | 权重 |
| --- | --- |
| 守护者保护 | 生命损失比例100 + 距离1；已护盾目标由技能合法性排除 |
| 守护者攻击、步兵 | 距离1 |
| 暗影刺客 | 生命损失比例100 + 无护盾10 + 后排1 + 距离1 |
| 咒术法师 | 行动点100 + 基础伤害1 |
| 战争号令者强化/跟随 | 基础伤害100 + 距离1；强化排除已有狂怒 |
| 战争号令者治疗 | 生命损失比例100 + 距离1 |

权重为加权求和，不是绝对分层排序。BACKLINE 当前用远程射程近似后排，当前对应小狗B。等级和难度仅保留定义字段，不增强敌人数值。角色属性继续在 `characters/data/`，敌人基础属性在 `enemy/data/`，技能参数在 `enemy/abilities/`；新增遭遇需加入 Manager.ENCOUNTERS 目录。

验收入口：`tests/stage10a_test_checks.gd` 与 `../tools/verify_stage10a.py`。共享图形测试的 hover_at 同步真实光标，防止窗口鼠标事件覆盖注入坐标；游戏输入逻辑不依赖此测试辅助函数。以下数据说明为历史记录。

## Stage 9 敌人数据流（2026-10-02）

| 文件/数据 | 职责 |
| --- | --- |
| `enemy/enemy_data.gd`、`enemy/data/*.tres` | enemy_id、名称、EnemyRole、标记、生命/速度/移动/展示射程、abilities、intent_priority；五份定义包含 Grunt |
| `enemy/enemy_ability_data.gd`、`enemy/abilities/*.tres` | ability_id、ability_name、cost、range、target_type、effects、cooldown、intent_type；另有 requires_los、半血条件和允许自身目标 |
| `enemy/enemy_catalog.gd` | 稳定职业 ID 到 EnemyData 的共享目录 |
| `enemy/ai/*.gd` | 四个 evaluate_intent 策略：守护、低生命追击、高 AP 减益、强化/治疗 |
| `enemy/enemy_ability_resolver.gd` | 统一技能候选检查、稳定排序、BFS 目的地、效果预览与锁定执行；实际效果调用 CombatEffectResolver |
| `scripts/enemy_unit.gd` | 每单位 enemy_data、ability_cooldowns、状态/生命、职业显示；死亡清空冷却和状态 |
| `scripts/enemy_intent.gd` | 保留 type/target_unit/target_hex/damage，增加 ability/preview_effect；snapshot 深复制技能与预览，单位目标保持引用 |
| `battlefields/battlefield_data.gd` | enemy_type 字典：已有敌人节点名 → 职业 ID，例如 EnemyA → guardian；空字典保留节点 enemy_data，未配置资源的单位沿用步兵属性 |
| `scenes/battle_test.tscn` | EnemyA/B/C/D 的 enemy_data 分别绑定 guardian/assassin/hex_mage/war_caller；F6 和切图重建共用这一编组 |
| `battlefields/data/compact_test_arena.tres`、`expanded_tactical_arena.tres` | default_spawns 保存普通入口两个小狗、四个敌人的合法出生点；地形与木箱配置保留 |
| `sandbox/scenarios/enemy_archetype_lab.tres` | 战局10扩展地图、六单位出生点、四敌职业、种子/手牌配置 |
| `combat/combat_effect_data.gd` | status_duration=1、timed_guard=false、ignore_units=false；默认值保留旧效果行为 |
| `combat/status_state.gd` | 单位独立到期计数，enraged 通用状态；支持计时护盾 |
| `combat/combat_effect_resolver.gd` | 直接伤害：基础 + 狂怒 → 虚弱 → 易伤 → 掩体 → 护盾；环境伤害独立 |
| `scripts/hex_grid.gd` | BFS 可选 ignore_units，仅允许经过单位，返回终点仍排除占用格；默认普通 BFS 不变 |
| `sandbox/combat_diagnostics.gd` | enemy_abilities、狂怒触发、带技能名的意图事件；不把 UI 文本用作战斗逻辑 |

所有敌人每回合执行一个行动，cost=1。护卫同伴、暗影步、束缚咒、激怒战歌 cooldown=2，其余0。冷却只在该敌人自身回合开始减1；等待意图预览考虑这次将发生的递减，不提前修改计数。失败的锁定行动仍结束本次回合，不替换技能、不设置新冷却。

背刺要求目标 hp*2<max_hp；未满足时相邻普攻2伤害。暗影步使用统一 MOVE_SELF 效果，ignore_units=true，distance=3，继续受定身、木箱、地形与落点尖刺约束。战争号令者按最大技能基础伤害选择最危险友军，平手按稳定单位顺序；不会重复施加仍存在的同类纯状态。

持续时间按受益/受害者自己的回合计算。自身回合中施加仍不计当前回合，与旧状态规则一致；重复施加采用本次效果的到期时间，护盾已存在时不重复覆盖。配置时长与文本提示共用同一 entries 到期数据。

普通入口出生点：

| 节点 | 职业 | 扩展地图 (q,r) | 紧凑地图 (q,r) |
| --- | --- | --- | --- |
| DogA | 小狗 A | (3,3) | (2,2) |
| DogB | 小狗 B | (3,5) | (2,3) |
| EnemyA | 守护者 | (7,2) | (6,2) |
| EnemyB | 暗影刺客 | (6,3) | (5,2) |
| EnemyC | 咒术法师 | (5,2) | (6,3) |
| EnemyD | 战争号令者 | (7,1) | (7,3) |

沙盒战局资源独立定义编组和出生点；战局10的显式地图覆盖不受普通入口出生点调整影响。旧机制测试通过 use_legacy_enemy_fixture 在挂入场景树前移除 EnemyD、清空前三个敌人的 enemy_data，保留三步兵夹具；普通入口专项直接运行真实四职业场景。

验收入口：`tests/stage9_test_checks.gd`、`../tools/verify_stage9.py`。运行器支持 `--report-dir`；职业初版记录位于 `../reports/battle-stage9/`，普通入口调整记录位于 `../reports/battle-stage9-entry/`。

## Stage 8B 数据流（2026-10-02）

| 数据/入口 | 职责与修改位置 |
| --- | --- |
| `battlefields/battlefield_manager.gd` | 共享 MAPS、复制地图/合并覆盖、验证出生点/物件、旧战斗 shutdown 与整实例替换 |
| `scripts/battle_test.gd` | 普通地图选择、LOS 目标检查、范围预览/执行、当前意图威胁刷新；debug_fixed_seed 固定测试种子 |
| `sandbox/sandbox_scenario.gd` | default_battlefield_id、supported_battlefields、battlefield_setups、debug_skills |
| `sandbox/scenarios/tactical_geometry.tres` | 战局 9 两图出生点、墙/掩体/木箱覆盖、调试技能、种子和起手牌 |
| `scripts/hex_grid.gd` | get_hex_line / blocks_los / has_los / los_result、set_terrain、is_cover；BFS/occupancy 继续独立 |
| `cards/card_data.gd` / `skills/skill_data.gd` | requires_los；SkillData 新增 SELF / DIRECTION 和 target_pattern |
| `combat/target_pattern.gd` | Kind.SINGLE / RADIUS / LINE、radius / length、有效格查询 |
| `skills/data/*_test.tres` | 地面猛击与直线试攻：A 专属、仅沙盒调试列表可用；费用/伤害/Pattern 在资源内配置 |
| `terrain/data/cover.tres` | 可通行掩体定义；is_cover=true，不阻挡视线 |
| `combat/combat_effect_resolver.gd` | damage_preview 与实际伤害共享掩体计算；返回 cover 实际扣减量 |
| `sandbox/combat_diagnostics.gd` | cover_reductions / aoe_hits 独立计数，切图随新统计实例清空 |
| `tests/stage8b_test_checks.gd`、`../tools/verify_stage8b.py` | 专项行为测试与七组无界面/图形回归；输出到独立 Stage 8B 报告目录 |

LOS 仅检查源与目标之间的中间格，cube 舍入采用稳定方向和微小偏移，正反查询结果一致。直线 Pattern 则从源相邻格开始采样，并在首个阻挡格之前结束。半径 Pattern 包含中心及距离范围内的棋盘格，不因中间墙截断；当前范围技能仅收集敌方存活单位，不伤友军或木箱。

地图原资源不保存运行时数据；深复制后才合并战局覆盖。普通场景在自身回调中延迟销毁旧节点，沙盒由外部控制器立即销毁；两者均先撤销挂起的回合回调。固定种子下先攻/洗牌使用独立生成器；DeckManager 明确设置的非负 shuffle_seed 优先于普通场景自动同步。

掩体修正以源和目标的实际 hex_distance 判断。DIRECT：虚弱 → 易伤 → 掩体 → 防护；每一步不低于 0，DIRECT 即使归零仍消费防护。ENVIRONMENTAL 的 cover/weak/vulnerable/guard 均为 0，保持尖刺伤害规则。

## Stage 8A 数据流（2026-10-01）

| 文件/数据 | 职责 |
| --- | --- |
| `battlefields/battlefield_data.gd` | 静态 ID、名称、宽高、地形配置、物件坐标、默认出生点；坐标从 (0,0) 开始 |
| `battlefields/data/*_arena.tres` | 紧凑 9×7、扩展 13×9 地图资源 |
| `terrain/terrain_data.gd`、`terrain/data/*.tres` | 地板/墙/尖刺定义，walkable、blocks_los、hazard_damage、visual_type |
| `battlefields/battlefield_object_data.gd`、`data/crate.tres` | 木箱静态定义：HP4，阻挡移动，可破坏 |
| `battlefields/battlefield_object.gd` | 单场运行时 HP、坐标、绘制、destroyed 信号；无状态、AP、意图或先攻 |
| `HexGrid.cells` / `HexGrid.objects` | 格子与单位 occupancy / 独立物件索引；is_blocked 统一供 BFS、推拉使用 |
| `CombatEffectResolver.DamageKind` | DIRECT 沿用状态修正；ENVIRONMENTAL 固定伤害且不消耗防护 |
| `CombatEffectResolver.resolve_landing` | 成功移动后仅结算最终格；后续效果再次检查存活 |
| `sandbox/scenarios/terrain_foundation.tres` | 调试出生点、紧凑图覆盖、战局 8 手牌与牌库 |
| `cards/data/leash_test.tres` | 牵引：1 AP、射程3、同轴拉近1；仅战局8使用 |
| `CombatDiagnostics.terrain_metrics` | 危险触发、环境伤害双方、推/拉入危险、危险死亡、箱子摧毁、相关意图变化 |
| `CombatDiagnostics.battlefield_id / battlefield_switch_count` | 当前地图及会话累计切图次数；其他统计重启清空 |

先攻随机数与牌库随机数继续独立。地图资源不保存单位实例、运行时 HP、occupancy 或 Intent。blocks_los 仅保存定义，本阶段不参与攻击判定。


## 第七阶段数据与交付（2026-09-29）

CharacterData统一两入口角色定义；SkillData保存费用/冷却/范围/目标类型/effects。单位独享skill_cooldowns与StatusState.entries，不修改共享资源。CombatEffectData定义七种效果及轻量条件加成；Resolver统一结算，不操作UI。状态按own_turns_started及expires_after推进。

CardData旧card_type/damage/heal_amount迁移到有序effects，新增allowed_character_id和free_target_status；实体牌和DeckManager流程保留。EnemyIntent.base_damage用于执行，damage用于预计显示，防止重复状态修正。Diagnostics增加技能分类、状态施加/刷新/实际触发、强制位移、配合、救援意图变化及A/B相对顺序；只保存值和ID。

参数位置：角色max_hp/max_ap/speed/move_range/attack_damage/attack_range在characters/data；技能ap_cost/cooldown/range/effects在skills/data；卡牌费用、角色限制及效果在cards/data；位置/初始HP/AP/statuses/起手/种子/障碍在sandbox/scenarios。普通入口位置及牌库在scenes/battle_test.tscn。通用修改后同时检查两个入口与七战局。

```text
DogDungeon/
├─ dog-dungeon/
│  ├─ characters/、skills/、combat/：角色、技能、效果与状态源码/资源
│  ├─ cards/、scripts/、ui/：共享牌库、战斗逻辑及中文界面
│  ├─ scenes/、sandbox/：入口与七个战局、诊断
│  ├─ tests/：五套Godot测试
│  └─ PROJECT_BRIEF.md、PAGE_MAP.md、DATA_MAP.md、CHANGELOG.md
├─ reports/battle-stage7/：最终报告、核验JSON、实际截图与日志
└─ backups/before-stage7-20260929/：修改前57个文件
```

.gd为源码；.tres/.tscn/project.godot为配置；.gd.uid为引擎资源身份文件，应随源码提交。.godot为可重建缓存，本次无导出构建包。源码、资源、文档和最终报告证据可提交；备份、缓存、initial-load.log不建议提交。原project.godot、main.tscn、player.gd与备份字节一致。全部新改文件见测试报告。

## 历史数据记录

以下旧字段说明为阶段历史，当前数据结构以文档顶部 Stage 12C 为准。

## 2026-09-29 入口统一交付目录

```text
DogDungeon/
├─ dog-dungeon/
│  ├─ scenes/battle_test.tscn：修改，显式设置与沙盒一致的 A/B 属性
│  ├─ scripts/battle_test.gd：修改，现有预览区显示实时属性对比
│  ├─ tests/battle_test_checks.gd：修改，实际移动/攻击差异与 UI 验收
│  ├─ tests/card_test_checks.gd：修改，对应新 HP/伤害的效果断言
│  ├─ tests/initiative_test_checks.gd：修改，真实速度、平局排序与治疗断言
│  ├─ tests/sandbox_test_checks.gd：修改，普通入口与五战局逐角色一致性检查
│  └─ PROJECT_BRIEF.md、PAGE_MAP.md、DATA_MAP.md、CHANGELOG.md：同步入口约定
├─ reports/entry-unification-20260929/：最终报告、核验 JSON、实际截图及日志
└─ backups/before-entry-unification-20260929/：10 个修改前文件
```

本次没有新增游戏源码、资源或插件；.gd 为源码，.tscn 为场景配置。原 project.godot、main.tscn、卡牌定义和沙盒战局配置未修改，无新增构建产物。最新验收以 entry-unification-20260929 为准；原 battle-stage6 报告作为历史事实保留。源码、文档和最终验收结果可提交；备份与 .godot 缓存不建议提交。

2026-09-29 最终文件复核：下列 COMBAT_TEST_REPORT.md 与 verification.json 已生成。验证清单包含 8 个测试结果、11 份最终日志、29 张截图索引、14 个新增工程文件，以及原配置/主场景的 SHA-256 校验。

## 第六阶段交付目录说明

```text
DogDungeon/
├─ dog-dungeon/
│  ├─ scenes/combat_sandbox.tscn：新增沙盒入口
│  ├─ sandbox/
│  │  ├─ combat_sandbox.gd：新建配置加载、中文工具栏、重开、独立模拟
│  │  ├─ sandbox_scenario.gd：新建 Resource 配置结构
│  │  ├─ combat_diagnostics.gd：新建安全值数据统计、摘要和事件日志
│  │  └─ scenarios/：新增五份 .tres 固定战局
│  ├─ scripts/battle_test.gd：修改，可选初始化/事件信号、查看属性、卸载与终局保护
│  ├─ cards/deck_manager.gd：修改，调试起手和抽牌顺序的原实例重排接口
│  ├─ tests/
│  │  ├─ sandbox_test_checks.gd：新增五场景、角色、统计、重开压力检查
│  │  ├─ card_test_checks.gd：修改，延长图形检查的测试计时窗口
│  │  └─ initiative_test_checks.gd：修改，同上及过期 Timer 等待核验
│  └─ PROJECT_BRIEF.md、PAGE_MAP.md、DATA_MAP.md、CHANGELOG.md：同步当前阶段
├─ reports/battle-stage6/
│  ├─ COMBAT_TEST_REPORT.md：最终事实报告、数据表、测试口径和参数入口
│  ├─ sandbox/：最终测试 JSON、观察原始 JSON、12 张中文视口截图
│  ├─ battle/、card/、initiative/：原功能回归 JSON 与截图
│  ├─ *-headless.log、*-visual.log：最终运行日志
│  ├─ scene-smoke.log、import-recovery.log：入口与资源导入验收
│  ├─ verification.json：测试汇总、引用、UTF-8、原文件校验与修改清单
│  └─ initial-load.log：首次子视口错误诊断，仅作中间记录
└─ backups/before-stage6-20260924/：15 个修改前文件备份
```

第六阶段初次交付新增四个 GDScript 及其 .gd.uid、五份 Resource 与一个场景。当时 battle_test.tscn 未修改；2026-09-29 已统一其中角色属性，详见上方新交付清单。单位脚本、HexGrid/HexCell、InitiativeEntry、CardData/实体牌、五张卡定义、主场景及 project.godot 未因本次统一而修改。

沙盒 → 验证 Resource → 战斗入树前配置地图/单位/牌库 → 可选初始状态 → 原 Round/Turn 流程。CombatDiagnostics 仅订阅 combat_event，不负责执行战斗；普通 BattleTest 没有订阅者也能运行。卡牌定义与实体牌保持分离；起手重排先验证实际张数，再原子应用，不破坏牌库完整性。

统计仅保存 String/数字/字典/数组/值坐标，JSON 中坐标为 Godot 的文本表示。Node/CardInstance 不进入统计快照。Damage 按实际 HP 差统计，Intent 以语义字段比较。重开后旧统计重置，当前窗口只显示当前战斗；跨局数据文件为测试脚本生成的本地验收资料，不是存档系统。

可提交源码、.gd.uid、.tres、.tscn、四份文档、最终报告和 JSON/截图/最终日志。备份、.godot 缓存和 initial-load.log 不建议提交。素材为 Godot 原生绘制；截图来源为实际游戏视口；日志来源为 Godot CLI。当前完整用途和参数表见 PROJECT_BRIEF.md 与 COMBAT_TEST_REPORT.md。

## 第五阶段交付目录说明

以下为本次当前交付；下方中文化/第四阶段目录保留为历史记录。

```text
DogDungeon/
├─ dog-dungeon/
│  ├─ project.godot、main.tscn、player.gd：原配置和图标测试，未修改
│  ├─ scenes/battle_test.tscn：速度覆盖、中文队列栏与布局
│  ├─ scripts/
│  │  ├─ battle_test.gd：统一轮次/队列、权限、意图和 UI
│  │  ├─ initiative_entry.gd：新增，本轮排序与完成数据
│  │  ├─ test_unit.gd、enemy_unit.gd：速度、稳定编号、当前行动圈
│  │  └─ enemy_intent.gd：明确独立快照注释
│  ├─ ui/hand_ui.gd：只接受当前小狗回合权限
│  ├─ tests/
│  │  ├─ battle_test_checks.gd：迁移单位回合、完整战斗回归
│  │  ├─ card_test_checks.gd：迁移共享手牌与单位回合验收
│  │  └─ initiative_test_checks.gd：新增，先攻/快照/死亡/字体检查
│  └─ PROJECT_BRIEF.md、PAGE_MAP.md、DATA_MAP.md、CHANGELOG.md：同步当前规则
├─ reports/battle-stage5/
│  ├─ battle/、cards/、initiative/：最终 JSON 和实际视口 PNG
│  ├─ *-visual.log、*-headless.log：已保存的运行日志
│  ├─ scene-smoke.log、import-recovery.log：入口与导入检查
│  ├─ verification.json：最终测试、引用、UTF-8、哈希与文件清单
│  └─ initial-load.log：首次加载诊断，中间产物
└─ backups/before-stage5-20260924/：修改前备份，仅供回退
```

当前新增两个 GDScript 源文件及 Godot 自动生成的 .gd.uid 标识；现有文件修改清单以 verification.json 为准。HexGrid/HexCell、CardData/CardInstance/DeckManager、卡牌资源及插件未改。没有新增美术、网络逻辑、安装包或导出游戏。

InitiativeEntry 保存 unit/speed/hidden_roll/initiative_score/stable_order/completed。current_acting_unit 是权限来源，selected_unit 只管理交互。current_enemy_action_snapshot 只保存当前敌人的副本，其他 enemy.intent 是动态预览。reserved_hexes 不写 occupancy。DeckManager 仍唯一，只在 ROUND_START 补牌，先攻 RNG 与抽牌 RNG 独立。

RoundStart → 投骰排序 → 补牌 → 当前单位 → 结算/刷新意图 → 受保护推进 → 下一单位；队列耗尽才下一轮。死亡条目不删除，终局使 Timer/deferred 序号失效。

源码 .gd、场景 .tscn、资源 .tres、.gd.uid、测试、四份文档及最终 JSON/PNG/日志可提交。备份、.godot 缓存、首次诊断日志不建议提交。素材来自原生绘制，截图与日志来自 Godot 实际运行，无外部素材目录。

## 中文显示修订交付目录

工作区根目录下：
~~~text
dog-dungeon/
├─ cards/data/strike.tres、dash.tres、tactical_step.tres、shove.tres、first_aid.tres
│  └─ 修改：中文名称与说明；内部 ID/效果数值不变
├─ ui/card_ui.gd、hand_ui.gd：中文摘要、费用、状态和牌堆计数
├─ scripts/battle_test.gd：中文状态栏、反馈及预览
├─ scripts/test_unit.gd、enemy_unit.gd：中文默认显示名
├─ scenes/battle_test.tscn：中文静态文案、局部系统字体 Theme、换行修正
├─ tests/battle_test_checks.gd、card_test_checks.gd：同步显示断言与报告目录参数
└─ PROJECT_BRIEF.md、PAGE_MAP.md、DATA_MAP.md、CHANGELOG.md：同步记录
reports/chinese-ui/
├─ card/、battle/：最终验收 JSON 与 17 张游戏视口截图
├─ 09-tooltip.png：中文完整说明截图
├─ font-check.json：399 个汉字检查项，无缺字
├─ card.log、battle.log、font-check.log：实际运行日志
├─ verification.json：日志、UTF-8、测试与改动清单汇总
└─ preview.gd：一次性字体/Tooltip 检查脚本，中间辅助文件
backups/before-chinese-ui-20260923/：修改前 17 个文件，已核对备份
~~~

源码、场景、卡牌资源、文档和最终验收 JSON/PNG/日志可提交。备份、缓存和一次性 preview.gd 不作为游戏源码提交。没有新增外部素材或字体文件；字体来自当前系统。project.godot 与原主场景未修改。

## 第四阶段交付目录说明

工作区根目录为本工程目录，`res://` 指向本目录。

~~~text
DogDungeon/
├─ dog-dungeon/
│  ├─ project.godot                 原工程配置，未修改
│  ├─ main.tscn、player.gd           原测试，未修改
│  ├─ scenes/battle_test.tscn        修改：DeckManager、HandUI、预览位置
│  ├─ cards/
│  │  ├─ card_data.gd               新增：Resource 定义及目标/效果枚举
│  │  ├─ card_instance.gd           新增：实体牌唯一编号与定义引用
│  │  ├─ deck_manager.gd            新增：牌堆、抽弃、洗牌与完整性检查
│  │  └─ data/
│  │     ├─ strike.tres             新增：伤害卡
│  │     ├─ dash.tres               新增：三步移动卡
│  │     ├─ tactical_step.tres      新增：零费移动卡
│  │     ├─ shove.tres              新增：推动卡
│  │     └─ first_aid.tres          新增：治疗卡
│  ├─ ui/
│  │  ├─ card_ui.gd                 新增：卡面摘要、状态、Tooltip
│  │  └─ hand_ui.gd                 新增：手牌按钮与牌堆计数
│  ├─ scripts/
│  │  ├─ battle_test.gd             修改：卡牌输入/验证/结算/回合清理
│  │  ├─ test_unit.gd               修改：有上限的治疗接口
│  │  ├─ hex_grid.gd                修改：卡牌目标显示接口，BFS 保留
│  │  ├─ hex_cell.gd                修改：独立卡牌高亮状态
│  │  └─ enemy_unit.gd、enemy_intent.gd  本阶段未修改
│  ├─ tests/
│  │  ├─ battle_test_checks.gd      修改：报告输出目录参数、测试洗牌种子；原验收保留
│  │  └─ card_test_checks.gd        新增：卡牌行为与输入/截图回归
│  ├─ PROJECT_BRIEF.md              修改：机制、参数、扩展方法与验收
│  ├─ PAGE_MAP.md                   修改：场景结构、交互与截图来源
│  ├─ DATA_MAP.md                   修改：交付文件和数据流
│  └─ CHANGELOG.md                  修改：真实修订记录
├─ reports/battle-stage4/
│  ├─ cards/                       卡牌 JSON 结果和八张最终截图
│  ├─ regression/                  原战斗 JSON 结果和九张最终截图
│  ├─ cards-headless.log、cards-visual.log        最终卡牌日志
│  ├─ regression-headless.log、regression-visual.log  最终原战斗日志
│  ├─ scene-smoke.log              普通入口直接启动结果
│  ├─ import-recovery.log          隔离插件的编辑器资源导入结果
│  ├─ import.log、import-final.log  初期/现有插件错误诊断，中间产物
│  ├─ unchanged-files.json         原配置/主场景/脚本哈希核对
│  └─ verification.json            最终测试、日志、引用和改动清单汇总
└─ backups/before-stage4-20260923/
   └─ 13 个原版本文件               编辑前备份并逐一验证哈希
~~~

新增六个 .gd、五个 .tres，以及 Godot 生成的六个 .gd.uid 资源标识。修改十个现有文件：场景、四个业务脚本、原回归测试、四份文档。没有新增安装包或外部美术。插件及其配置未修改。

### 数据职责

- CardData：共享只读定义；CardInstance：这一张实体牌。牌堆保存实例，不通过卡名判断效果。
- DeckManager：唯一团队牌堆所有者；starting_deck 是定义列表，重复引用表示多张同类牌。牌数由初始化列表决定，默认十张。
- BattleController：只调用牌堆接口，保存 selected_card 和 card_targets；费用取 CardData，行动者取 selected_unit。
- Unit：HP/AP 与坐标。heal()/take_damage() 负责生命范围；控制器负责结算后刷新。
- HexGrid：地形 walkable 与实际 occupancy 分离，卡牌移动复用原 BFS/移动接口。
- HexCell：card_target/hover/普通范围/威胁只是视觉状态，不是合法性依据。
- HandUI/CardUI：只展示数据并发送选牌信号；计数、文本、颜色不决定规则。

结算流：验证回合/手牌/存活行动者/费用 → 计算目标 → 再验证 → 扣 AP → 结算效果/占用/死亡 → 弃牌 → 清卡牌状态 → 胜负检查 → Intent/预留/行动高亮/UI。
回合流：取消卡牌 → 最终 Preview → Snapshot → 敌人依次执行 → 新回合清选择/恢复 AP/补手牌 → 新 Preview。

### 提交与产物

源码 .gd、场景 .tscn、资源 .tres、配套 .gd.uid、测试与四份文档可提交。reports/battle-stage4/cards 与 regression 内 JSON、PNG 以及四份最终测试日志为最终采用的验收资料，可随工程提交。截图来源是实际 Godot 视口，素材来源为原生绘制，无外部素材目录。

备份、.godot/ 缓存、初期诊断 import.log/import-final.log 不作为最终功能验收提交；保留供排查。scene-smoke/import-recovery/unchanged-files 为辅助检查。配置 project.godot、main.tscn、player.gd 经哈希核对未变。没有导出的游戏可执行安装包。

| 文件或位置 | 类型 | 用途 |
| --- | --- | --- |
| `project.godot` | 工程配置 | 主场景、渲染及插件启用设置 |
| `main.tscn` | 场景源码 | 节点、纹理及脚本引用 |
| `player.gd` | 脚本源码 | WASD 移动逻辑 |
| `addons/funplay_mcp/` | 插件源码 | 编辑器内的 HTTP MCP 服务与工具实现 |
| `../.codex/config.toml` | 本机项目配置 | MCP 服务地址与动态认证助手命令，不含凭据值 |
| `FUNPLAY_MCP_TOKEN` | 进程环境变量 | MCP 认证，值不进入项目文件 |
| `../tools/godot-mcp/auth-headers.mjs` | 认证助手源码 | 优先使用环境变量，否则读取本机插件令牌；认证头仅经进程管道提供给 Codex |
| `../tools/godot-mcp/verify.mjs` | 验证脚本 | MCP 协议及运行／停止检查 |
| `../tools/godot-mcp/verify-codex.mjs` | 验证脚本 | 经 Codex app-server 的原生 MCP 客户端调用工具 |
| `../reports/godot-mcp-verification.json` | 验证产物 | 检查结果，不包含认证信息 |
| `../reports/godot-codex-verification.json` | 验证产物 | Codex 原生 MCP 客户端验收结果 |
| `.godot/` | Godot 自动生成缓存 | 导入资源与编辑器中间数据，不建议提交 |

数据流：Codex → 本机 HTTP MCP → Funplay 编辑器插件 → Godot 编辑器。

认证流：本机插件用户配置 → 认证助手内存中的环境变量 → Codex HTTP 认证。不会创建包含令牌的新文件或修改系统环境变量。

插件原有用户配置为 `user://funplay_mcp_settings.cfg`，包含凭据，不应复制到仓库或提交。日志与报告只记录诊断结果，不记录令牌、Cookie 或认证头。

两份验证报告均已生成且 `passed=true`，分别记录直接 MCP 协议调用与 Codex 原生客户端调用。诊断与验收来源为本机实际 MCP 响应；没有截图或新增素材。接口结构核对使用本机 Codex 生成的临时 JSON Schema，位于 Windows 临时目录 `dogdungeon-mcp-schema-20260922/`，属于不建议提交的中间产物。

`../backups/before-mcp-auth-20260922/` 保存本轮修改前的四份说明文档、无凭据配置和插件请求处理器。备份用于回退，不作为最终交付稿。

## Stage12D — NORMAL Recruitment 与四犬队伍

新增 RecruitCandidateData、RecruitBuildGenerator、RunRecruitmentModel、RouteProfile、PlayerSpawnResolver。RunState 保留成员历史与活动 ID；Member 包含正式五属性快照、来源、招募时机和参战次数。RECRUIT_OFFER 使用独立种子域；候选缓存与导出为纯数据。BattleSetup 接受 1～4 名存活成员。

验收：19 套双模式共 38 次通过；Headless 294,321 项、Graphic 294,857 项；最终 ERROR/WARNING、孤儿、重复信号与释放后访问诊断均为零。每种模式实测 1000 招募种子、100 路线种子、100 招募进入/完成、150 三/四犬战斗创建/释放、200 Debug Clear、50 重开。

报告与完整文件清单见 `../reports/stage12d/STAGE_12D_REPORT.md`、`FILE_MANIFEST.md`。38 类真实截图见 `SCREENSHOT_INDEX.md`。Natural Play 样本尚未获得；本阶段结束，未开发 Stage12E。

<!-- STAGE16C-STATUS -->
## Stage16C 属性系数伤害体系（2026-10-30）

状态：COMPLETE。cards/skills的20个正式玩家伤害效果使用显式damage_formulas，说明按配置生成；原Resource身份、消耗、敌人AI、永久个体出生数据及生存规则保持。Run格式6固定profile，旧格式1至5保留冻结规则1，新Run规则2；Battle格式1/2不变，恢复不重放伤害。

本阶段新运行的修改前原26套Headless 421043项通过；正式原26套Headless 通过（421043项）、Graphic 通过（422045项），永久个体Headless 通过（5818项）、Graphic 通过（5864项）。伤害专项H/G各668项，UI H 28项/G 32项；两种分辨率8张截图人工核对通过。本阶段验收完成；停止开发，等待用户检查。可以规划Stage16D，但未启动。

28个既有运行/测试文件变更、3个新增，610项冻结；完整报告在工程外reports/stage16c。Stage16B长帧、内存归因及跨版本非公式字段兼容风险仍保留，未实施异步保存。

<!-- STAGE16D-STATUS -->
## Stage16D 战场布局体系（2026-10-30）

状态：VALIDATING。原四图保持，新增12张Resource、六原型各两张，16个现行地图ID；独立地图Seed、祖先/跨章重复规避及实际部署校验接入正式Battle。新Battle3固定布局，旧Battle1/2保持冻结边界；Run6、Campaign1、Stage16C profile及永久个体规则不变。格线按适配scale保持可见，未新增玩家缩放/拖动。正式回归与性能结果见reports/stage16d；未启动Stage16E。

## Stage16D 二十图与机关扩展

本轮新增20张异形地图与传送、踏板开桥、周期尖刺，现行36个ID。新布局2、地图快照2、生成域V2和Battle4保存机关状态；旧Battle1/2/3兼容。定向无界面及20图Graphic运行通过；按最新要求未重跑完整回归、多轮性能或全分辨率验收。详情见reports/stage16d/expansion/EXPANSION_REPORT.md。

## Stage16D-B Battlefield Lab 2.0（2026-10-31）

独立实验室新增20张指定主题地图、20份机关定义、固定序列预警和动态效果，支持预览、演示、布阵、预设及真实Battle。组队页“战场实验室”打开隔离窗口；也可F6运行scenes/battlefield_lab_v2.tscn。新图未接入Campaign，无正式存档或Meta记录。20图Headless/Graphic矩阵、十次机关序列、三次重载及连续测试Battle通过；完整历史26套未重跑。交付见reports/battlefield_lab_v2/STAGE16D_B_FINAL_REPORT.md。

<!-- STAGE16D-C-STATUS -->
## Stage16D-C 三张重做样板（2026-11-04）

状态：COMPLETE。三张独立样板为潮汐群岛、断钟回廊和绞盘矿井；采用稳定岛屿与动态连接、三层旋转接驳与制动控制、三层升降运载与合法坠落三种路线。通过“样板地图验证”独立入口查看；新样板不加入Campaign，所有战斗保持临时非Run上下文。共用最小高差规则仅受prototype_layered上下文启用，旧实验地图保留。功能、规则、图形、旧实验室及伤害回归的实际结果和局限见reports/stage16d_c/STAGE16D_C_FINAL_REPORT.md。 当前源码已采用。


<!-- STAGE16D-D -->
## Stage16D-D 剩余17张战场重设计（2026-11-05）

状态：GRAPHIC_RECHECK_PENDING。17张独立rework地图与原三样板共用现有验证入口，新增9特殊目标/8歼灭地图；地图机关、运输、救援、护送、光路及局部AI保持临时非Run上下文。当前候选已通过17图51场受控真实Battle与全量无界面回归并采用；截图、窗口点击与像素可读性检查尚未执行。旧三图与原20图Resource、Campaign、基础数值和保存源保持原字节。详细记录：reports/stage16d_d/STAGE16D_D_FINAL_REPORT.md。


<!-- STAGE16E-DELIVERY -->
## Stage16E 敌人生态实验内容（2026-11-05）

状态：IMPLEMENTED_SANDBOX_GRAPHIC_CHECKED_PENDING_ACCEPTANCE。新增40种敌人（8类各5）、14协同、23实验遭遇；49种名册、集中数值、严格恢复与独立Enemy Sandbox。2026-11-05交付版无窗口13205项通过，含120逐种Seed场、800地图兼容、207合法自动玩家与连续20战。组队页“敌人生态实验室”或F6 scenes/enemy_sandbox.tscn。正式Campaign池／Run投放、永久个体／犬舍及玩家卡牌数值保持。2026-11-12复测潮汐群岛e03四人战斗，调整实验室配置与HUD，修复重置旧日志，现行版本专项14项通过。其余视觉验收、自然游玩与最终人工验收待完成，Stage16D-D独立图形复核待完成。补测记录：../reports/stage16e/SANDBOX_GRAPHIC_RECHECK.md。最终报告：../reports/stage16e/STAGE16E_FINAL_REPORT.md。

性能补充：固定旧编组20场与新高压编组40场预热后对象／资源数恒定；混合20战的内存增长未全部归因，不认证长期零泄漏。详见../reports/stage16e/MEMORY_RECHECK.md。

## Stage16F-A 数据核对（2026-11-12）

本轮 899 项源码、资源、配置及原测试的指纹为 `54ec3e10ca043a31e4fc61cb071d00d1e3f3c94d829b95c51e4f004b6d4f6593`。`enemy/ecology/roster.json` 与 `encounters.json` 是实验数据，正式候选由 `run/chapter_config.gd` 及路线生成器选择。现行快照支持正式地图、Boss、生态敌人及部分临时物件，重做网络、排程和目标的完整恢复留待接入阶段。测试读取隔离副本与生成存档。 [源码审计](../reports/stage16f_a/STAGE16F_SOURCE_AUDIT.json) · [地图与遭遇证据](../reports/stage16f_a/evidence/catalog-baseline.json)

## Stage16F-B 整合战役存档（2026-11-18）

`user://content_integration_v1/` 按代保存测试犬舍、Run、共享牌库、地图 ID、遭遇 ID、Seed、战斗快照和机关进度。每代使用独立校验值，回读验证后提交。战斗内沿用玩家稳定回合条件，地图附加校验目标状态和定义指纹，使用稳定单位名恢复携带者与机关操作记录。正式战役继续读取自身存档。 [实现报告](../reports/stage16f_b/STAGE16F_B_IMPLEMENTATION_REPORT.md)

## Stage16F-C 独立冒险数据（2026-11-19）

`content_integration/adventure_routes.gd` 配置章节地图和遭遇池，`adventure_events.gd` 提供标准三章和隐藏区事件，`adventure_economy.gd` 配置口粮、各章战斗预算、营地及商品。活动档和永久犬舍位于 `user://content_integration_v1/adventure/run/` 与 `user://content_integration_v1/adventure/kennel-meta.json`。存档保留已生成的路线、候选、消费凭证、成员结算、Boss 和隐藏状态。重做战斗附带地图快照。 [实现报告](../reports/stage16f_c/STAGE16F_C_IMPLEMENTATION_REPORT.md)
