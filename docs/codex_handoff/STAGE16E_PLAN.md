# Stage16E：敌人生态重做与40种新敌人

状态：**PLANNED**。核查日期：2026-11-05。返回[主文档](../../CODEX_SESSION_HANDOFF.md)。本文件完整迁移已确定需求，不包含实施成果，也不制定最终敌人名单或未经确认的评分公式。

## 1. 当前基线与保护范围

当前[EnemyCatalog](../../enemy/enemy_catalog.gd)实际有9个ID：grunt、guardian、assassin、hex_mage、war_caller、dread_whisperer、chain_warden、plague_spitter、marksman。`enemies.json`的20个roots包括11个能力，不是20个Enemy。既有18组遭遇与四套Boss机制也不能冒充40个全新敌人。

当前未发现Stage16E文件/报告、40新Enemy、Encounter Threat Score或专属Enemy Sandbox。原有遭遇/战斗/地图实验室是可复用基础，不算Stage16E已经完成。此交接只写文档，没有创建新敌人、改AI或调平衡。

必须保护：全部Stage16D地图及C/D-D资源、正式存档、犬舍、永久个体真值和生命周期。D-D仍待视觉验收，最近用户仍要求无窗口。Stage16E不自动解除这项约束；可先做只读审计、设计和获批后的无窗口开发，图形工作需后续授权。

## 2. 核心目标与禁止凑数

至少开发**40种全新敌人**，每种有独立战术定位、特色能力/行为、AI、Intent和反制方式。不能用换皮、改颜色、调属性或简单精英变体满足数量。

| 已确定类别 | 最低数量 |
|---|---:|
| 近战突击与追猎 | 5 |
| 重装防守与阵地控制 | 5 |
| 远程攻击与炮击 | 5 |
| 刺客与机动型 | 5 |
| 支援与指挥型 | 5 |
| 控制与位移型 | 5 |
| 召唤与场地操控型 | 5 |
| 机关与目标干扰型 | 5 |
| 合计 | 40 |

类别是内容组织方式，不代表已有八套正式AI基类，也不是要求新建八套平行战斗框架。同类五种也须有可观察的决策差异和反制，不能只改技能名字。

## 3. 每个敌人的必备设计字段

每种至少完整记录：

1. 独立Enemy ID与独立名称。
2. 基础属性配置和明确战斗职责。
3. 特色能力或独立战术行为。
4. 对应AI决策及Intent。
5. 玩家反制方式。
6. 配合对象。
7. 出现章节、难度定位与威胁评分。

E-A应交付全部40种的完整设计，不能用占位名称或“后续再定能力”视为完成。具体名单、数值、阈值、Threat Score公式目前未定，本交接不补造。

## 4. 额外交付要求

- 至少12种**真正有效**的敌人协同机制；需要实际因果，不只标签相同或同时出现。
- 至少23种可重复生成的遭遇配置，保留种子/配置/章节与复现条件；旧18遭遇单独记录，不能直接当作新阶段成果。
- 建立Encounter Threat Score与章节难度曲线。
- 建立Enemy Sandbox，复用真实Battle，不以资源列表或纯文本能力说明替代。
- 全部40种进入真实Battle，逐个测试。
- 连续20场战斗压力测试，记录性能与清理；不能只循环加载40份Resource。
- 每个子阶段独立报告，最终停止等待用户验收，不自动进入下一阶段。

评分应作为需要设计和校准的模型，不是把HP/伤害简单相加后宣称平衡完成。评分公式、协同修正、章节预算、遭遇分布、可选Elite与Boss关系都应在E-A明确方案；本条是实现建议，不是已确认具体公式。

## 5. 已确定的开发顺序

| 子阶段 | 必须完成的范围 | 当前状态 |
|---|---|---|
| Stage16E-A | 敌人审计与40种完整设计；核查现有数据/AI/Intent/遭遇/章节/保存/性能接口 | PLANNED |
| Stage16E-B | 前20种新敌人的真实开发与相应测试/报告 | PLANNED |
| Stage16E-C | 后20种新敌人开发与战术协同，达到40种并形成有效配合 | PLANNED |
| Stage16E-D | 难度曲线、Enemy Sandbox、全面测试与连续20战压力验证 | PLANNED |

没有用户指定前20/后20的最终名单或类别分配，本交接不自行锁定。每个子阶段应先核实当前状态、提出明确文件/小规模计划并按当前AGENTS获得确认；不能把用户确认本次交接误当作全阶段代码授权。

## 6. E-A优先阅读的真实源码

| 阅读顺序 | 文件/目录 | 审计问题 |
|---|---|---|
| 1 | [EnemyCatalog](../../enemy/enemy_catalog.gd)、[EnemyData](../../enemy/enemy_data.gd)、[EnemyAbilityData](../../enemy/enemy_ability_data.gd)、`enemy/data/、enemy/abilities/` | 九种Enemy真实能力与参数、资源引用与可复用行为 |
| 2 | [EnemyUnit](../../scripts/enemy_unit.gd)、`enemy/ai/`、[EnemyAbilityResolver](../../enemy/enemy_ability_resolver.gd) | 一次行动/移动/冷却/目标接口，能力需要哪些真正新增机制 |
| 3 | [EnemyIntent](../../scripts/enemy_intent.gd)、[BattleTest](../../scripts/battle_test.gd)、[TargetPrioritySystem](../../enemy/target_priority_system.gd) | 可预告、动态刷新与锁定、预留格、平手确定性和非法目标处理 |
| 4 | [EncounterManager](../../encounters/encounter_manager.gd)、[EncounterData](../../encounters/encounter_data.gd)、[ChapterConfig](../../run/chapter_config.gd)、[CampaignEncounterCatalog](../../run/campaign_encounter_catalog.gd) | 既有18遭遇、章节投放、地图/阵型与Boss载体；难度问题的真实来源 |
| 5 | [BalanceDataService](../../data/balance/balance_data_service.gd)、[BalanceSchema](../../data/balance/balance_schema.gd)、[enemies.json](../../data/balance/enemies.json) | roots/字段白名单、数值与Resource身份，如何扩展并保持非法数据安全拒绝 |
| 6 | [HexGrid](../../scripts/hex_grid.gd)、[CombatEffectResolver](../../combat/combat_effect_resolver.gd)、[DamageFormula](../../combat/damage_formula.gd) | 位移/召唤/区域/LOS/状态的真实兼容范围，避免重复结算系统 |
| 7 | [BattleSaveFields](../../run/battle_save_fields.gd)、[BattleSaveValidator](../../run/battle_save_validator.gd)、[BattleRestoreAdapter](../../run/battle_restore_adapter.gd)、[CampaignSaveSnapshot](../../run/campaign_save_snapshot.gd) | 新单位/状态/对象/链接怎样进入Run6和Battle快照；非公式平衡字段跨版本风险 |
| 8 | [PrototypeLab](../../battlefield_lab/prototypes/prototype_lab.gd)、[ExpansionRuntime](../../battlefield_lab/expansion/expansion_runtime.gd)、[Objectives](../../battlefield_lab/expansion/expansion_objectives.gd) | 哪些地图接口可观察/干扰、哪些是实验临时能力，保护原机关/目标语义 |
| 9 | [PersistentDogService](../../meta/persistent_dog_service.gd)、[RunBattleAdapter](../../run/run_battle_adapter.gd)、保存/奖励边界 | 敌人测试隔离正式Meta/永久个体，不把实验战斗归档为真实冒险 |

建议E-A先形成兼容矩阵，区分“现成可用、需小扩展、需业务设计、未实现”。地图特有运输、光路/局部AI和目标对象不能直接当作全局敌人能力。

## 7. 测试与证据的边界

用户已要求逐种真实Battle和连续20战；未要求本次交接立即执行。后续实现时每种测试至少需要能解释其能力选择、Intent与执行、反制和失败路径的证据，避免只测试资源可加载。

建议额外关注：召唤占用与队列加入时机、死亡清理、推拉/楼层落点、支援叠加与消费、预览只读、恢复后冷却/目标链接/RNG一致、能力结束不重复推进Round、旧地图目标不被清怪绕过。这些是风险导向建议，不是已完成的检查。

连续20战应区分冷/热资源、记录场次与源指纹、长帧分布/同步保存成本/节点和内存变化，保留失败样本。旧Stage16B卡顿问题仍有基线，不能用新AI更复杂作理由忽略退化；也不能把受控胜利当作自然通关率。

若后续图形限制仍在，报告必须显式标注无窗口范围与视觉待验，不能生成占位截图或引用旧图冒充当前验收。最终完成后等待用户验收，不自动宣布40敌人自然平衡通过。

## 8. 不属于本阶段的工作

Stage15A/Beta、SPECIAL正式人物名单与招募、美术量产/2.5D、角色升级/职业/永久强化、保存异步大重构、改写Stage16D地图、真实玩家存档迁移或平衡重置均不由本任务自动授权。

后续如实现40敌人确需改变已确认核心规则，应明确指出冲突、原因与最小改动范围，先形成可审查方案；不得通过改旧断言掩盖设计变化。
