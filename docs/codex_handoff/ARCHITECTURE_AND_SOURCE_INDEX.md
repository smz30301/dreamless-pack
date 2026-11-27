# 技术架构、源码与数据入口

核查日期：2026-11-05。返回[主文档](../../CODEX_SESSION_HANDOFF.md)。以下路径相对本附录，以正式`dog-dungeon`工程为权威；报告位于外层工作区。

## 1. 阅读路线与控制器链

```text
project.godot
  → balance_startup.tscn / BalanceDataService.prepare_runtime + lock_runtime
  → survival_campaign.tscn
  → SurvivalCampaignController
      → CampaignRunController
      → BuildRunController
      → ResearchRunController
      → KennelRunController
      → MetaRunController
      → RunController
  → RunBattleAdapter → BattleTest
  → BattleResultData / RunPersistence → RunState、CampaignState
  → 幂等Run/Meta/犬舍归档
```

此处箭头中控制器部分表示继承关系，不是每步都创建独立控制器。正式Battle与实验室Battle共享战斗核心；后者使用临时上下文，不访问正式Meta和Campaign保存。

## 2. 战斗核心

| 系统与状态 | 源码入口 | 职责、依赖与注意点 |
|---|---|---|
| 网格、坐标、移动：已实现 | [HexGrid](../../scripts/hex_grid.gd)、[HexCell](../../scripts/hex_cell.gd) | 尖顶axial、六邻居、坐标转换、BFS、占用、地形/视线、对象与地图机关。walkable、occupied与可见性不是同一状态；不要用画面距离替代实际拓扑 |
| 玩家/敌方单位：已实现 | [TestUnit](../../scripts/test_unit.gd)、[EnemyUnit](../../scripts/enemy_unit.gd) | 单位HP/AP/属性/状态、构筑、战斗身份、伤害与行动；speed映射agility，不能新增另一套独立速度数值 |
| 战斗协调：已实现 | [BattleTest](../../scripts/battle_test.gd) | 当前行动权限、选择/目标、移动/攻击、卡/技能、Intent、环境、结算与UI。现为集中的协调层；新增内容应调用既有接口，避免按40个敌人ID堆分支 |
| Initiative Queue：已实现 | [InitiativeEntry](../../scripts/initiative_entry.gd)、BattleTest的build_initiative_queue | 每Round存活单位混排，总分/速度/stable_order排序；独立RNG；死亡条目保留跳过，旧异步回调受代次约束 |
| Intent：已实现 | [EnemyIntent](../../scripts/enemy_intent.gd)、EnemyUnit与BattleTest.refresh_enemy_intents | 动态规划、预留格、逐敌人回合锁快照、执行校验。能力预览与执行不能各算一套目标 |
| 敌人数据/AI：已实现9种 | [EnemyCatalog](../../enemy/enemy_catalog.gd)、[EnemyData](../../enemy/enemy_data.gd)、[EnemyAbilityData](../../enemy/enemy_ability_data.gd)、[EnemyAbilityResolver](../../enemy/enemy_ability_resolver.gd) | 目录提供Resource；敌人AI脚本返回既有Intent/能力；数值经Balance覆盖，行为仍由Resource/脚本定义 |
| 目标优先级：已实现 | [TargetPrioritySystem](../../enemy/target_priority_system.gd)、[TargetPriorityRule](../../enemy/target_priority_rule.gd) | 距离/生命/压力/协同等上下文评分及理由；须保持可复现、保留平手规则和只读预览 |
| 共享牌库：已实现 | [CardData](../../cards/card_data.gd)、[CardInstance](../../cards/card_instance.gd)、[DeckManager](../../cards/deck_manager.gd)、[CardCatalog](../../cards/card_catalog.gd) | 定义与实例分离；三牌堆、独立洗牌RNG、Round补手牌、实例守恒；RunDeckState负责跨战保留组成，不保留战斗牌堆状态 |
| 技能/构筑：已实现 | [SkillCatalog](../../skills/skill_catalog.gd)、[SkillData](../../skills/skill_data.gd)、[CharacterLoadout](../../characters/character_loadout.gd) | NORMAL技能池36；三主动槽、一Trait；SPECIAL_FIXED和测试技能不进入普通可装备/研究池 |
| Trait：已实现 | [TraitCatalog](../../traits/trait_catalog.gd)、[TraitResolver](../../traits/trait_resolver.gd) | 正常Trait池16；触发/修正/资格消费。专属Trait另表；范围效果不能逐目标重复消费整次行动资格 |
| 效果/伤害：已实现 | [CombatEffectResolver](../../combat/combat_effect_resolver.gd)、[CombatScalingCalculator](../../combat/combat_scaling_calculator.gd)、[DamageFormula](../../combat/damage_formula.gd) | 验证/预览/实际效果、贡献求和后取整、版本profile；位移/治疗/状态继续原接口。环境固定伤害有独立修正边界 |
| 状态/压力：已实现 | [StatusState](../../combat/status_state.gd)、[StressState](../../combat/stress_state.gd)、[MentalStateModel](../../combat/mental_state_model.gd)、[CombatConditionResolver](../../combat/combat_condition_resolver.gd) | 状态持续、条件快照、行动记忆、玩家压力门槛与崩溃。不能把地图的精神主题或disrupted等同敌人拥有完整Stress系统 |
| 目标几何：已实现 | [TargetPattern](../../combat/target_pattern.gd)、HexGrid与效果解析器 | 六边形范围、线/区域、合法目标及位移落点。新范围能力须同步预览、Intent、执行和恢复 |
| 胜负/Boss：已实现 | BattleTest._check_battle_end、[BossPhaseController](../../combat/boss_phase_controller.gd)、[BossMechanicAdapter](../../combat/boss_mechanic_adapter.gd)、[BossResultAdapter](../../combat/boss_result_adapter.gd) | 全队死亡优先失败；普通全歼/既有Boss条件；实验目标地图可要求目标。四套Boss机制使用现有敌人载体，不可计成4个已设计全新物种 |
| 表现队列：已实现 | [AnimationSettings](../../presentation/animation_settings.gd)、[BattlePresentationQueue](../../presentation/battle_presentation_queue.gd)、[UnitAnimator](../../presentation/unit_animator.gd)、[CardAnimator](../../presentation/card_animator.gd) | 逻辑先提交，纯值表现事件后播放；倍速/跳过、输入锁、清理Tween/代理和旧回调。新AI不能依赖动画耗时改变规则 |

当前九种Enemy ID为`grunt、guardian、assassin、hex_mage、war_caller、dread_whisperer、chain_warden、plague_spitter、marksman`。除基础grunt的既有逻辑外，AI模块位于`enemy/ai/`，包括guardian、assassin、hex_mage、war_caller、dread_whisperer、chain_warden、plague_spitter、marksman脚本。Stage16E必须逐个读实际返回的Intent，不能仅由名称推断能力。

## 3. 角色、永久个体与Meta

| 系统 | 入口 | 当前职责和边界 |
|---|---|---|
| 普通模板 | [NormalCharacterCatalog](../../characters/normal_character_catalog.gd)、[CharacterData](../../characters/character_data.gd)、[CharacterStatsData](../../characters/character_stats_data.gd) | 16种NORMAL；定义身份、出生倾向/行动参数，非玩家个体。默认新增模板三技能槽空、无Trait，DOG_A/B保留历史默认构筑 |
| 特殊原型 | [SpecialCatalog](../../characters/special/special_character_catalog.gd)、[SpecialProfile](../../characters/special/special_character_profile_data.gd)、[SpecialRuleResolver](../../characters/special/special_rule_resolver.gd)、[SpecialRuleRuntime](../../characters/special/special_rule_runtime.gd) | 两原型固定能力/特质与公开负面，Battle测试兼容；正式获取与永久生命周期未完成 |
| 出生生成 | [NormalStatGenerator](../../characters/normal_stat_generator.gd) | 固定Seed、五项属性、整数CDF与可行预算前沿；按历史配置版本缓存。旧个体不得重新随机生成 |
| 永久记录 | [PersistentDogRecord](../../meta/persistent_dog_record.gd) | ID/犬种/Seed/版本/五属性/visual_seed/揭示/生命状态/Run占用/休整/历史/死亡失踪凭证 |
| 生命周期服务 | [PersistentDogService](../../meta/persistent_dog_service.gd) | 可用性、Run绑定、恢复证明、出生/招募/收容、观察、死亡/失踪/找回与一次结算；防止旧Run复活或重复历史 |
| 迁移与可见性 | [PersistentDogMigration](../../meta/persistent_dog_migration.gd)、[PersistentDogView](../../meta/persistent_dog_view.gd) | 从旧模板档迁移，保留真值；统一问号、模糊描述与状态文案 |
| 犬舍 | [KennelState](../../meta/kennel_state.gd)、[CharacterOwnershipManager](../../meta/character_ownership_manager.gd)、[KennelHistory](../../meta/kennel_history.gd)、[KennelUI](../../ui/kennel_ui.gd) | 归属Meta；模板聚合兼容＋永久个体名册/历史。Run中使用局内成员快照，不把KennelState塞入RunState |
| Meta | [MetaState](../../meta/meta_state.gd)、[MetaStore](../../meta/meta_store.gd)、[MetaService](../../meta/meta_service.gd) | RP、统计、权限、犬舍、Build，严格校验/迁移/原子保存；错误保护不能降级为忽略异常 |
| 奖励归档 | [MetaRewardCalculator](../../meta/meta_reward_calculator.gd)、[MetaRunController](../../meta/meta_run_controller.gd)、[MetaRewardPanel](../../meta/meta_reward_panel.gd) | Run结果换算与持久凭证去重；Summary重看与菜单重入不得重复奖励 |
| 研究 | [SkillResearchService](../../meta/skill_research_service.gd)、[MetaContentResearchService](../../meta/meta_content_research_service.gd)、对应catalog/state | 普通技能/Trait/Card权限；NORMAL_LIBRARY筛选；不接入专属能力，不提供数值强化 |
| 局外Build | [BuildPresetData](../../meta/build_preset_data.gd)、[MetaBuildService](../../meta/meta_build_service.gd)、[BuildValidationService](../../meta/build_validation_service.gd)、[BuildEditorUI](../../ui/build_editor_ui.gd) | 最多8预设、按永久个体引用、技能/Trait/12张共享起始牌库；失效个体显示原因，不静默换狗 |

Record的重要字段包括`schema_version、persistent_dog_id、breed_template_id、display_name、generation_seed、generation_version、generation_config_version、base_stats、visual_seed、reveal_mask、reveal_progress、observation_receipts、life_status、missing_reason、active_run_token、rest_adventures_remaining、last_participated_run_id、adventure_history、history、death_record、missing_record`。未来外观应扩展表现数据，不能重用真实属性或member_id作为外观所有权。

## 4. Run、Campaign与保存

| 系统 | 入口 | 当前职责/依赖 |
|---|---|---|
| Run协调/状态 | [RunController](../../run/run_controller.gd)、[RunState](../../run/run_state.gd)、[RunPartyMemberState](../../run/run_party_member_state.gd)、[RunDeckState](../../run/run_deck_state.gd) | 房间循环、成员/HP/压力/Build、牌库组成与本局资源；member_id和persistent_dog_id双重身份 |
| 战斗边界 | [RunBattleAdapter](../../run/run_battle_adapter.gd)、[BattleSetupData](../../run/battle_setup_data.gd)、[BattleResultData](../../run/battle_result_data.gd)、[RunPersistence](../../run/run_persistence.gd) | 创建新Battle，携带局内快照，结果只用纯数据；逐房间幂等验证后回写，防旧实例回调污染 |
| 分支路线 | [RunRouteGraphGenerator](../../run/run_route_graph_generator.gd)、[RunRouteProfile](../../run/run_route_profile.gd)、[DungeonMapValidator](../../run/dungeon_map_validator.gd)、[DungeonMapView](../../run/dungeon_map_view.gd) | 确定性分支图、合法连通/节点、地图选择；旧短Run配置保留，主流程由章节配置驱动 |
| Campaign | [CampaignState](../../run/campaign_state.gd)、[CampaignRunController](../../run/campaign_run_controller.gd)、[ChapterConfig](../../run/chapter_config.gd)、[ChapterProgressionService](../../run/chapter_progression_service.gd)、[CampaignEncounterCatalog](../../run/campaign_encounter_catalog.gd) | 三普通章＋隐藏章、必经Boss与可选Elite、跨章继承、最终一次结算；Threat Score和新难度曲线尚未实现 |
| 生存 | [RunRationModel](../../run/run_ration_model.gd)、[RunRestModel](../../run/run_rest_model.gd)、[RunEventModel](../../run/run_event_model.gd)、[RunInjuryState](../../run/run_injury_state.gd) | 食物/压力/伤势/营地/事件后果，与个体观察和失踪找回对账 |
| 招募 | [RecruitBuildGenerator](../../run/recruit_build_generator.gd)、[RunRecruitmentModel](../../run/run_recruitment_model.gd)、[RecruitmentOpportunityModel](../../run/recruitment_opportunity_model.gd)、[RecruitCandidateData](../../run/recruit_candidate_data.gd)、[MissingDogRecovery](../../run/missing_dog_recovery.gd) | 既有Build生成与费用、救援/邀请/商人机会、冻结候选、四犬上限、替换离队与永久同步；SPECIAL官方招募关闭 |
| 遭遇 | [EncounterData](../../encounters/encounter_data.gd)、[EncounterManager](../../encounters/encounter_manager.gd) | 现有18组遭遇资源、地图/阵型/生成与实验UI；新敌人不能只进Sandbox不进真实Encounter/Battle |
| 保存服务 | [RunSaveService](../../run/run_save_service.gd)、[SurvivalCampaignController](../../run/survival_campaign_controller.gd) | 安全边界快照、排队/合并保存请求、原子代提交、完整SHA/回读/领域校验；目前仍有同步成本 |
| Run快照/恢复 | [CampaignSaveSnapshot](../../run/campaign_save_snapshot.gd)、[RunSaveValidator](../../run/run_save_validator.gd)、[RunSaveMigration](../../run/run_save_migration.gd)、[RunSaveValueCodec](../../run/run_save_value_codec.gd)、[CampaignRestoreView](../../run/campaign_restore_view.gd) | 纯值编码、严格形状/版本、历史升级、恢复视图；无独立RunRestoreService文件 |
| Battle快照/恢复 | [BattleSaveSnapshot](../../run/battle_save_snapshot.gd)、[BattleSaveValidator](../../run/battle_save_validator.gd)、[BattleRestoreAdapter](../../run/battle_restore_adapter.gd)、[RoomSaveValidator](../../run/room_save_validator.gd) | 稳定玩家行动边界恢复单位/队列/牌堆/RNG/机制；不重播结算。敌人新字段需过白名单、引用与占用校验 |
| Summary/历史 | [RunResultUI](../../run/run_result_ui.gd)、KennelHistory、PersistentDogService.settle | 展示Run结果、永久聚合和个体档案；查看行为不产生新事实或重复凭证 |

当前保存版本：MetaState=2、KennelState=2、CampaignSaveSnapshot.RUN_SAVE_VERSION=6、campaign_schema_version=1。Battle快照按内容分别输出版本1/2/3/4：普通旧快照、含永久个体、布局快照、布局2机关快照；不要只看`LAYOUT_VERSION=3`就断言当前最大Battle格式为3。

默认保存逻辑路径：Meta为`user://meta_state.json`；Run为`user://campaign_save_v1`。物理AppData路径未为本次任务解析，也未读取真实玩家数据。测试须由已有工具明确隔离，保留提交失败阻断、幂等与恢复证明。

## 5. 地图的四层内容范围

| 范围 | 入口 | 当前状态 |
|---|---|---|
| 正式战场框架 | [BattlefieldData](../../battlefields/battlefield_data.gd)、[BattlefieldManager](../../battlefields/battlefield_manager.gd)、[LayoutCatalog](../../battlefields/battlefield_layout_catalog.gd)、[LayoutGenerator](../../battlefields/battlefield_layout_generator.gd)、[LayoutValidator](../../battlefields/battlefield_layout_validator.gd)、[Mechanisms](../../battlefields/battlefield_mechanisms.gd) | 旧基础地图与36布局ID、生成/保存/验证、传送/桥/周期伤害；实际Campaign投放由ChapterConfig/遭遇决定，非全部自动上线 |
| Stage16D-B旧20图 | [LabCatalog](../../battlefield_lab/catalog.gd)、[LabScreen](../../battlefield_lab/lab_screen.gd)、[BattleFactory](../../battlefield_lab/battle_factory.gd) | 独立Lab2.0、预览/布阵/真实Battle/环境，历史H735/G815；保留原Resource，不是当前重做图的替代入口 |
| Stage16D-C三图 | [PrototypeCatalog](../../battlefield_lab/prototypes/catalog.gd)、[PrototypeLab](../../battlefield_lab/prototypes/prototype_lab.gd)及同目录grid/runtime/renderer等 | 显式楼层、高度/坠落、楼梯/桥/升降机、目标与环境；H4014与当前图形101项/19张截图，三样板交付完成 |
| Stage16D-D十七图 | [ExpansionCatalog](../../battlefield_lab/expansion/catalog.gd)、[Definition](../../battlefield_lab/expansion/expansion_definition.gd)、[Factory](../../battlefield_lab/expansion/expansion_factory.gd)、[Grid](../../battlefield_lab/expansion/expansion_grid.gd)、[Runtime](../../battlefield_lab/expansion/expansion_runtime.gd)、[Objectives](../../battlefield_lab/expansion/expansion_objectives.gd)、[Optics](../../battlefield_lab/expansion/expansion_optics.gd)、[Resolver](../../battlefield_lab/expansion/expansion_resolver.gd)、[Renderer](../../battlefield_lab/expansion/expansion_renderer.gd) | 与原三图同入口；9目标/8歼灭；纯临时非Run状态；逻辑已测试，视觉未验收 |

Stage16D-D除新增模块外，仅修改三个既有运行脚本：BattleFactory按需创建renderer避免验证路径泄漏；PrototypeLab加入17图与交互/视口适配；BattleTest加入lab_requires_objective判定。源范围以[审计清单](../../../reports/stage16d_d/STAGE16D_D_SOURCE_AUDIT.json)为准。

实际17图机制包括安全风推/锚点、双祭坛占领、HP控制节点、预告射线、幕墙与视线、显式传输、回声引敌/遗物撤离、阀门压力、轻量救援/护送、反射光路、脉冲门、炮台关闭、局部额外推距、吊机临时桥与镜片对准。它们是地图局部适配，不能当作已实现40新敌人的通用能力。完整地图ID/目标/默认编组见[20图索引](../../../reports/stage16d_d/STAGE16D_D_MAP_INDEX.md)。

## 6. 数值管理的真实状态

| 文件 | 当前管理内容 | 结构事实 |
|---|---|---|
| [characters.json](../../data/balance/characters.json) | 16 NORMAL、2 SPECIAL原型的数值、部分特殊规则参数、普通出生配置 | schema1；roots25并非25角色，其中含7规则；resources39；generation.version=1 |
| [enemies.json](../../data/balance/enemies.json) | 9敌人及11能力的现行数值、部分遭遇机制参数 | schema1；roots20并非20敌人；resources63；encounters参数组8 |
| [cards.json](../../data/balance/cards.json) | 9卡牌数值、伤害公式与描述模板 | schema2；roots9；resources19；伤害公式3 |
| [skills.json](../../data/balance/skills.json) | 36普通技能数值、效果参数、伤害公式/描述模板 | schema2；roots36；resources133；伤害公式17、描述模板16 |

这里的resources是受控资源节点映射数量，不等于技能/角色数量。全部数值仍由[BalanceDataService](../../data/balance/balance_data_service.gd)与[BalanceSchema](../../data/balance/balance_schema.gd)校验/覆盖既有Resource身份；不是CSV，也不是把所有行为搬入JSON。

原TRES保留类型、ID、引用、行为与历史数值占位，运行时现行值以四类JSON为准。这是有意保留的重复表述，不应同时手改两处制造漂移；停机修改JSON后完整重启，在加载期应用、运行期锁定。错误配置应安全拒绝，不回退为部分合法数据继续操作存档。

未统一到四JSON的内容包括正常Trait、地形/编组、Run经济/掉落、规则常量、地图机关时间/位置/HP等TRES参数。脚本中仍有预算/范围常量、测试默认值和规则阈值；生成器使用当前JSON profile，不能把兼容常量看作第二套权威平衡。Stage16E扩展应审计实际读取链，不能宣称工程“零硬编码”。

历史出生配置位于[history/generation_v1.json](../../data/balance/history/generation_v1.json)，具版本/指纹保护。Stage16C伤害profile有独立指纹与Run冻结；不能由此推论所有非公式敌人/技能字段均支持跨版本恢复。

## 7. 实验室与测试证据入口

- 旧战斗沙盒：[CombatSandbox](../../sandbox/combat_sandbox.gd)、[CombatDiagnostics](../../sandbox/combat_diagnostics.gd)、`sandbox/scenarios/`；用于受控战局与诊断，非自然胜率。
- 构筑/遭遇/特殊原型实验界面：`ui/skill_lab_ui.gd、ui/encounter_controls.gd、ui/special_character_lab.gd`，复用真实Battle。
- 正式检查脚本：`tests/`。外层`tools/verify_stage*.py`组织历史矩阵；不同阶段的总数、图形额外截图断言不能重复相加为独立玩法样本。
- 当前D-D最终证据：[FINAL_QA](../../../reports/stage16d_d/FINAL_QA.json)、[DELIVERY_CHECK](../../../reports/stage16d_d/DELIVERY_CHECK.json)、[BATCH_GATES](../../../reports/stage16d_d/BATCH_GATES.json)。
- D-D测试工具：外层`tools/stage16dd_checks.py`；资源生成/采用/报告工具分别为`stage16dd_resources.py、stage16dd_adopt.py、stage16dd_reports.py`。这些是阶段工具，并不保证任意重跑安全，可能重写资源、采用状态或既有报告。

## 运行与检查

当前仍无窗口；在项目根目录执行下列只读命令，用于核实环境和源码入口，不打开游戏：

```powershell
$OutputEncoding = [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
& '..\..\Godot_v4.7.2-stable_win64_console.exe' --version
rg -n 'run/main_scene|config/features' '.\project.godot'
rg -n 'const VERSION|RUN_SAVE_VERSION' '.\meta\meta_state.gd' '.\meta\kennel_state.gd' '.\run\campaign_save_snapshot.gd'
```

命令用途依次是确认引擎、启动场景和保存版本。此次实际执行引擎版本检查得到`4.7.2.stable.official.ed1daf0bf`。没有为纯文档修订重新运行功能测试或生成截图。

用户解除限制后的窗口操作：用Godot打开`dog-dungeon/project.godot`，F5正常到Campaign菜单；组队页点击“样板地图验证”，或F6运行`scenes/prototype_battlefield_lab.tscn`。F8停止。旧Lab2.0另有`scenes/battlefield_lab_v2.tscn`；界面残留“三张”标题属于历史命名，当前目录实际包含20张重做图，不能因此判断17张没采用。

具体D-D待补矩阵和入口见[启动指南](../../../reports/stage16d_d/STAGE16D_D_STARTUP_GUIDE.md)、[截图索引](../../../reports/stage16d_d/STAGE16D_D_SCREENSHOT_INDEX.md)。不要直接执行包含默认图形分支的旧批处理；先读工具源码确认模式、隔离路径、输出目录及是否覆盖历史结果，再为实际代码变化选择最小相关测试。
