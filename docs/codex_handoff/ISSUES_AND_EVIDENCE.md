# 问题、证据适用范围与技术风险

核查日期：2026-11-05。返回[主文档](../../CODEX_SESSION_HANDOFF.md)。本次没有重新采集战斗性能、自然通关或图形数据；以下明确区分历史实测、当前静态核对、用户问题与建议。

## 1. 保存/切场长帧与连续战斗退化

**状态：PARTIAL，尚不能宣称解决。** 来源为Stage16A/B保存链和连续Battle的受控采样，不是本次在805文件版本上复现的新样本。

- 发生条件：保存/回读/验证、菜单查询、场景切换和连续战斗；大犬舍增加序列化/校验成本。测试控制输入与固定流程，非完整自然游玩。
- 已采取：减少只读查询的全量构建/深拷贝、局部值与不可变数据复用、RunStore身份字段缓存、保存调度审计与细分、加载期数值缓存，避免保留不必要完整启动快照。
- 已保持：完整SHA、原子代提交、回读验证、领域校验、失败阻断、RNG与幂等，未以弱化保存保护换取性能。
- 最终匹配样本：P99 H116.750ms/G122.716ms，基线126.541/163.677ms；>500ms帧各仍9，约一秒长帧未清除，中间轮有波动。
- 未解决：稳定收益/零退化未认证，最新地图自然战斗和完整Campaign没有新采样。不能把某轮平均值下降写成卡顿已根治。
- 源码：[SurvivalCampaignController](../../run/survival_campaign_controller.gd)、[RunSaveService](../../run/run_save_service.gd)、[MetaStore](../../meta/meta_store.gd)、[RunSaveValueCodec](../../run/run_save_value_codec.gd)、各validator。
- 建议：未来在相同输入、插桩、硬件和源指纹下复现长帧，关联具体同步操作；异步事务重构单独立项，不和40敌人内容开发一起隐式实施。

证据：[Stage16B最终报告](../../../reports/stage16b/STAGE16B_FINAL_REPORT.md)、[最终性能对照](../../../reports/stage16b/PERFORMANCE_FINAL_COMPARISON.md)、[已知限制](../../../reports/stage16b/KNOWN_ISSUES.md)、[异步提案（未实施）](../../../reports/stage16b/ASYNC_SAVE_ARCHITECTURE_PROPOSAL.md)。

## 2. 内存增长与缓存成本

**状态：未完全归因。** Stage16B证据显示RSS/静态内存增长，缓存可能换取时间但占用更多内存，弱引用释放并不足以证明无泄漏。

Stage16D-D已针对验证路径修复提前创建renderer导致的未挂树Node；最终51次受控Battle释放采样节点数1、孤儿0。静态内存首末约116.94/123.25MiB；此增长没有在该阶段全部归因。可能的资源缓存/引擎高水位与真实持续增长尚需匹配观测区分，不能擅自归因其中某一个。

源码：[BattleFactory](../../battlefield_lab/battle_factory.gd)、各Lab runtime/renderer及Battle释放流程。建议后续区分活对象、缓存、SceneTreeTimer、deferred与引擎内存，控制冷/热启动；不要以减少原有验证或无限缓存掩盖问题。

## 3. D-D视觉、窗口与战术价值

**状态：PENDING_ACCEPTANCE；当前图形复核0/80。** 用户最新回复明确继续无窗口，故没有窗口实测，不是引擎不能运行造成的阻塞。

已解决/验证：17张图存在并进入正式工程；每图10机关周期、3重置、3重载及3场受控真实Battle；逻辑、状态、几何边界和选定回归通过。当前9598项对应采用的805文件指纹。

未完成：实际像素/中文可读性、1152×648和1280×800等窗口中的真实布局、鼠标命中/遮挡/投影、长时间自然操作、机关节奏和战术价值。无窗口几何检查不能替代这些项目。C和B历史截图不得充作D-D当前截图。

建议后续获得用户开窗授权后按原矩阵补当前80图和简短原生交互；优先查多楼层重叠、运输落点、光路预告、复杂目标提示及小窗口按钮。是否进一步调节节奏应由体验反馈决定，不先写入平衡结论。

证据：[D-D最终报告](../../../reports/stage16d_d/STAGE16D_D_FINAL_REPORT.md)、[截图索引](../../../reports/stage16d_d/STAGE16D_D_SCREENSHOT_INDEX.md)、[启动指南](../../../reports/stage16d_d/STAGE16D_D_STARTUP_GUIDE.md)、[FINAL_QA](../../../reports/stage16d_d/FINAL_QA.json)。

## 4. 地图机关是否真实影响策略

**当前事实：部分机制具有执行证据；自然战术质量尚未认证。** 不能继续用旧地图的装饰性评价否定已经重做的机制，也不能因代码会推人/开门就认定玩法有趣。

已实装并受控验证的关键因果链包括：阀门/压力方向影响危险区，门/幕墙改变通行和LOS，升降/传输需要合法落点，光路方向决定实际照射/目标，HP节点改变门/射线，货物护送受双方站位阻挡，双祭坛/镜片控制需无争夺完整Round。9张新增目标图不能清怪绕过目标。

限制：灯塔是局部雾/LOS与真实照射，不是完整全局Fog-of-War；救援是轻量目标数据，不是永久犬只招募；局部花粉/精神效果复用既有状态；额外推距是特定地图适配；机关对敌方的干扰不等于新增敌人AI生态。

源码：[ExpansionRuntime](../../battlefield_lab/expansion/expansion_runtime.gd)、[Objectives](../../battlefield_lab/expansion/expansion_objectives.gd)、[Optics](../../battlefield_lab/expansion/expansion_optics.gd)、[Resolver](../../battlefield_lab/expansion/expansion_resolver.gd)、[Grid](../../battlefield_lab/expansion/expansion_grid.gd)。建议验收时比较主动使用/关闭机关的可行路线与行为差异，而非只看动画或主题文字。

## 5. 敌人战术差异与后期难度

**状态：下一阶段的明确设计问题，尚无当前自然战斗量化结论。** 交接任务要求重点保留“敌人行为不足、后期可能比前期简单”；本次静态确认现有9种Enemy、18组遭遇、章节池与Boss载体，但没有实验数据证明具体哪章在现版本更容易。

已存在：目标评分、九类AI/能力、Intent、精神/位移/支援协同、章节池、可选Elite和Boss机制。完全缺少的Stage16E成果：40个新敌人、其完整AI/Intent与反制、统一Encounter Threat Score、经过校准的新章节预算、专属Enemy Sandbox与对应20战压力证据。

源码：[EnemyCatalog](../../enemy/enemy_catalog.gd)、[EnemyUnit](../../scripts/enemy_unit.gd)、`enemy/ai/`、[TargetPrioritySystem](../../enemy/target_priority_system.gd)、[EncounterManager](../../encounters/encounter_manager.gd)、[ChapterConfig](../../run/chapter_config.gd)。建议E-A先审计实际能力/选择/目标理由/遭遇投放，区分静态强度与受控实测，再设计Threat Score。不能单靠提高HP/伤害修复策略深度。

## 6. 普通犬差异与Build平衡

16普通模板、五属性预算和犬种权重已经存在，NORMAL没有职业锁；永久个体提供同犬种内差异。旧[角色平衡审计](../../../reports/character-audit/CHARACTER_BALANCE_ANALYSIS.md)先于个体生成与Stage16C伤害体系，不能把其模板结论当作现行个体完整结论。

Stage16C已保留的设计风险包括速射＋易伤的0AP效率、高攻击角色使用通用打击的机会成本、极端Build潜力。它们是后续设计观察，不是本次新测胜率，也没有授权改数值。

建议未来分开比较出生预算、AP/移动/范围、初始权限、共享牌机会成本、Trait/状态协同和可用反制。不得只按单项攻击/生命排名确定强弱，不用修改正式资源验证猜想。

## 7. SPECIAL正式接入缺口

两原型的Battle能力、固定Profile与规则存在；正式人物设计和获取尚未开始。普通招募/研究/永久个体以NORMAL业务为前提。正式开放SPECIAL需要用户先决定：获取条件、唯一性、所有权、能否跨Run、固定技能/专属牌与共享牌库边界、死亡/失踪/返还、Build展示和存档迁移。

这些是业务与数据政策缺口，不能靠把SPECIAL ID塞进普通目录解决。原型测试不能冒充犬舍/招募/Save/Restore端到端正式兼容。本次与Stage16E都不自动承担SPECIAL设计。

## 8. 保存与跨平衡版本风险

**已实现：** Meta2/Kennel2、Run6、Battle按内容1～4；普通出生配置有历史版本，永久身份/真值保护；Run6冻结伤害profile；原子提交、回读、严格领域校验和幂等归档。

**仍有边界：** 伤害profile冻结不覆盖所有敌人/技能非公式字段；新增敌人/召唤/多格实体、目标链接、阶段状态可能触及Battle快照白名单、单位ID/占用、队列和RNG。Stage16E的具体兼容策略需E-A审计/设计，不能直接宣称零风险。D-C/D-D的临时实验状态没有Campaign保存闭环，不应被用于证明任意新敌人状态可保存。

源码：[CampaignSaveSnapshot](../../run/campaign_save_snapshot.gd)、[BattleSaveFields](../../run/battle_save_fields.gd)、[BattleSaveValidator](../../run/battle_save_validator.gd)、[BattleRestoreAdapter](../../run/battle_restore_adapter.gd)、[RunSaveMigration](../../run/run_save_migration.gd)。建议以当前真实可保存边界建立恢复用例；不得读取正式用户档作为测试输入，不改变永久个体随机真值。

## 9. 内容扩展与性能边界

当前目录/字典不是“只允许9敌人”的硬上限；但Schema/roots、严格ID校验、预加载、UI候选及遭遇生成均需按新内容扩展。40个内容定义和同屏40个单位是不同性能问题。新增AI的全图搜索、目标组合、区域预览、召唤对象与动态LOS可能放大Intent刷新成本，必须在真实Battle测试，不只静态实例化资源。

地图网格分层键、临时对象、目标持有者、回调代次、唯一Round事件、reserved_hexes和实际占用都需检查。位移被阻挡应保留合法原方案或显式失败；召唤不能重复占位；死亡/清理不能让旧对象下一轮继续行动。

这不是要求立即重构。建议优先复用窄接口，记录确有必要的扩展点；测试规模以任务要求和新风险为准，不为纯文档变更重跑数十万断言。

## 10. 历史与当前事实的冲突清单

| 历史表述 | 当前事实/处理 |
|---|---|
| PROJECT_BRIEF顶部仍写Stage16B且未开始16C | 后续追加16C/D/C/D-D，当前采用以源码、最新FINAL_QA和ADOPTION为准；原文件本次不改 |
| 13B02犬舍拥有DOG_A/B两个模板 | 当前普通犬按永久个体使用，新档4只；模板聚合仍作兼容 |
| 14B Run格式4、个体V1格式5 | 当前正式Run6；Battle需按内容区分1～4 |
| 数值配置roots20就是20种敌人 | 实际9Enemy＋11能力；角色roots25也包含规则，不是25角色 |
| 11D“两正式原型” | 仅原型/框架开发成果，用户明确SPECIAL正式设计未开始 |
| Stage16D-B有80截图 | 不覆盖D-D当前视觉验收；D-D当前0/80 |
| Stage16D-C COMPLETE | 是原三图当时交付；D-D修改共享入口后仅选定回归，不代表其余17图已图形复测 |
| 9598通过、孤儿0 | 是受控逻辑/状态及释放证据，不是自然胜率、全系统重跑或长期零泄漏证明 |
| Stage16E提示词已给出 | 是确认需求；当前仓库未发现对应实现，必须从E-A开始 |

## 11. 本次证据核查与保护

本次重新读取了当前正式入口、目录/版本、关键脚本、四数值JSON结构和最终报告；引擎`--version`得到4.7.2。正式805运行文件与D-D的ADOPTION.after逐项SHA匹配，无源码偏离。Git检查在两层目录均失败，原因是没有Git仓库；不是干净分支结论。

本次只新增交接7份Markdown，不生成截图、不改存档、不运行资源生成器或采用工具。已有正式工程、现有项目文档、阶段报告Markdown和工具脚本共1588份在写入前记录SHA，交付时作只读一致性复核。无需覆盖原文档，因此不产生其副本备份。既有阶段备份继续原样保留。

素材来源是当前源码/JSON/TRES、已读取会话和历史报告。截图来源仅为历史报告对应目录；本次没有新增截图。日志/原始JSON来源为既有reports子目录，本次没有新增运行日志。最终交付为入口、主文档和五附录，全部可提交；缓存、工作副本、旧失败样本和原始大日志不建议整包提交。
