# DogDungeon 开发会话交接

> **Stage16E最新补记（2026-11-12）** 40种新敌人、14种协同、23组实验遭遇已交付。11月5日交付版无窗口13205项通过。用户已授权图形复测，潮汐群岛e03四人战斗的HUD、鼠标移动、敌人单步和重置已验证，现行版本无窗口专项14项通过。完整视觉验收、自然游玩和最终人工验收待完成。详见工作区的 `reports/stage16e/STAGE16E_FINAL_REPORT.md` 与 `SANDBOX_GRAPHIC_RECHECK.md`。下文为开发前的历史交接，已确认设计继续生效。


核查日期：2026-11-05（Asia/Shanghai）。范围：历史记录、正式工程、最终报告与采用指纹的只读核查；仅新增交接文档。

## 阅读顺序与证据约定

| 文档 | 用途 |
|---|---|
| [架构与源码索引](docs/codex_handoff/ARCHITECTURE_AND_SOURCE_INDEX.md) | 系统职责、依赖、真实入口、数值与保存边界 |
| [设计决策](docs/codex_handoff/DESIGN_DECISIONS.md) | 已确认规则、历史替代关系、不可擅改的边界 |
| [阶段历史](docs/codex_handoff/STAGE_HISTORY.md) | Stage1至16D-D实际成果、测试与验收状态 |
| [问题与证据](docs/codex_handoff/ISSUES_AND_EVIDENCE.md) | 性能、平衡、视觉、存档风险与证据适用范围 |
| [Stage16E任务](docs/codex_handoff/STAGE16E_PLAN.md) | 40种新敌人、协同、难度曲线和实验室的完整待开发要求 |

本交接区分五类信息：**已确认决定、实际实现、测试结果、待用户验收、建议**。`COMPLETE`表示对应历史交付范围完成；`TESTED`仅表示所列测试通过；`PARTIAL`表示存在未完成目标；`PENDING_ACCEPTANCE`表示用户体验验收未完成；`PLANNED`表示尚未实施；`BLOCKED`仅在确有阻塞时使用。

历史来源包括原始“搭建六边形战棋测试场景”会话（`01a0c9c8-cf71-70c3-be78-a4ab94080661`，已通过read_thread读取）、当前会话提供的阶段任务及用户纠正、现有阶段报告、正式源码。没有恢复每份历史附件的逐字内容；缺少证据的决定不补造。旧报告中的“正式原型”与“验收完成”不能自动解释为正式获取开放或玩家验收通过。

> 本文件记录早期阶段；当前运行入口、玩法和验证基线以 `README.md` 为准。

## 1. 项目介绍

群犬无梦 / The Dreamless Pack（工程名 DogDungeon）是回合制PVE六边形战棋、团队共享牌库与Roguelike地牢探索的组合。最初只开发六边形移动测试，后续逐阶段加入战斗、卡牌、敌人、Run、Campaign、Meta与永久犬只个体。

- 工作区：项目根目录。
- Godot工程：本目录的 `project.godot`。
- 引擎实测版本：`4.7.2.stable.official.ed1daf0bf`；GDScript、2D原生节点，当前Windows渲染配置为Forward Plus/D3D12。
- 当前主场景：[balance_startup.tscn](scenes/balance_startup.tscn)，先校验数值，再进入[survival_campaign.tscn](scenes/survival_campaign.tscn)。早期“F5仍运行WASD”的说明已经失效。
- 项目仍是开发原型。Stage15A和Beta发布没有完成，不应包装为已发布游戏。

## 2. 核心设计理念

普通犬只没有固定职业，提供基础属性，技能、Trait和共享牌库决定玩法。禁止把普通犬种固定为坦克、刺客、治疗职业。永久解锁扩大选择范围，不提供永久属性强化。

当前方向包含可爱小狗与黑暗地下世界的反差、队伍管理和长期损失风险。永久身份、属性了解、死亡、失踪与休整已经实现；独立人格、完整叙事和后续美术不能据此写成已完成。

地图要求形状与拓扑有创意、主题鲜明、机关真实改变策略，允许隔离区域和楼层重叠；玩法先于叙事。地图不必全部复杂，应形成简单特色、中度动态和高复杂度的组合。

## 3. 技术架构

主流程为：数值校验 → Campaign菜单/犬舍/研究/Build → 组队 → 章节分支房间 → RunBattleAdapter创建Battle → 回写纯值结果 → 房间/章节推进 → 一次最终Meta结算。Battle只管理当前战斗；Run管理局内成员与资源；Meta管理永久权限、犬舍和个体，不可混为同一对象。

当前控制器继承链为：`survival_campaign_controller → campaign_run_controller → build_run_controller → research_run_controller → kennel_run_controller → meta_run_controller → run_controller`。跨系统改动需要沿链检查，不能另建平行结算入口。

Battle以`battle_test.gd`协调网格、统一行动队列、卡牌/技能、AI/Intent、效果、结果与表现队列。地图实验室复用真实Battle并注入网格/规则适配；Stage16D-C/D-D的分层拓扑、特殊目标与环境状态仍是实验室能力，没有并入Campaign。

详细职责、源码和风险见[架构索引](docs/codex_handoff/ARCHITECTURE_AND_SOURCE_INDEX.md)。

## 4. 当前目录结构

```text
DogDungeon/                          工作区，不是Godot资源根
├─ CODEX_SESSION_HANDOFF.md           工作区入口
├─ dog-dungeon/                       唯一正式Godot工程
│  ├─ project.godot                   工程配置
│  ├─ CODEX_SESSION_HANDOFF.md         本主文档
│  ├─ docs/codex_handoff/             五份交接附录
│  ├─ scenes/、scripts/               场景与核心战斗/网格/单位
│  ├─ characters/、skills/、traits/   角色定义与构筑内容
│  ├─ cards/、combat/、enemy/         牌库、效果/伤害、敌人与AI
│  ├─ encounters/、terrain/           遭遇和地形资源
│  ├─ battlefields/                   正式地图布局及机关框架
│  ├─ battlefield_lab/                独立实验地图
│  │  ├─ prototypes/                 Stage16D-C三图及共享实验室入口
│  │  └─ expansion/                  Stage16D-D十七图
│  ├─ run/、meta/                    局内循环与永久系统
│  ├─ data/balance/                  四类JSON、校验、历史配置
│  ├─ presentation/、ui/、sandbox/    表现、界面和旧战斗实验
│  ├─ tests/                         正式测试脚本
│  └─ addons/funplay_mcp/             已有编辑器插件
├─ reports/                          历史报告、测试证据与隔离副本
├─ tools/                            阶段检查、资源生成与采用工具
└─ backups/                          阶段前恢复点
```

`.godot/`是导入缓存；`reports/*/work-project`等是历史隔离副本，不能当作主工程。目录中的旧阶段文件保留用于兼容与追溯，不代表存在多个正式产品入口。

## 5. 各系统源码索引

优先读取以下入口，再按[完整索引](docs/codex_handoff/ARCHITECTURE_AND_SOURCE_INDEX.md)追踪依赖：

1. [battle_test.gd](scripts/battle_test.gd)、[initiative_entry.gd](scripts/initiative_entry.gd)：行动、Intent、胜负与环境接入。
2. [hex_grid.gd](scripts/hex_grid.gd)、[enemy_unit.gd](scripts/enemy_unit.gd)：移动、占用、敌人执行契约。
3. [enemy_catalog.gd](enemy/enemy_catalog.gd)、[target_priority_system.gd](enemy/target_priority_system.gd)、[enemy_intent.gd](scripts/enemy_intent.gd)：Stage16E的第一批审计入口。
4. [balance_data_service.gd](data/balance/balance_data_service.gd)、[enemies.json](data/balance/enemies.json)：数值入口与严格配置形状。
5. [survival_campaign_controller.gd](run/survival_campaign_controller.gd)、[chapter_config.gd](run/chapter_config.gd)：真实Campaign推进和敌人投放。
6. [persistent_dog_service.gd](meta/persistent_dog_service.gd)、[run_save_service.gd](run/run_save_service.gd)：不得绕过的永久与事务保护。

仓库没有独立的`RunRestoreService`脚本；恢复职责实际分布在SurvivalCampaignController、RunSaveService、迁移/校验器、CampaignRestoreView与BattleRestoreAdapter。不要按任务书中的概念名臆造路径。

## 6. 已完成阶段

完整表见[阶段历史](docs/codex_handoff/STAGE_HISTORY.md)。主要累积成果：

- Stage1～11E：尖顶axial网格、BFS、独立单位行动、共享牌库、九种敌人、Intent、地形/阵型、普通角色/技能/Trait与SPECIAL原型框架。
- Stage12A～13A：短Run、分支路线、奖励、表现队列、四犬队伍、食物/压力/事件/营地/商店等生存循环。
- Stage13B-0/1～4：Meta保存、Research Point、犬舍、技能/Trait/Card研究、局外Build与起始牌库。
- Stage14A/B：三章加隐藏章、四套Boss机制、伤势/压力后果、动态招募、稳定行动边界保存与恢复。
- 普通犬永久个体V1：独立ID、固定随机出生属性、问号揭示、永久死亡/失踪、跨冒险休整、旧数据迁移和幂等历史。
- Stage16A/B：定向性能治理与数值集中管理。功能已采用，性能目标部分完成。
- Stage16C：属性系数伤害公式与Run伤害版本快照。
- Stage16D系列：正式地图布局扩展、独立20图实验室、三张分层样板及剩余17张重做图。

Stage15A暂缓；Stage16E仅为下一步需求。历史测试通过不等于当前版本所有测试已经重跑，也不等于用户体验验收。

## 7. 当前实际开发进度

**当前正式源码已经采用Stage16D-D；整体状态仍是PENDING_ACCEPTANCE。**

| 项目 | 已确认事实 |
|---|---|
| 正式采用 | 805个运行/测试/资源/配置文件，与Stage16D-D采用清单逐项SHA一致 |
| D-D改动 | 新增60个运行文件（51 TRES、9 GD）；修改3个既有运行文件；实验室合计3+17张重做图 |
| 无窗口验证 | 7组共9598项，当前指纹匹配；含51场受控真实Battle |
| GUI/截图 | 当前D-D截图0/80；未完成实际像素、鼠标、窗口与自然游玩复核 |
| 最终状态文件 | `GRAPHIC_RECHECK_PENDING`，`stage_complete=false`，不是全阶段通过 |
| 用户评价 | 三张Stage16D-C样板“有点我想要的意思了”；不能扩大解释为20图通过 |
| 下一阶段 | 未发现Stage16E代码、报告、40敌人资源、Enemy Sandbox或Threat Score实现；PLANNED |

证据：[D-D最终报告](../reports/stage16d_d/STAGE16D_D_FINAL_REPORT.md)、[DELIVERY_CHECK](../reports/stage16d_d/DELIVERY_CHECK.json)、[FINAL_QA](../reports/stage16d_d/FINAL_QA.json)、[SOURCE_AUDIT](../reports/stage16d_d/STAGE16D_D_SOURCE_AUDIT.json)。

## 8. 用户确认过的设计决策

- 单位独立行动；每Round重建玩家与敌人混合队列，排序为Speed+隐藏1d6降序、Speed降序、stable_order升序。Speed目前映射agility。
- 每单位每Round最多取得一次行动回合；回合内可以花AP执行多个合法行动。手牌仅Round开始补到5，角色切换不补牌。
- NORMAL没有固定职业或犬种技能限制；初始Build两主动技能、可选Trait、第三槽空；局内最多三技能、一Trait。
- NORMAL以永久个体ID为身份，犬种模板ID不是个体ID；同犬种可有多个不同个体，同一个体不能重复入队。
- 五项属性出生时确定；生命/攻击/敏捷可见，法术/沉着初见问号。揭示改变认知，不重新掷属性，也不是升级。
- 死亡永久；主动离队和FLED成为MISSING，可经真实找回事件恢复，不能通过旧存档复活/复制。
- 参加Run后通常休整，必须间隔一场其他有效冒险；现实时间、仅重开菜单不推进。
- **明确确认的反刷例外**：零完成Battle且ABANDONED时，本局归队存活犬不新增休整，其他犬仍不获得恢复进度。不要撤销这条例外。
- SPECIAL仅有框架和两个测试原型，正式人物设计、正式获取与招募仍未开放。
- Stage16D-C/D-D先在独立实验室验证；不自动加入Campaign。图形复核按用户最新决定延期。

详细规则、来源和替代方案见[设计决策](docs/codex_handoff/DESIGN_DECISIONS.md)。

## 9. 已否决、被替代或仅建议的方案

- 旧阵营整队回合已由Stage5统一先攻替代；不能恢复全队AP同时刷新或敌队统一锁快照。
- 初始“只做移动、不做卡牌AI”仅限Stage1，已经被后续授权范围替代。
- 早期模板所有权/固定模板属性已升级为普通犬永久个体；旧模板与聚合历史为兼容保留，不是新个体的权威数据。
- “参与任何Run都休整”的原始表述已有零战斗放弃例外，实测可防止收容名册被刷大。
- Stage13A早期路线形态被后续分支图与章节Campaign替代；旧V1/V2/V3保留不是当前主流程。
- 旧20图不是最终认可方案；Stage16D-C重做3图、D-D重做17图，不是只给旧图增加装饰。
- SMART_SYNERGY未被删除，主奖励模式采用独立RNG的RANDOM_THREE；不能把“智能推荐优先”当作现行默认。
- Stage15A曾有任务书，后明确暂缓；不能顺势开始Beta整合。
- 大型异步保存重构只是提案，未实施，也未作为后续自动授权。未发现依据的“否决原因”不推断为用户决定。

## 10. 当前问题

性能长帧与内存增长归因仍不完整；D-D视觉和自然玩法尚待验证；敌人生态与后期难度是下一阶段需求，但没有当前自然战斗量化结论。角色/敌人的完整独特性、美术与SPECIAL正式内容尚未完成。

问题的来源、触发条件、已经解决的部分及下一步见[问题与证据](docs/codex_handoff/ISSUES_AND_EVIDENCE.md)。不将旧报告中的每个问题都当作当前已复现，也不以零孤儿节点宣称没有任何内存问题。

## 11. 技术风险

- `battle_test.gd`职责较集中，新增40敌人不能引入另一个行动/效果/Intent系统；本次没有重构。
- 数值JSON与Schema/目录使用严格白名单；只增加TRES不能保证配置与存档合法。
- 当前Run格式6冻结伤害profile，其他敌人/技能字段跨平衡版本兼容仍需单独设计。
- 分层实验地图的Vector2i是图谱键，实际局部坐标在cells_info，禁止用q除以32推算物理距离或楼层。
- 动态封路、位移、召唤可能影响占用、预留、寻路、队列、目标存活和环境回调；需保持原子提交与失败不扣费。
- 保存凭证、Meta/Run对账和历史归档均具幂等保护，不能因Summary重开或恢复再次计数。
- 资源加载后共享，禁止活动Battle中修改共享Resource或热改数值；关停后编辑，重建实例验证。

## 12. 当前待办事项

1. 新会话先核实工程/指纹和交接约束，读取Stage16E-A相关源码，提出本轮修改计划并等待确认。
2. 开展Stage16E-A：九种旧敌人及实际遭遇/章节审计、40种完整设计、能力/AI/Intent/保存接口缺口分析。
3. 将D-D视觉验收保留为独立待办；只有用户解除无窗口限制后才补80张当前截图和窗口/自然交互复核。
4. 性能长帧/内存、SPECIAL正式设计、艺术流程及Stage15A分别保留待办，不能自动并入敌人阶段。

## 13. Stage16E完整需求

状态：**PLANNED，代码未开始**。至少40种全新敌人，8类各5种；必须有独立战术、AI、Intent、反制方式与威胁评分，禁止以换皮/调数值/精英变体凑数。至少12种有效协同、23种可重复遭遇、Encounter Threat Score、章节难度曲线和Enemy Sandbox；40种全部进入真实Battle并逐种测试，连续20战压力测试。

顺序：E-A审计与40种完整设计 → E-B前20种 → E-C后20种及协同 → E-D难度、实验室和全面测试。每小阶段独立报告，完成后等待用户验收。保护全部Stage16D资源与正式存档、犬舍、永久个体数据。完整字段与交付边界见[Stage16E任务](docs/codex_handoff/STAGE16E_PLAN.md)。

## 14. 后续美术计划

以下全部为**PLANNED**：战场逐步转向2.5D；角色暂用像素风；普通犬多部件随机组合；SPECIAL独立美术；专业UI规范与开源资源研究；卡面/布局重设计；开源地图和障碍资源研究；GitHub Skills及辅助美术工作流研究。

已有`visual_seed`仅为可复现外观预留，不等于已有部件、动画、完整像素角色生成器或已授权素材。未来外观接口应与永久身份、战斗占用、真实属性解耦。不得凭本计划安装工具、修改系统或开始制作整套美术。

## 15. 测试与启动方式

用Godot 4.7.2打开[project.godot](project.godot)，F5经数值校验进入Campaign菜单。菜单可进入犬舍、研究和Build；组队页“样板地图验证”打开合计20张重做图。也可打开[prototype_battlefield_lab.tscn](scenes/prototype_battlefield_lab.tscn)后F6。旧[Battlefield Lab 2.0](scenes/battlefield_lab_v2.tscn)仍是独立旧20图入口。

正常表现：合法配置进入菜单；实验室可选图、预览/缩放、布阵并启动真实Battle，机关按唯一Round事件推进。缺少中文、点击错层、按钮遮挡、目标未达成却胜利、重置残留均不能忽略。配置非法时停在错误页属于保护；Parse Error、缺资源、访问已释放节点属于需修复错误。插件的历史启动网络诊断与游戏错误需分别核实，不能一律忽略。

**上述是后续操作说明，本次以及无窗口约束仍有效期间不执行开窗操作。** 本次只实际运行引擎`--version`、源码/报告读取、指纹与文档检查，未重跑游戏回归。

无窗口命令入口、适用范围与防覆盖提醒见[架构附录的运行检查](docs/codex_handoff/ARCHITECTURE_AND_SOURCE_INDEX.md#运行与检查)。回归计数必须注明历史版本和实际模式；图形截图保存断言不等于更多玩法样本。

## 16. Git状态

在工作区和`dog-dungeon`中检查均返回`fatal: not a git repository (or any of the parent directories): .git`。当前分支、提交和未提交状态均为**不适用/无法提供Git结论**，不是“无修改”。未执行git init、reset或任何提交。

当前保护依据：[Stage16D-D采用清单](../reports/stage16d_d/ADOPTION.json)、源码SHA和`backups/before-stage16d-d/`等阶段备份。后续如需Git管理，应单独提出方案，不能擅自初始化或覆盖恢复点。

## 17. 重要路径与产物类别

- 权威源码：`dog-dungeon/`；入口`dog-dungeon/project.godot`。
- 当前地图证据：`reports/stage16d_d/`；前3样板证据：`reports/stage16d_c/`。
- 性能/数值：`reports/stage16a/`、`reports/stage16b/`；伤害：`reports/stage16c/`。
- 个体规则：`reports/normal-individual-v1/`；`reports/character-audit/`是个体系统实施前审计，不能作为当前个体权威格式。
- 正式Meta默认路径由代码定义为`user://meta_state.json`；Run由`RunSaveService.DEFAULT_PATH`定义为`user://campaign_save_v1`。本次未读取、导出或改写这些正式用户数据。
- 本次7份Markdown为最终可提交交接成果，无新截图或日志文件，无临时构建物。既有源码、配置和最终报告可版本管理；缓存、隔离副本、原始大日志、故障存档和备份应单独保留，不建议整包提交。

## 18. 尚未确认的信息

- D-D实际像素/鼠标/分辨率效果、机关节奏、自然胜率及20图最终用户评价尚未知。
- “后期比前期简单”是需要审计的设计问题；缺少当前自然通关对照，不能给出已证实的量化幅度。
- 性能长帧和内存增长在最新地图/自然完整Campaign下的表现没有本次新采样。
- SPECIAL正式名单、获取、所有权/死亡/返回策略与内容美术未定；两个原型不构成正式角色规划。
- Stage16E敌人的具体名单、Threat Score公式、章节预算、投放到哪些地图、召唤存档方案均待E-A设计与确认；本次不自行定案。
- 中文跨机器字体、后续开源素材许可和发布目标未完成统一核实。
- 原始历史中未形成证据的细节仍是未知；本交接不冒充完整逐字聊天存档。

## NEW CODEX SESSION STARTUP INSTRUCTIONS

1. 首先读取本`CODEX_SESSION_HANDOFF.md`，再读取五份附录中与任务相关的部分；工作区入口只是指针。
2. 核实当前工程和最新用户消息、AGENTS规范、Git或源码指纹；本交接是2026-11-05快照，不能覆盖后来改动。
3. 优先准备Stage16E-A，先读EnemyCatalog、EnemyData、EnemyUnit、AI、Intent、TargetPriority、遭遇、ChapterConfig、BalanceDataService与enemies.json，再列出具体文件和3～6点计划等待确认。此次交接授权不等于开发下一阶段授权。
4. 不重复开发既有Run、Meta、永久个体、伤害体系或地图。不要擅改普通犬自由Build、身份/休整/死亡/失踪和保存幂等规则。
5. Stage16D-D尚未通过用户最终视觉验收。保持`PENDING_ACCEPTANCE`；最新约束仍是无窗口，不启动computer use或图形测试，直到用户明确改变此限制。
6. 保护Stage16D资源、正式游戏数据和存档。新敌人测试使用明确隔离的数据路径，不读取真实犬舍作测试夹具。
7. Stage16E各小阶段独立报告；完成后停止等待用户验收。不自动进入Stage15A、SPECIAL正式设计、2.5D或美术生产。
