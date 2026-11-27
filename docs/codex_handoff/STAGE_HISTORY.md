# 阶段历史与当前验收边界

核查日期：2026-11-05。返回[交接主文档](../../CODEX_SESSION_HANDOFF.md)。本表按阶段排列，不按既有PROJECT_BRIEF段落的物理顺序判断新旧。

## 1. 状态与证据解释

- `COMPLETE`：该历史开发范围有实际实现及对应交付记录；不推论所有未来场景或用户体验通过。
- `TESTED`：所列模式和版本的检查通过；历史数据不冒充本次重跑。
- `PARTIAL`：有采用成果，但至少一项原目标未完成。
- `PENDING_ACCEPTANCE`：用户实际体验验收未完成。
- `PLANNED`：需求/设计存在，没有对应实施成果。
- `BLOCKED`：存在明确阻塞；本次没有把用户主动延期视觉检查记为技术阻塞。

以下H为headless，G为graphic。G多出的截图保存、布局或输入断言不能解释成额外相同数量的独立战术样本。阶段报告中的“验收”常指工程检查；不等于用户自然游玩验收。

## 2. Stage1～11E：核心战斗

| 阶段 | 状态 | 实际成果 | 证据与边界 |
|---|---|---|---|
| Stage1 | COMPLETE / TESTED | 独立battle_test场景、9×7尖顶axial棋盘、BFS、悬停/选择、移动扣AP与结束回合 | 原始会话已读取，历史H42/G45。初始不做卡牌/AI只约束当时范围；当前网格已扩展 |
| Stage2 | COMPLETE / TESTED（历史） | 一个敌人、HP/死亡、普攻、公开Intent、敌人执行、完整胜负；修复End Turn选择残留 | 原始会话最终回复及当前脚本可追溯；本次不补造缺失的独立测试总数。旧阵营回合后来被替代 |
| Stage3 | COMPLETE / TESTED（历史） | 两玩家三敌人、障碍、动态Intent、敌队快照、攻击预览、完整胜负 | 原始会话与现有测试；当时全队AP刷新/敌队快照属于历史实现，不是现规则 |
| Stage4 | COMPLETE / TESTED | 团队共享牌库、CardData/CardInstance、DeckManager、五种卡牌、AP/目标/弃牌验证 | 原始会话：卡牌H89/G97，旧战斗H104/G113；后续卡池扩为9。初始10张测试牌不等于当前Build12张 |
| 中文显示修订 | COMPLETE / TESTED | 卡牌、状态栏、按钮、提示与悬停中文；修复裁切 | [中文证据目录](../../../reports/chinese-ui/)，历史399汉字显示项无缺字；跨机器字体仍需核实 |
| Stage5 | COMPLETE / TESTED | 玩家/敌人混合Initiative Queue、隐藏1d6、逐单位AP刷新、逐敌人锁Intent、Round补手牌 | 原始会话H193/G210。此阶段替代阵营整队回合；排序与权限仍是当前核心规则 |
| Stage6 | COMPLETE / TESTED | 五战局独立沙盒、固定Seed、重开、AP/伤害/牌库/Intent/先攻诊断 | [报告](../../../reports/battle-stage6/COMBAT_TEST_REPORT.md)，历史H345/G374、连续重开10次。初版A/B差异只在沙盒，用户指出后另统一入口 |
| 入口统一 | COMPLETE / TESTED（历史） | F6 battle_test与沙盒的A/B定义不再错位 | [入口证据目录](../../../reports/entry-unification-20260929/)。旧属性对照不覆盖当前JSON数值 |
| Stage7 | COMPLETE / TESTED | 角色战斗身份、技能、统一效果、状态、角色牌与配合实验 | [报告](../../../reports/battle-stage7/STAGE_7_COMBAT_TEST_REPORT.md)，H571/G612 |
| Stage8A | COMPLETE / TESTED | 地形、掩体/阻挡与战场对象交互，相关移动/效果验证 | [报告](../../../reports/battle-stage8a/STAGE_8A_TERRAIN_TEST_REPORT.md)，H719/G767 |
| Stage8B | COMPLETE / TESTED | 可选战场与区域技能等战场机制扩展 | [报告](../../../reports/battle-stage8b/STAGE_8B_TEST_REPORT.md)，七组H991/G1051；细分能力以该报告与资源为准 |
| Stage9 | COMPLETE / TESTED | 敌人原型/AI基础与能力预告，普通战斗入口可直接看到差异 | [阶段报告](../../../reports/battle-stage9/STAGE_9_TEST_REPORT.md)、[入口报告](../../../reports/battle-stage9-entry/STAGE_9_BATTLE_ENTRY_REPORT.md)，H1093/G1160 |
| Stage10A | COMPLETE / TESTED | 遭遇配置、统一目标优先级、中文原因、评分查看和遭遇实验室 | [报告](../../../reports/battle-stage10a/STAGE_10A_REPORT.md)，共用真实Battle实现 |
| Stage10BC | COMPLETE / TESTED | 精神战斗基础、四种新增敌人、十组新增遭遇及上下文协同评分 | [报告](../../../reports/battle-stage10bc/STAGE_10BC_REPORT.md)，十组H1626/G1717；累计9敌人/18遭遇 |
| Stage10D | COMPLETE / TESTED | 矩形战场/阵型部署、遭遇×地图验证与连续切换 | [报告](../../../reports/battle-stage10d/STAGE_10D_REPORT.md)，十一组H5569/G5677；不是目前所有地图的全量矩阵 |
| Stage11A | COMPLETE / TESTED | NORMAL角色属性/模板与通用技能配置、三主动技能槽、重建生效 | [报告](../../../reports/battle-stage11a/STAGE_11A_REPORT.md)；不建立固定职业 |
| Stage11BC | COMPLETE / TESTED | 属性/构筑、Trait与构筑实验室、缩放和24组构筑观察 | [最终报告](../../../reports/battle-stage11bc/STAGE_11BC_REPORT.md)，H7183/G7334、30张截图；intermediate目录是旧稿 |
| Stage11D | COMPLETE / TESTED（原型框架） | SPECIAL固定Profile、公开负面、专属规则、两测试原型及实验室 | [报告](../../../reports/battle-stage11d/STAGE_11D_REPORT.md)，H7599/G7783；“两正式原型”不等于正式SPECIAL设计/获取开放 |
| Stage11E | COMPLETE / TESTED | 16普通模板、36普通技能、16普通Trait；标签/Package、通用条件与行动记忆、新状态/壁垒、推荐器、构筑实验室 | [报告](../../../reports/battle-stage11e/STAGE_11E_REPORT.md)，15组H84755/G84987；不附加犬种职业锁 |

## 3. Stage12～15与普通永久个体

| 阶段 | 状态 | 实际成果与当前关系 | 权威历史证据 |
|---|---|---|---|
| Stage12A | COMPLETE / TESTED | 四战短Run、组队、独立member_id、跨战HP/压力/生死与牌库/构筑、结果契约、奖励/终局；Run与Battle分离 | [报告目录](../../../reports/run-stage12a/) |
| Stage12B | COMPLETE / TESTED | 分支短Run、房间选择与确定性路线，奖励/后续战斗串联 | [报告目录](../../../reports/run-stage12b/)；旧短Run保留，非当前完整Campaign |
| Stage12C | COMPLETE / TESTED | 动画/纯值表现队列、1/2/4倍速和跳过、紧凑奖励UI；RANDOM_THREE与取消不重掷 | [报告目录](../../../reports/stage12c/)；逻辑提交与动画分离仍有效 |
| Stage12D | COMPLETE / TESTED | 普通招募、RecruitBuildGenerator、四犬上限与离队替换；模板池扩展 | [报告目录](../../../reports/stage12d/)；永久个体阶段只增强身份/同步，不替换Build核心算法 |
| Stage13A | COMPLETE / TESTED | 分支探索与生存：V3八层24房间、食物/饥饿压力、营地、事件、商店、撤退；保留旧版本 | [报告](../../../reports/stage13a/STAGE_13A_REPORT.md)；当前章节进度由14A配置替代旧单Run路线规则 |
| Stage13B-0/1 | COMPLETE / TESTED | 永久Meta数据、Research Point、Run Summary奖励、独立保存/回收与凭证防重复 | [报告](../../../reports/stage13b01/STAGE_13B01_REPORT.md)；当时无研究UI的限制已被后续阶段替代 |
| Stage13B-2 | COMPLETE / TESTED | 犬舍、普通模板所有权/发现/历史、招募同步、Run来源与幂等归档 | [报告](../../../reports/stage13b02/STAGE_13B02_REPORT.md)；如今以个体名册为普通犬使用权威，旧模板记录兼容保留 |
| Stage13B-3 | COMPLETE / TESTED | 36普通技能永久研究、初始权限与旧存档兼容；解锁只扩大选择 | [报告](../../../reports/stage13b03/STAGE_13B03_REPORT.md)；SPECIAL_FIXED不加入普通研究 |
| Stage13B-4 | COMPLETE / TESTED | 8份Build、开局两技能/可选Trait/空第三槽、12张共享起始牌库、Trait/Card研究、校验与Meta连接 | [报告](../../../reports/stage13b04/STAGE_13B04_REPORT.md)，专项历史H5109/G5126；Build成员引用后来升级为永久ID |
| Stage14A | COMPLETE / TESTED；自然长流程待体验 | 三普通章＋隐藏章、每章分支/必经Boss、四Boss两阶段机制、跨章资源/牌库、一次最终归档 | [报告目录](../../../reports/stage14a/)，历史25组H407598/G408377。没有自然90分钟通关证明 |
| Stage14B | COMPLETE / TESTED；自然平衡未认证 | 伤势、压力/FLED后果、救援/邀请/商人动态招募；稳定玩家行动边界保存，Battle/Boss/章节恢复 | [报告目录](../../../reports/stage14b/)。当时Run格式4现已升级6；不能照搬旧版本断言 |
| 角色前置审计 | COMPLETE（报告） | 普通/SPECIAL内容、平衡与接入缺口六份报告；只读分析，没有新增正式角色 | [审计目录](../../../reports/character-audit/)；早于永久个体与集中JSON，属性和身份结论需按现状复核 |
| 普通犬永久个体V1 | COMPLETE / TESTED | 新档4犬、初始2犬队伍；独立永久ID/五属性、问号揭示、死亡/失踪/恢复、跨有效冒险休整、收容、Build与招募/保存迁移 | [最终报告](../../../reports/normal-individual-v1/NORMAL_INDIVIDUAL_FINAL_REPORT.md)、[数据设计](../../../reports/normal-individual-v1/PERSISTENT_DOG_DATA_DESIGN.md)。12分项与独立进程恢复证据；后续16B/C还有对应兼容回归 |
| 零战斗放弃修复 | COMPLETE / TESTED；用户明确确认 | ABANDONED且零完成Battle不增加本局归队者休整，不给其他狗恢复进度，堵住收容刷名册 | [Finding](../../../reports/normal-individual-v1/ABANDON_SHELTER_FINDING.json)，正式探针23项；四次名册保持4，不再4→10 |
| Stage15A | PLANNED / 暂缓 | 曾提交最终整合与Beta任务书，后用户明确先做角色，随后继续性能/地图；没有本阶段正式完成证据 | 不创建假完成记录；不得因历史附件存在就自行执行或宣布Beta完成 |

## 4. Stage16性能、配置与伤害

| 阶段 | 状态 | 成果 | 尚未完成/适用范围 |
|---|---|---|---|
| Stage16A | PARTIAL / TESTED（定向修复） | 查询/Build验证与重复Meta序列化治理、缩放清晰度与绘制适配、历史回归 | [证据目录](../../../reports/stage16a/)；大犬舍保存尾延迟与部分UI长帧未清除，不认证自然Campaign稳定60FPS |
| Stage16B首轮及第二轮 | PARTIAL | 保存链细分、受控连续战斗采样、快照/缓存成本分析、部分验证复用和缓存方案 | 中间轮存在波动/取舍，不能挑最好一轮当最终值。最终采用以收束报告为准 |
| Stage16B最终收束 | 数值功能COMPLETE / TESTED；性能PARTIAL | 四类JSON成为现行数值源，保留Resource身份；保存顺序、完整SHA、回读、领域校验/幂等不变；删除不必要的快照保留/深拷贝 | [最终报告](../../../reports/stage16b/STAGE16B_FINAL_REPORT.md)。最终匹配样本P99 H116.750ms/G122.716ms，基线126.541/163.677ms；>500ms帧各9，约一秒长帧及部分内存增长仍在 |
| Stage16C | COMPLETE / TESTED | 20正式伤害效果配置、贡献和后取整、规则2、Run格式6/profile冻结、旧1～5规则兼容 | [最终报告](../../../reports/stage16c/STAGE16C_FINAL_REPORT.md)。专项H/G各668；旧26组H421043/G422045，个体H5818/G5864；这些是16C历史版本结果，非D-D全量重跑 |

Stage16B数值等价性证据覆盖254资源节点的1073字段、生成与机制参数、有效资源、固定Seed与目录/牌库顺序；没有把所有Trait、地形、经济或地图数字迁移到JSON。异步事务只是提案。Stage16C没有承担解决Stage16B长帧/内存问题，也没有新增暴击、护甲、DOT、反伤或SPECIAL正式内容。

## 5. Stage16D各批地图不能混计

| 批次 | 状态 | 实际交付与验证 |
|---|---|---|
| Stage16D初始布局 | COMPLETE / TESTED（原范围） | 正式地图独立布局/生成/验证/保存，前批12图有独立完整回归；具体见[地图报告目录](../../../reports/stage16d/) |
| Stage16D二十图扩展 | TESTED（定向）；整阶段完整回归未重做 | 加20创意布局与传送/踏板桥/周期尖刺，正式布局目录现36ID；20图定向图形运行通过，用户要求避免繁琐测试，未重跑全部历史矩阵。见[扩展报告](../../../reports/stage16d/expansion/EXPANSION_REPORT.md) |
| Stage16D-B Lab2.0 | COMPLETE / TESTED（开发矩阵）；地图最终采用待决定 | 独立20图/主题机关、缩放拖动/手动布阵/5编组、真实Battle；H735/G815、边界99、80截图、每模式连续20Battle。见[最终报告](../../../reports/battlefield_lab_v2/STAGE16D_B_FINAL_REPORT.md)。不进正式Campaign，不能拿这80图充D-D截图 |
| Stage16D-C三样板重做 | COMPLETE / TESTED；用户方向性肯定 | 潮汐群岛、断钟回廊、绞盘矿井；显式分层/高度、占用、楼层连接与争夺目标。最终H4014、当前图形101项/19截图及原生复核；见[最终报告](../../../reports/stage16d_c/STAGE16D_C_FINAL_REPORT.md)和[FINAL_QA](../../../reports/stage16d_c/FINAL_QA.json) |
| Stage16D-D剩余17图 | TESTED / PENDING_ACCEPTANCE | 17图资源/机制/目标实际采用，9目标图/8歼灭图，合计20张重做图。当前9598无窗口项、51受控真实Battle；图形/鼠标/像素/自然游玩未做，当前0/80截图，stage_complete=false |
| Stage16E | PLANNED | 当前已确定40全新敌人开发要求；无对应新敌人、Threat Score或Enemy Sandbox实施证据，本次仅交接 |

用户对C的“有点我想要的意思了”确认方向，并要求继续其他地图；不是对D-D最终视觉的预先通过。最近用户再次明确保持无窗口，故D-D图形验收主动延期。

## 6. 当前20张重做图

| 来源 | 名称/稳定ID | 核心玩法与复杂度 |
|---|---|---|
| C | 潮汐群岛 `tidal_archipelago_rework` | 稳定岛路＋潮汐短路/浮桥、抵达信标；中度 |
| C | 断钟回廊 `broken_clock_gallery_rework` | 重叠楼层、旋转接驳、制动控制/完整Round保持；高 |
| C | 绞盘矿井 `winch_mine_rework` | 三层竖井、升降机/吊桥、控制台争夺；高 |
| D-D | 巨兽胸腔 `behemoth_ribcage_rework` | 呼吸风推、肋骨/锚点与歼灭；简单 |
| D-D | 双祭坛裂原 `twin_altars_rift_rework` | 双祭坛控制、门路与完整Round保持；简单 |
| D-D | 蜂后温室 `queen_bee_conservatory_rework` | 可破坏控制节点、信息素改变局部寻路；中度 |
| D-D | 圣钉刑场 `saint_nail_execution_ground_rework` | 被阻挡的预告射线与时机；简单 |
| D-D | 折叠剧场 `folded_theatre_rework` | 幕墙封路/视线与升降交互；中度 |
| D-D | 倒悬花园 `inverted_garden_rework` | 隔离区域显式运输、定身/占用安全；中度 |
| D-D | 罪碑迷园 `sin_stele_maze_rework` | 回声引敌、遗物携带撤离、死亡归还；简单 |
| D-D | 熔管工坊 `molten_pipeworks_rework` | 分阀压力方向/锁定与预告；中度 |
| D-D | 镜湖残台 `mirror_lake_platform_rework` | 显式镜面运输与安全落点；简单 |
| D-D | 囚笼月台 `prison_moon_platform_rework` | HP控制节点、轻量救援与逃离；简单 |
| D-D | 风蚀琴桥 `wind_eroded_zither_bridge_rework` | 三向风控/锚点、友方护送货物且敌人阻挡；中度 |
| D-D | 灯塔围潮 `lighthouse_tide_ring_rework` | 实际追踪/反射光路、局部雾与信标目标；高 |
| D-D | 脑室回路 `brain_chamber_circuit_rework` | 中继节点影响门/射线/核心屏障、脉冲抵达目标；中度 |
| D-D | 王庭残廷 `fallen_throne_court_rework` | 占王座只关闭指定西侧炮台，非任意关闭全图；简单 |
| D-D | 脊刺荒坛 `spine_thorn_altar_rework` | 局部额外推距、锚点与阻挡时合法回退；简单 |
| D-D | 黑帆船坞 `black_sail_shipyard_rework` | 吊机/货物/临时桥，链条清除与通道撤离；中度 |
| D-D | 星井观测台 `starwell_observatory_rework` | 三镜片真实光路到井、玩家控制与无争夺完整Round；高 |

合计8简单、8中度、4高复杂度。上述不是最终像素效果或自然战术价值认证。精确元数据、楼层数、目标说明、敌方编组以[20图索引](../../../reports/stage16d_d/STAGE16D_D_MAP_INDEX.md)及实际TRES为准。

## 7. 当前采用边界与下一步

Stage16D-D运行基线745文件，当前805；新增60，修改既有运行文件3。正式源码与隔离测试候选、采用清单逐项匹配；本次交接再次核实805个SHA无差异。原三样板资源、旧20图、Campaign、集中数值和保存逻辑受保护。

该805口径为阶段工具记录的运行/测试/资源/配置文件，不是项目所有文件总数，不包含文档、UID和导入缓存。不能拿此数字与历史工程备份文件总数直接比较推导代码增长或丢文件。

下一开发任务是Stage16E-A。D-D视觉验收继续保留独立待办；性能、SPECIAL、美术和Stage15A不自动混入。新会话应先读[Stage16E完整任务](STAGE16E_PLAN.md)与[问题证据](ISSUES_AND_EVIDENCE.md)，按当前AGENTS规则提出本轮方案。
