# 群犬无梦 / The Dreamless Pack

## 2026-11-30 · 敌方战斗贴图全量重绘

核心战役的 62 个敌方单位已接入独立战斗贴图，包含 3 个首领、8 个精英、48 个普通敌人和 3 个敌方召唤物。常规运行直接按敌人 ID 取图，继续使用既有战斗机制和预警。

## 2026-11-30 · 向上探索、事件卡与战后残响

冒险图以底层入口开始，进房前仅显示房型。问号房同时展示两个可直接执行的选项。常规路线战场扩到每章 10 张，普通胜利发放 10 残响，精英 22（旧生态精英 25），首领 40。原有事件和商店价格继续适用。

## 2026-11-30 · 可空配装、六件遗物与敌人重绘样板

普通犬和地图师卡特出发时可装备 0–3 个不同的已解锁技能，Q/W/E 保留各自位置。新增 R13–R18 六件遗物，通过现有结算候选与相关商店规则获取。3 个 BOSS、3 个精英和 6 个小怪的重绘样板可用 `--enemy-art-preview` 参数试玩。

## 三章普通战斗地图（2026-11-28）

普通战场由 8 张扩展到 21 张，每章 7 张。路线上的普通战斗按 Seed 从本章选图，同一条可走路线内地图不重复。59 组普通敌人阵容继续由原遭遇池抽取；精英与首领继续用专属图。已保存的路线读取原地图。

| 章节 | 新战场 | 主要打法 |
| --- | --- | --- |
| 盐钟外廊 | 灰烛侧廊、铜铃桥井、封盐书库 | 用铜灯护盾和书墙掩护，踩闸开捷径，观察钟摆后换桥 |
| 沉炉深庭 | 熔渣斜道、泄压阀室、炉灰冷却渠 | 抢阶台射线、关阀穿热区、等桥口换潮 |
| 噩梦回路 | 错门前厅、倒影双庭、断念回声井、盲灯藏室、梦缝阶廊、失眠换轨厅、逆向回廊 | 利用错位入口和断层绕行，读回声、针阵与坡口，选择控点或交接路线 |

## 三章问号事件设计（2026-11-27）

[25 种事件设计](design/QUESTION_EVENTS_25.md)已按第二轮复核定稿，共十种通用、三章各五种专属。[逐选项参数表](design/QUESTION_EVENTS_25_PARAMETERS.md)对应的事件目录、章节选池和选项结算已接入核心战役；旧档 E01–E06 仍按保存的路线读取。G09 已接入待战锁、读档续战与一次性奖金。修复新事件“离开”按钮无法结算及 G09 玩家文案。Godot 核心规则 373/373、战役入口 20/20、生态入口 4/4 项通过；两种分辨率的事件面板布局检查 36/36；Seed 2235 四犬三章完整试玩 146/146、23 场战斗通关。数值仍为试玩初值。

## 核心战役 · 战斗反馈（2026-11-27）

我方与敌方行动按结算顺序回放。移动沿实际路径逐格行进，有足音和落点提示。普攻与技能有起手、命中轨迹、受击和伤害浮字，治疗、戒备、格挡与倒地各有独立反馈。重击使用更重的音效和短暂停顿。回放结束后恢复操作，存档在原结算时机写入。

## 三章美术 Demo（2026-11-25）

`project.godot` 启动三章核心战役：盐钟外廊、沉炉深庭、噩梦回路。新档在第三章首领之后通关，第一、二章可继续或撤离。两章旧档沿用存档里的路线、遭遇和章末规则。Demo 使用独立用户数据目录 `DogDungeon Art Demo`。

三章共七名精英和三名两阶段首领，每名对手绑定一张实验室专属地图。路线含两场精英时使用不同战场。第三章普通遭遇、商店和事件使用第二章的现有内容池。恐惧低语者以锁格攻击施加压力，半血后预警区向周边扩散。小狗与战场继续使用纯 2D 表现。

标题页以暗色地牢过道为背景，「群犬无梦 / The Dreamless Pack」位于画面中上方，下方只有等宽居中的主菜单按钮；无装饰线、副标题、说明文字或插画。

M01 盐灯院与 M05 叠墙阶场为战场重绘样图，采用矩形石室、剖面围墙、暖光池和墙脚阴影。M05 以约 13 像素的外露前向和侧向立面区分三级阶台，西坡两段各有四级带暗侧壁的踏步。点击当前行动角色时，棋盘用半透明绿格和暗格区分可走与不可走。预警、机关和鼠标落点独立显示。其他六张战场沿用原地板，待样图验收后再重绘。

美术统一使用暖铜、米白、苔绿和石墨色。双犬用不同体态和耳型区分，帽饰、背包和项圈按犬型及四向锚点叠放。36 个基础技能使用专属图标，63 个敌方及召唤单位共有 50 种轮廓。精英和首领使用临时形象。素材来源、运行和验证见 [Demo 说明](DEMO_README.md)。

## 核心战役 · 战斗界面与奖励（2026-11-25）

棋盘居中放大，抬高俯视角并同步调整 M01、M05 的底板、坡道和落点。点击当前角色后可直接点绿格移动。普攻和技能须先选动作。敌人脚底显示血条，头顶显示攻击、防御、移动、施加负面、施加强化或其他意图。鼠标悬停显示具体行动与生命值，点击查看属性和下一步行动。

胜利后处理奖励并直接返回路线。起始遗物和战后遗物均在中央二选一，悬停显示效果，赋能遗物在选择后绑定存活队员。营地和章末的休整依旧可用。旧档跳过待确认的战后恢复，继承已确认效果及下场首次行动的 AP 代价。

## 核心战役 · 七列分岔路线（v4）

新冒险每章在 7 列、15 层的候选格上先生成 6 条路径，再分配房间。玩家可从第 1 层的 6 个普通战入口任选其一。连线只通向下一层的同列或邻列，且互不交叉。第 9 层全是宝箱，第 15 层全是营地，第 16 层是首领，第 17 层进入章末结算。

每条可走路线有 5–6 场普通战、1–2 场精英、4–5 个事件、1–2 个商店与 1–2 个营地。计划难度在 −5 到 +5，同一条路上的精英战场各异。宝箱每章可走到一个，按章获得 8、10、12 残响。已有路线直接随存档载入。

[地图生成参考](https://steamcommunity.com/sharedfiles/filedetails/?id=2830078257)

## 历史 · 可控随机路线 v3（2026-11-24）

核心战役按 Seed 生成纵向地图。每章有一个起点和一个首领，首领之后进入原章末结算。路线可以在章节内分岔与汇合，同一层可以包含不同节点。各路径包含 5–6 场普通战斗、1–2 场精英、5–6 个事件、1–2 个商店、1–3 个营地，生成时逐条检查，计划难度总分在 −5 到 +5。

节点以图标显示，右栏提供节点详情。营地复用包扎、安抚及专精入口。事件沿用 E01–E06，每个事件节点按 Seed 独立抽取普通战斗或商店变体。已存档章节保留原节点与连线。

[可控随机路线报告](../reports/map_route_v3/MAP_ROUTE_REPORT.md) · [上一版地图报告](../reports/map_spire_v1/MAP_REFACTOR_REPORT.md)

## 核心战役 P5 · 空间战术（2026-11-21）

八张正式地图新增各自的轮廓与三套战术布局。普通战可通过控制、关停、坚守或交接结算，精英和首领沿用歼灭。层级影响移动和部分远程攻击；雨针渡口由三岛和两组交替潮桥构成。

新开局按 Seed 使用 P5。P1–P4 继续按各自快照恢复。地图使用同一先攻、效果、结算和 V1 存档。[P5 地图设计](design/MAP_DESIGN_V2.0.md) · [实施报告](../reports/stage_p5/P5_IMPLEMENTATION_REPORT.md)

## 核心战役 P4 · 敌人生态（2026-11-20）

新冒险在原两章八战结构中按 Seed 选择地图对应的敌人阵型。正式池保留 EN01–EN16，新增 EC01–EC40、12 组可触发协同及两种首领同伴变式。路线预览显示敌方、生态提示与反制，战斗继续用统一先攻、预警和六边形标记。

P4 保留 P3 的角色、攻防尺度及 122／142 生命的两位首领。新阵型和运行状态写入同一 V1 核心档，P1–P3 在途档沿保存时的流程继续。[生态设计](design/ENEMY_ECOLOGY_DESIGN_V1.0.md) · [P4 实施](../reports/stage_p4/P4_IMPLEMENTATION_REPORT.md)

## 核心战役 P3 · 特殊角色（2026-11-20）

现行新冒险沿用 P2 的两章八战、两席队伍与 Q/W/E 三槽。局内通过路线事件招募 12 名 P3 特殊角色，成功归返的生还者进入后续冒险的开局选队，仍执行永久死亡、失踪与休整。11 人带固定专属技能，地图师卡特使用通用配装并在战外勘察和重选路线。营地支持每名角色的局内专精。普通犬与卡特的 Q/W/E 三槽只要求填满且三个技能互不相同，不再校验输出/应对职责；其他特殊角色仍用固定配装。

P3 使用独立的战役数值。普通犬与特殊犬最大生命为 20–40，普通敌人为 20–30，两位首领为 122 与 142。旧 P1/P2 在途档保留保存时的规则。名单、技能、组合和测试边界见 [P3 设计](design/SPECIAL_CHARACTERS_DESIGN_V1.0.md) 与 [P3 实施报告](../reports/stage_p3/P3_IMPLEMENTATION_REPORT.md)。

## 核心战役 P2 两章 Demo（2026-11-19）

DogDungeon 的现行主入口是六边形战术与精神压力恐怖核心战役。新游戏沿用双列组队界面。玩家选择两只可出战的犬舍个体，为每只小狗配装三个技能，设置 Seed，核对后选起始遗物并进入第一章路线。战斗使用 P1 的三种基础动作、九格背包和压力恐慌。

盐钟外廊与沉炉深庭各有两条可选战斗支线。每章依次经历普通遭遇、事件、商店、精英、营地和双阶段首领，每条路线四场战斗。全 Demo 接入 8 张地图、16 种普通及精英敌人、2 位首领、6 个事件、12 件验证遗物和 12 个商品。每场胜利先走 P2-1 结果、奖励与恢复流程，再回到路线。第一章末可撤离或继承队伍与资源继续，第二章末完成最终结算。

局内残响用于商店与服务。撤离或通关将记忆与收藏入库记录写进核心冒险档案。核心档同步保存路线、战斗、结算、账本、永久个体状态与局间休整。主界面「继续核心战役」打开最近保存的步骤。

核心档仍使用 `user://core_run_v1.json`。已有 P1/P2-1 档可沿原流程继续，历史犬舍由原入口维护。P0 全量内容规格见 [设计资料](design/)，本阶段的实机范围、实现假设和检查结果见 [P2 完整报告](../reports/stage_p2/STAGE_P2_COMPLETE_IMPLEMENTATION_REPORT.md)。

<!-- STAGE16B_FINAL_CLOSURE -->
## Stage16B 最终收束（2026-10-28）

中央数值已正式接入：16 NORMAL、2 SPECIAL原型、9敌人、9 Card、36 Skill；迁移前后实际数值差异0。
原26套：H 421,043 / G 422,045项；永久个体V1：H 5,815 / G 5,863项，均通过。
性能仍部分完成，存在长帧与未完全解释的内存增长。最终依据为项目外reports/stage16b/STAGE16B_FINAL_REPORT.md；以下旧阶段记录保留历史用途。
F5经配置校验启动页进入现有主菜单；非法配置停止并保护存档。当前停止开发，未开始Stage15A或Stage16C。
<!-- /STAGE16B_FINAL_CLOSURE -->


## Stage16B 第二轮性能收尾（2026-10-27）

结论为部分完成：保存验证复用局部State与不可变字段类型，RunStore改为四字段身份memo；结算/关闭改为同样严格的身份查询，完整SHA/字段/领域/原子提交校验保持。H/G各三轮真实十战完成，但明显长帧仍存在，内存增长未认证无泄漏。数值迁移0，不开始Stage16C/15A。

原26套H 421043项、永久个体H 5794项及相关G 3963项通过；完整Graphic旧套件未重跑部分仍未验收。公开暖读变慢及无插桩独立对照不确定性均保留。

证据与恢复：../reports/stage16b/performance-followup/STAGE16B_PERFORMANCE_FOLLOWUP_FINAL.md、ACCEPTED_EVIDENCE.json、SOURCE_AUDIT.json；../backups/before-stage16b-performance-followup。旧日期章节为历史结果。

## Stage16B 当前检查点（2026-10-26）

保存链已采用等价类型/预算遍历和同实际文件字节的私有严格验证记录复用，正式业务源仅3个脚本。H连续10场×3轮各363项通过；全捕获帧P99为199.918→156.847ms，最长帧仍1237.166ms，性能仅部分改善。私有memo在b10的静态内存中位成本约+6.231MB，RSS范围重叠，未认证内存下降。UI Profiler尚未采集，图形after按当前交互安排暂缓。

普通个体V1 Headless全套5811项通过，包含99次独立检查点恢复；原有26套Headless回归421043项全部通过；采用索引见../reports/stage16b/REGRESSION_TEST_REPORT.md。未冒称最终双模式验收完成。

数值只读清单已覆盖422资源/子资源、2063标量数字字段；422有效资源、112固定Seed结果及目录/初始牌序在保存链修复后完全一致。尚未迁移正式数值配置；后续必须处理历史生成配置与永久个体Seed校验兼容问题。未改角色/技能/卡牌/地图、未读玩家存档、未开发Stage16C/15A。

证据目录：../reports/stage16b；恢复点：../backups/before-stage16b及两次修复前专项备份。后续历史章节以其记录日期为准。


## Stage16A 性能诊断与定向修复（2026-10-26）

只读查询、Build校验与Meta同字节验证复用减少重复复制/导入；Battle按实际窗口密度绘制，逻辑布局与战斗规则保持。功能兼容：原52组H/G 421043/422045项；普通永久个体V1各12部分 5807/5863项，均通过。性能条件部分未达：500个体Meta/Run保存P95上升约14%/25%，部分UI仍超过100ms。未认证自然全战役60FPS；未开发Stage16B/15A/SPECIAL。

最终报告：../reports/stage16a/STAGE16A_FINAL_REPORT.md；全部文件/证据：FILE_MANIFEST.md、TEST_EVIDENCE.md、SOURCE_AUDIT.json（同报告目录）。旧图形提前退出保留失败原文，最终52组采用新串行补验；历史弹窗独占错误未复现，未标记修复。Windows既有rename空窗和编辑器旧退出提示保留。


## 普通小狗永久个体系统 V1（2026-10-21）

新增正式个体专项12部分在Headless／Graphic分别通过5794／5865项；每模式99次独立进程检查点恢复，采用进程诊断均为0，583个运行源文件指纹一致。图形中断尝试与补验分别保留，完整采用索引见`../reports/normal-individual-v1/final-visual3/ACCEPTED_SUMMARY.json`。

原26套双模式兼容回归52组也全部通过：Headless421043／Graphic422045项，原断言保持，采用诊断为0。完整机器索引：`../reports/normal-individual-v1/VERIFICATION.json`；一次未复现的旧图形弹窗诊断单列于最终报告，不作为已修复记录。

验收修复：按确认例外，整个Run为ABANDONED且零完成Battle时，正常归队者不新增恢复期，其他狗也不减少恢复期；真实4轮放弃保持4只、收容序号0，堵住原4→6→8→10循环。前后证据见../reports/normal-individual-v1/ABANDON_SHELTER_FINDING.json。

正式F5仍进入survival_campaign.tscn。NORMAL使用永久个体ID、一次生成的五项基础属性、潜力了解、个人犬舍与跨Run档案；新档4只、初始出战2只。永久死亡、DISMISSED/FLED失踪、真实事件找回、一场其他有效冒险的强制恢复及不足两只的幂等收容接入原Campaign。

Build保存永久个体ID，招募冻结真实属性和原来源费用。Meta/犬舍升级2，Run快照5，个体Battle快照2；旧档保留原属性、余额、研究权限与历史，迁移身份凭证随存档保存。报告入口：../reports/normal-individual-v1/NORMAL_INDIVIDUAL_FINAL_REPORT.md。

开发范围止于普通个体V1；SPECIAL正式招募、特殊角色内容、正式美术、等级／永久强化及Stage15A均未开发。后续历史阶段记录仅用于追溯，当前行为以本节及最终报告为准。

## Stage14B 验收（2026-10-18）

Gate0–8通过。原25套与新增Stage14B完整套件在Headless/Graphic各运行26套，共52组；421043/422045项通过，失败及运行诊断均为0。原219个资源、91个测试源码SHA256不变。

F5正式入口为`res://scenes/survival_campaign.tscn`。新Run采用规则版本3：持续腿伤、Stress阈值与真实FLED；救援、事件邀请及旅商雇佣复用原招募事务。局中存档格式4，Meta/犬舍版本1；支持三章及隐藏章、玩家稳定行动后Battle/Boss保存和独立进程继续。

报告：`../reports/stage14b/STAGE_14B_REPORT.md`。最终恢复点：`../backups/stage14b-final/`，证据副本：`../backups/stage14b-final-evidence/`。样本均为受控测试，自然游玩样本0。当前开发止于Stage14B；下一阶段仅Stage15A，尚未开始。

## Stage14A（2026-10-15）

正式入口scenes/campaign_run.tscn。一次Run覆盖标准三章；每章六房间、两普通战斗、唯一必经Boss及0–1可选精英。事件线索达标后可选择第四章，隐藏失败保留前三章完成事实。四Boss原型沿既有战斗实现实际两阶段、预警和合法效果；跨章保留队伍、伤势、生存资源及共享牌库，最终统一犬舍/Meta归档。

25套×Headless/Graphic，共50次完整运行通过；检查407598 / 408377项。最终失败、ERROR、WARNING、释放访问、重复连接、孤立节点与运行器失败均为0。

自然游玩样本0；尚未验证真实90分钟目标。旧81个测试源码、219个.tres资源保持不变；正式资源16普通角色/36技能/16Trait/9卡/2特殊角色/18遭遇/4地图。开发止于Stage14A。

证据：../reports/stage14a/final/summary.json。完整报告：../reports/stage14a/STAGE_14A_REPORT.md。后续各节为历史阶段记录。

## Stage13B-4 局外构筑

日期：2026-10-14

正式入口 scenes/build_run_test.tscn。局外 Build 管理支持 8 个预设、两名已拥有普通角色、每人两个起始技能及一个可选 Trait；第三技能槽留空。共享初始牌库 12 张，每种最多 3 份。统一研究中心提供技能/Trait/Card 页。新档技能 12/36、Trait 4/16、基础卡 9/9；旧档保留原权限。后续仅 Stage14A → Stage14B → Stage15A，本次止于 Stage13B-4。

24 套 × Headless/Graphic，共 48 次完整运行通过；检查 361832 / 362539 项，Stage13B04 专项 5109 / 5126 项。最终采用结果失败、ERROR、WARNING、释放对象访问、重复信号及孤立节点诊断均为零。

正式证据：../reports/stage13b04/final/summary.json；完整说明：../reports/stage13b04/STAGE_13B04_REPORT.md。以下均为此前阶段记录；当前行为以本节为准。

## Stage13B-3 技能研究

当前主入口 scenes/research_run_test.tscn。技能实验室读取既有 36 个正式 NORMAL 技能，新档初始开放 12 项，其余每项 12 Research Point。旧档兼容开放全部正式技能；全局技能权限和犬舍角色所有权独立。研究只扩大选择，不增加永久数值。

既定五阶段路线为 Stage13B-3 → Stage13B-4 → Stage14A → Stage14B → Stage15A；本阶段之后仅剩后四阶段，不新增第六阶段。此处仅记录规划，本次未开发后续内容。

23 套测试 × Headless/Graphic，共 46 次完整运行通过。检查 356723 / 357413 项；Stage13B03 专项 3925 / 3935 项。最终采用的通过记录中，失败、ERROR、WARNING、释放对象访问、重复信号、孤立节点及运行器失败均为零；早期故障另行保留，不计入最终通过。

正式证据：../reports/stage13b03/final/summary.json；验收：../reports/stage13b03/STAGE_13B03_REPORT.md。开发止于 Stage13B-3。

以下为此前阶段验收记录；当前入口和技能权限以 Stage13B-3 节为准。

## Stage13B-2 犬舍系统

当前主入口为 scenes/kennel_run_test.tscn。犬舍使用现有 16 个 NORMAL 模板，首次初始化拥有 DOG_A、DOG_B；成功招募同步模板所有权，Run 结束后汇总角色历史。初始队伍从已拥有模板生成，局内仍使用独立 Run Member。历史只用于档案。

22 套 × Headless/Graphic，共 44 次完整运行通过；检查 352798 / 353478 项。失败、ERROR、WARNING、freed、duplicate、orphan 和 runner 失败均为零。犬舍专项 490 / 501 项；每模式 100 次重复历史提交、100 次犬舍 Save/Load、3 次独立进程重启验证。

本阶段止于普通角色所有权、档案及 Run 同步。未来解锁字段仅预留。正式证据：../reports/stage13b02/final/summary.json；完整交付：../reports/stage13b02/STAGE_13B02_REPORT.md。

以下版本内容为历史验收记录，当前行为以 Stage13B-2 节为准。

## Stage13B-0/1 验收记录（历史）

Stage13B-0/1 验收完成。21 套 × Headless/Graphic，共42次完整运行通过；检查 352308 / 352977 项，所有失败、ERROR、WARNING、freed、duplicate、orphan和runner失败均为零。Meta专项 4166 / 4179 项，每模式1000次奖励计算、1000次Save/Load、1000次重复领取拒绝及3次独立Godot进程重启验证。两模式重放同一控制样本，不能叠加为自然游玩样本。

独立MetaState、JSON恢复与原子提交、Research Point奖励、持久化去重与小型奖励面板已完成。Stage13B-0/1验收时，后续内容未开始；无研究点消费、解锁、犬舍、装备、等级或永久属性强化。最终证据 `../reports/stage13b01/final/summary.json`。

Stage13B-0/1验收时入口为 `scenes/meta_run_test.tscn`；它继承原Stage13A场景，旧玩法源码和测试场景未修改。

## Stage13A 验收记录（历史）

Stage13A 功能及最终验收通过：20 套 × Headless/Graphic，共 40 次完整运行；检查 348142 / 348798 项，失败、ERROR、WARNING、freed、duplicate、orphan 均为零。Stage13A 九分部 53808 / 53928 项。最终证据 `../reports/stage13a/final/summary.json` 与 `verification.json`。

默认 V3 八层二十四房间，另有 START/END，固定四场 Battle。满员招募支持确认换人，DISMISSED 保留历史；食物、手动配粮、Hunger/Stress、Camp、五种 Event、有限库存 Shop、主动撤退 RETREATED 和完整结算已接入既有 Run 模型。V1/V2 保留。

生命周期每模式实际完成 100 次 Battle 创建/释放、100 次 DebugClear、50 次 Restart、50 次 Camp 和 50 次 Shop 进出；1000 资源/事件种子、1000 V3 招募种子、120 地图种子、100 满员替换。两模式重放同一组控制样本，不叠加为独立自然样本。真实截图覆盖 34 类。Gate 快照保留于 `../backups/stage13a-gate*/`。Stage13A验收时Stage13B尚未开始。

## Stage13A 当前范围

Godot 4.7.2 本地测试场景。主场景为 `scenes/run_test.tscn`；本阶段不包含 SPECIAL 招募、装备、局外成长、存档、自由行走或正式美术。资源参数是首轮测试值，不据控制流程推断平衡。最终说明见 `../reports/stage13a/STAGE_13A_REPORT.md`。

## 历史版本：Stage 12C 动画与紧凑奖励（2026-10-11）

Stage 12C 增加共享 AnimationSettings、纯值 Presentation Queue 与卡牌、单位、战斗反馈适配器。支持 1× / 2× / 4× / Skip；关键动作由队列锁定输入，取消、跳过、切场和退出会清理 Tween、视觉代理与回调。逻辑先按原规则提交，视觉代理沿提交前捕获的真实 Hex 路径播放；占用、落地伤害、死亡、AP、CD、压力及 AI 不由动画驱动。

手牌固定布局，支持悬停、选中、取消、抽牌、打出、弃牌与真实洗牌反馈；抽牌堆和弃牌堆显示 DeckManager 实际数量。单位支持连续慢快慢移动、路径高亮、轻微倾斜回弹、Push / Pull、技能位移、双单位交换、行动提示、实际受击和治疗反馈。路线保持七层两节点，增加悬停、可选节点呼吸与接受选择后的确认反馈。

Skill / Card Reward 默认使用 RANDOM_THREE：合法 ID 排序后以独立奖励 RNG 无放回抽取最多三项，候选不足不补造，缓存读取与取消替换不重抽。原 SMART_SYNERGY、三份 Planner 与 Synergy 元数据保留，可在新 Run 前通过控制器显式切换；Trait Reward 保持原策略。随机奖励正面只显示名称、完整效果与必要消耗，技术信息放入不透明 Tooltip。

奖励窗口居中，最大宽 880 逻辑单位、高度不超过可用高度 75%，三张候选并排；悬停和确认有短反馈。满槽替换在确认前明确显示「尚未获得」，取消不会授予或重抽。Run 等战斗表现排空后在安全帧释放旧 Battle，并以静态视口纹理保留奖励背景；退出后的旧回调不能持久化结果。

集成专项 Headless 460 / Graphic 500 项通过，失败与全部运行诊断为零；1× / 2× / 4× / Skip 的逐步业务快照一致。完整流程采用明确标注的控制夹具，另外验证 DEBUG_ASSISTED；不据此推断自然通关率或进行自动平衡。最终验收及观察入口：`../reports/stage12c/STAGE_12C_REPORT.md`、`ANIMATION_OBSERVATION.md`、`REWARD_UI_OBSERVATION.md`；动画专项入口 `tests/stage12c_test_checks.gd`。

生命周期专项两模式各 1617 项通过：每模式普通动画完成释放 138、Cancel 25、Skip 25、Battle 创建释放 69/69、DebugClear 52、奖励进入退出 78/78、重开 30，旧运行时 WeakRef 3312 个全部释放；同相位节点、资源和设置监听稳定，零 Tween / proxy / orphan / lock。两模式重放同一控制样本，不合计为独立自然 Run。

最终十八套双模式：Headless 273,483 / Graphic 273,923 项通过，失败及ERROR / WARNING / freed / duplicate / orphan诊断全为零；Stage12C九分部2964 / 3099。权威总表 `../reports/stage12c/final/verification.json` 共36行并保留各行实际证据路径，摘要为 `final/summary.json`。123张采用PNG覆盖40类，完整文件清单与保护哈希分别见 `FILE_MANIFEST.md`、`SOURCE_AUDIT.json`。

16 NORMAL、2 SPECIAL、36 普通主动技能、16 普通特质、9 正式卡、18 遭遇、4 地图、起始 12 张牌、阵型和休息规则沿用原定义。264 个资源及规则文件与修改前 SHA-256 一致。未增加 Meta、存档、招募、商店、Boss 或程序地牢。以下 Stage 12B 及更早内容保留为历史记录。

## 历史版本：Stage 12B 分支短 Run（2026-10-09）

独立入口仍为 `scenes/run_test.tscn`。两名 NORMAL、三个主动技能槽和一个特质槽保持；16 正式模板、36 技能和 16 普通特质沿用既有数值。Short Run 采用 Route Graph V1：固定七层、每层两个公开节点，选中路径包含四场战斗与三次功能节点；节点内容由独立种子确定，不是完整程序地牢。

功能层依次为「休息 / 卡牌」「休息 / 特质」「卡牌 / 特质」。路线公开全部后续节点、敌人组成、数量、阵型和 difficulty 元数据；只有当前可达节点可进入，确认后不能回退。前三场胜利仍先发技能奖励，再返回路线；第四场胜利进入结算。

RunDeckState 保存本局共享牌库定义，实际起始为 battle_test 场景的 12 张、9 种正式卡。卡牌奖励每节点新增一张，单种最多三张；每场重建 CardInstance、抽牌堆、手牌和弃牌堆，本局获得的牌定义跨场保留。技能奖励、卡牌奖励、单特质新增或确认替换，以及 HP / Stress 损耗与休息恢复形成四条局内变化轴。

Card / Trait 三选一复用已锁定的 Complement / Bridge / Wildcard 数据，按真实机制与接收成员解释；缓存读取、切换成员和取消替换不会重抽。正式起始牌库已经包含全部九种卡，因此当前卡牌 Bridge 不会引入新机制，必须如实降为 Wildcard。MarkPrey-only → 干扰吠叫的 Bridge 仅为明确标注的受控小构筑示例，不属于正式 Run。

休息免费三选一：处理伤势恢复目标最大生命的 35% 向上取整；安抚情绪降低目标三点压力；集体休整为每位存活成员恢复各自最大生命的 15% 向上取整并降低一点压力。恢复受上下限约束，死亡成员不复活；满状态时可跳过，防止流程卡住。

开发测试入口提供「调试：一键清场」。敌人经过统一死亡、occupancy、先攻和 BattleResult 流程退出；敌人行动期间请求延至安全点执行。清场不造成普通伤害、不消费护盾或伤害特质，BattleResult、RunState、诊断和 Summary 标记 DEBUG_ASSISTED。该标签和控制夹具不代表自然通关率或难度；本阶段不自动平衡。

Stage 12B 专项已分别验证卡牌 7,106 / 7,113、特质 7,114 / 7,117、休息 139 / 144、路线界面 435 / 449、完整成长流程 364 / 368 项（Headless / Graphic），上述专项失败、ERROR、WARNING 均为零。完整成长样本实走四战、休息、特质替换、卡牌新增和技能 Add / Replace / Skip，结算保留实际路线、最终 13 张牌库与真实战斗统计。专项原始证据位于 `../reports/run-stage12b/`。

最终十七套双模式回归：Headless 270,412 项 / Graphic 270,717 项通过，最终失败、ERROR、WARNING 均零；Stage12B 十分部为 177,440 / 177,480 项。两模式各重放相同的三十五组完整 Debug Run 与三十组生命周期夹具，不能合计为七十组独立自然 Run；自然记录为零。每模式创建/释放 Battle 170/170，完成 105 功能节点、140 清场胜利与三十次相同种子重开。12A/12B 生命周期及最终退出的零孤立节点断言通过。

权威总表为 `../reports/run-stage12b/final/verification.json`，摘要为 final/summary.json；三十九张采用原生 PNG 覆盖编号 01～38，额外含卡面 1152×648，详见 SCREENSHOT_INDEX.md 与 screenshots/。项目 SourceAudit 为修改五十六、新增五十、保持四百六十七文件；元数据的旧机制与阶段前备份一致。

Meta、永久名册、永久个体、Kennel、Save、Bone、Blueprint、Recruitment、Special 招募、三至四人队伍、Food、Hunger、Trauma、商店、叙事事件、遗物、装备、Elite、Wave、Boss 和完整程序地牢均未实现。SPECIAL 保持原设计，不进入 Run 初始队伍。Stage 12A 及更早记录保留在下方；当前行为以顶部 Stage 12C 为准。

## 历史版本：Stage 12A 四场短 Run（2026-10-09）

新增独立 `scenes/run_test.tscn`，不替换 F5 主场景或原 battle_test。两只 NORMAL 从 16 个正式模板中组队，各选两个不同的正式技能和零至一个特质；第三技能槽留空。属性沿用模板，没有职业锁、测试属性预设或自动平衡。

RunState 保存本次种子、四场固定路线、成员 HP / Stress / 生死和三技能构筑。成员使用独立 run_member_id；template_id 只指属性模板，persistent_dog_id 保持空。每场创建新的 Battle Runtime：AP、CD、Status、Action Memory、Trait 次数、临时物体和共享牌库重置；HP、Stress、技能、特质和死亡跨场保留。单人可继续，全灭失败。

前三场胜利后选择存活成员，再从现有 SkillOfferPlanner 的同一份 Complement / Bridge / Wildcard 候选中选技能；回退角色如实显示。空槽新增，满槽确认替换，可取消或跳过，无补偿、背包或资源模板改写。切换成员、取消和重复读取复用缓存。第四场胜利直接显示只读结算。

Route、Reward、Battle 分域派生种子。放弃需确认并保存当前战斗纯值快照；相同种子或新种子重开均返回组队，恢复起始配置并清空本次数据。RunDiagnostics 聚合实际事件，未完成战斗贡献事实而不计通关。

最终 16 组双模式验收：Headless 92,937 项 / Graphic 93,202 项；最终失败、ERROR、WARNING、退出清理 orphan node 均为 0。100 固定种子的控制夹具完成 390 场战斗、290 次下一场转换和 30 次重开；该样本不代表自然胜率。生成 33 张原生截图；关键画面核对中文，1152×648 / 1280×800 通过控件可操作检查。

现有 36 技能、16 普通特质、两个 SPECIAL、9 敌人、18 遭遇、4 地图和旧场景继续通过回归。原资源、旧场景与 project.godot 哈希保持。编辑器快速退出时原 FunPlay 插件的对象/资源残留可在未修改备份复现，游戏运行验收日志为零错误警告。

Meta、永久名册、永久个体、Save、Bone、Blueprint、Skill Unlock、Trait / Card Reward、Food、Hunger、Trauma、Recruitment、Special 招募、Boss 和程序生成地图均未实现。报告及最终证据见 `../reports/run-stage12a/`。

## 历史版本：Stage 11E 普通角色与技能生态（2026-10-08）

NORMAL 没有职业；模板只决定属性底盘，技能决定战斗定位。Skill Family 与 Synergy Package 只组织内容，不限制装备。Synergy 来自共享机制。未来 Run 候选在构筑连贯性 Coherence 与探索 Discovery 之间平衡，不能纯随机。

NormalCharacterCatalog：16 个正式模板，原 A/B 加 14 犬种；新增模板默认三空槽、无特质。NORMAL_LIBRARY：36 技能、六 Family 各 6；16 Trait，仍是三技能加一特质。SPECIAL 两角色固定配置、规则与嗜血嗅觉保持。

CombatActionMemory / CombatConditionData 提供实际行动记忆和通用条件。新增稳固 BRACED、鼓舞 INSPIRED、扰乱 DISRUPTED、交换、链式目标、击杀进占与生命周期受控的临时壁垒。预览与执行共享规则且不污染 Runtime。

F6 默认战斗 A/B 与场景不变。「普通角色构筑」及沙盒 Scene15 支持模板、技能、Trait、联动观察和固定 Seed 候选模拟；应用整局重启，不热切换。稳定队伍槽与模板 ID 分离，同犬种可使用不同构筑。

正式 Run、Skill Reward Screen、Skill Unlock、Meta Progression、Permanent Roster、Kennel、Individual Dog、Save、Food、Trauma 尚未实现。SkillOfferPlanner 仅为未来接口；没有虚构奖励或持久个体。

验证：全部 15 组两模式通过，Headless 84755 项、Graphic 84987 项；失败、ERROR、WARNING、退出清理 orphan 均为 0。详细报告见工程外 reports/battle-stage11e/STAGE_11E_REPORT.md。

## 历史版本：Stage 11D 特殊角色框架（2026-10-07）

NORMAL长期设计为自由构筑的永久个体路线：5项核心属性 + 3主动技能 + 1特质，18正式技能/8特质/4测试属性预设保持，无职业、Family、角色ID或属性门槛；永久名册生命周期尚未实现。SPECIAL是固定身份、固定配置、特殊规则优势与严重公开代价的Run-bound路线，不是更高稀有度NORMAL，也不进入普通构筑库。

SpecialCharacterProfileData保存固定技能/特质、优势/负面规则、获取与持久化策略；SpecialRuleResolver按RuleType执行BATTLE规则，Runtime属于单位实例。两正式原型均为DEBUG_ONLY、RUN_BOUND；保留未来解锁字段，不查询账号或伪造解锁系统。

重型獒犬：HP50、攻击5、敏捷1、法术0、沉着8、AP3、移动1；固定护卫/守住阵线/猛撞，巨躯仅免疫Push/Pull，复合伤害仍生效，Rooted仍阻止主动移动。食物×3仅未来Run元数据。

血猎犬：HP10、攻击8、敏捷8、法术0、沉着1、AP3、移动3；固定背刺/扑袭/处决与嗜血嗅觉。压力≥4公开危险，自身回合结束武装，下一自身回合开始、玩家控制前尝试相邻友军攻击。提前减压至4以下取消；按HP比例/绝对HP/稳定ID选人，可能真实杀死队友，无随机数或自动追击。

battle_test默认A/B保持；右上入口进入Scene16特殊角色实验室。重开、切矩形图、切遭遇保留调试配置，重建HP/AP/CD/Stress/Status/Trait/规则Runtime与诊断。旧15个场景顺序保留。

十四套双模式最终验收：Headless 7,599 项、Graphic 7,783 项；Stage11D 专项 412/445 项，失败、Parser/ERROR/WARNING 均为 0。独立数据校验 81 项通过；四个入口两种模式启动均通过。专项33张原生截图完成接触图核对和关键画面原尺寸检查，中文及所需字形正常，固定配置行不与手牌重叠。

115项保护资源与原场景/项目设置哈希保持。首轮失败日志保留，报告、事实观察、文件清单和截图位于 ../reports/battle-stage11d/；修改前备份位于 ../backups/before-stage11d-20261006-225831/。

Food、Hunger、Run、正式Special招募、Meta Unlock、Kennel、Permanent Roster、Permanent Death、Run结束离队、Trauma、Save尚未实现。本阶段只建立数据契约、战斗规则和调试入口；RUN/META元数据不会影响当前战斗。

以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## 历史记录：Stage 11BC 构筑与缩放（2026-10-06）

NORMAL保持3主动技能+1被动特质。六Family十八正式技能、八特质，无职业、角色ID或属性门槛。统一Scaling贡献求和后floor；预览/执行共享计算。沉着每5点抵消1 incoming Stress，原Panic保持；TraitRuntime独立，事件标记防递归。

四旧角色卡取消A/B绑定，机械字段及共享牌库不变。正式A/B属性/默认装配、旧技能、敌人/遭遇/地图与项目设置保持。

普通F6战斗与沙盒共享构筑实验室：四测试五属性、技能/特质草稿；应用完整重启，重开/切图/切遭遇保留配置并清Runtime。24矩阵+4Off-build共84次技能执行通过，无自动平衡。

最终13套双模式：Headless 7183项、Graphic 7334项；11BC专项1392/1422项，最终失败/Parser/ERROR/WARNING均0，Orphan Node=0。30张中文截图及四入口双模式启动通过。精神图形首轮限时失败/超时，独立复跑236项通过，失败记录保留。报告/观察/日志/文件清单位于 ../reports/battle-stage11bc/。

Special/固定技能/代价、正式Roster、永久个体、Level/XP、装备、解锁、存档和Meta Progression均未实现。以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## 历史记录：Stage 11A 角色架构与通用技能配置（2026-10-05）

Dog A 与 Dog B 均属于 NORMAL Character。普通角色由 CharacterStats 与 CharacterLoadout 构成，没有逻辑职业限制；SPECIAL 仅保留类型边界，尚无特殊角色或专属规则。

CharacterStatsData 保存 max_hp、attack_power、agility、spell_power、composure。agility 接管现有 Speed 语义；旧 speed 与 attack_damage 读取接口分别映射敏捷与攻击力。法术强度、沉着当前均为0，只保存数据，不参与伤害或压力公式。A 保持生命12、攻击4、敏捷4、AP3、移动2、普攻射程1；B 保持生命8、攻击2、敏捷6、AP3、移动3、普攻射程2。

普通角色拥有三个主动技能槽和一个独立特质槽。四个原有技能可由任意 NORMAL 角色装备，Family 只作分类。默认 A 为护卫／猛撞／空，B 为标记猎物／救援步／空，双方特质为空；技能数值和默认战斗体验保留。空槽合法，重复、未知技能、超过容量或不支持的角色类型会被拒绝。

普通 F6 战斗右上角与机制沙盒工具栏均提供「角色配置」。配置只修改草稿，点击「应用配置并重新开始战斗」后重建整局；切图、切换遭遇和重新开始均保留配置，同时重置战斗运行状态。沙盒新增第15个角色架构实验室，原14个战局顺序保留。

HP、AP、冷却、压力、状态和位置属于单位实例，不写回共享定义、技能或默认配置资源。角色专属卡牌限制继续保留，标记为 **Character-specific Card Design = Legacy Design Debt**，等待后续 Skill / Card Boundary Review。共享牌库、手牌容量、九种敌人、十八种遭遇、四张地图和阵型规则保留。

最终十二套双模式回归：headless 5755项、graphic 5876项通过，失败/ERROR/WARNING均0；Stage11A专项182/195项通过，13张中文截图正常。旧沙盒图形首轮截图等待超时，独立复跑174项通过，首轮记录保留。验收报告、日志、截图及结果位于 `../reports/battle-stage11a/`；备份位于 `../backups/before-stage11a-20261005/`。Skill Scaling、Trait Library、Special Character、Skill Library Expansion、Character-specific Card migration、Level / XP、Meta Progression 均未实现。以下保留历史阶段记录。

2026-10-05 验收完成：11组双模式回归，headless 5569项、graphic 5677项，失败/ERROR/WARNING均为0；36组遭遇配置、28组沙盒配置与30次切图通过。最终报告和17张截图位于 `../reports/battle-stage10d/`。 沙盒出生解析先合并地形/物件覆盖，墙、箱、尖刺覆盖均有回退测试；鼠标测试统一等待系统定位事件入队。

## 历史记录：Stage 10D 矩形战场与阵型部署（2026-10-03）

普通 `scenes/battle_test.tscn` 按 F6 默认加载 06「暗影小队」与 Rect Expanded。新增矩形小图9×7（63格）和大图13×9（117格），两张 Legacy 地图保留。地图采用 pointy-top odd-r 排列；战斗内部继续使用 axial，负 q 是合法坐标，距离、BFS、LOS、范围与推拉算法保持原样。

地图资源定义玩家区、中立区、敌方区与职责槽位。18种遭遇全部使用阵型和出生职责；敌方出生只在敌方区，阻挡或尖刺触发确定性回退，无足够合法格时加载失败并保留当前战斗。正常配置不允许回退中立区。阵型仅决定出生，不限制后续 AI。

普通战斗、遭遇实验室与机制沙盒共用四张地图。机制沙盒保留 Legacy 专项夹具；选择矩形地图时重新部署到双方区域，因此原先紧邻目标的专项操作需要先接敌。基础属性、卡牌、技能和AI未调整。顶部「部署区」默认关闭，开启后显示 P/N/E 区域与 F/M/B/FT/FB 槽位，悬停显示 axial 与列行。

验收记录：`../reports/battle-stage10d/verification.json`；报告与事实观察见同目录 `STAGE_10D_REPORT.md`、`FORMATION_OBSERVATION.md`。备份：`../backups/before-stage10d-20261003/`。Wave、Elite、Boss、Roguelike Run 尚未实现。以下为历史记录，旧阶段关于矩形前置缺失、静态出生点及默认地图的说明不再代表当前版本。

## 历史记录：Stage 10BC 精神战斗与敌人生态（2026-10-03）

战斗拥有九种基础敌人：步兵、守护者、暗影刺客、咒术法师、战争号令者，以及恐惧低语者、锁链看守、腐疫喷吐者、猎手。普通 `scenes/battle_test.tscn` 与遭遇实验室共用十八种 Encounter；默认仍为 06「暗影小队」。顶部选择 09—18 后点击「加载遭遇」即可观察新敌人，原遭遇 01—08 与玩家、旧敌人基础数值保留。

每个小狗独立拥有战斗内压力 `stress=0 / max_stress=6`，敌人没有压力。ADD_STRESS 不修改生命，不受虚弱、易伤、掩体或护盾影响，也不消耗护盾；治疗不减少压力。达到6时施加一次恐慌并回落3；恐慌存在期间压力上限5，不叠加。下一次自身回合开始少恢复1 AP、最低0，不改变 max_ap；实际消费后在该自身回合结束移除。自身回合中获得恐慌仍等待下一次自身回合。重开与切图恢复遭遇或实验室初始压力，不保存至战斗外。

| 新敌人 | 生命 / 速度 / 移动 | 普攻伤害 / 射程 | 核心行动 |
| --- | --- | --- | --- |
| 恐惧低语者 | 9 / 5 / 2 | 1 / 2 | 低语：射程4、无视LOS、压力+2；梦魇：射程3、压力+2，行动前压力≥3时再施加虚弱 |
| 锁链看守 | 14 / 3 / 2 | 2 / 1 | 铁钩：射程3、需要LOS、沿现有六边形直线完整拉2格；锁链束缚：射程2、定身，冷却2 |
| 腐疫喷吐者 | 8 / 4 / 2 | 1 / 3 | 腐疫喷吐：射程4、需要LOS、半径1，对范围内小狗各造成1基础直接伤害并施加虚弱 |
| 猎手 | 7 / 5 / 2 | 2 / 4 | 先瞄准、下次自身行动狙击；两者射程6、需要LOS，狙击5基础直接伤害 |

猎手的瞄准目标ID与状态保存在敌人实例。狙击始终尝试原目标；目标死亡、超出射程或LOS阻挡时公开失败原因，消耗本次行动并清除瞄准，不重新选人或换招。狙击成功复用原伤害修正。铁钩复用Pull、定身与最终落点尖刺结算；范围威胁标记与腐疫实际命中共用 Radius Pattern。

目标优先级新增压力比例、未恐慌、范围命中数、危险拉拽落点、拉拽后近战友军邻接数、视线可达六类上下文特征，继续先过滤合法目标、加权求和和稳定同分排序。预览及评分不改变压力、状态、位置、木箱或瞄准。意图动态刷新、自身回合锁定、锁定执行来自同一数据；侧栏公开压力/恐慌、拉拽落点、命中人数、狙击状态与选择原因。

原沙盒战局1—10保留，新增11精神、12位置控制、13范围压力、14猎手实验室；11提供压力0/3/5预设，13提供聚集/分散站位，按钮均完整重开。诊断记录实际压力、恐慌AP损失、铁钩落点、范围命中和狙击结果；协同只记录事实，不自动调平衡。不需要第三方插件。

**Rectangular Battlefield prerequisite missing。** 当前仍是 pointy-top axial 的9×7 / 13×9有界平行四边形，尚无矩形边界或 Spawn Slot / Role。新遭遇暂用合法静态 axial 出生点，矩形前置阶段完成后需要迁移；既有 distance、BFS、LOS、Pattern、Push/Pull 数学保留。

验收：十组无界面1626项、图形1717项全部通过，最终ERROR/WARNING均为0；编辑器导入及三个入口两模式启动成功，保存14张专项截图。结果与日志：`../reports/battle-stage10bc/verification.json`。完整报告：[STAGE 10BC REPORT](../reports/battle-stage10bc/STAGE_10BC_REPORT.md)；事实观察：[ENEMY ECOLOGY OBSERVATION](../reports/battle-stage10bc/ENEMY_ECOLOGY_OBSERVATION.md)。修改前备份：`../backups/before-stage10bc-20261003/`。Wave、Elite、Boss、Persistent Sanity、Trauma、Roguelike Run 均未实现。下文保留阶段历史；当前行为以文档顶部 Stage 12C 为准。

## Stage 10A 遭遇与目标优先级历史记录（2026-10-02）

普通 `scenes/battle_test.tscn` 与新增 `scenes/combat_encounter_sandbox.tscn` 共用 EncounterData、EncounterManager 和战斗控制器。普通 F6 默认加载 06「暗影小队」；顶部可选择八种遭遇、加载、重开、切换紧凑/扩展战场并查看目标评分。敌人类型及出生点来自遭遇资源，场景 EnemyA—D 节点保留为可复用节点，未参与的节点隐藏且不加入占用或先攻。

EncounterData 只保存定义；HP、状态、冷却和意图属于每次新建的战斗。加载前检查职业、地图、出生点、阻挡和重叠，非法配置不替换正在运行的战斗。加载使用遭遇默认地图，重新开始保留当前地图，切图保留当前遭遇。difficulty / optional_level 仅作元数据，不缩放数值。

目标选择共用 TargetPrioritySystem：先筛选当前技能合法目标，再对生命损失比例、基础伤害、行动点、无护盾、远程后排、距离六类特征加权求和；同分按稳定顺序。四职业仍决定技能优先级，目标排序不再分散在职业脚本。权重在 EnemyData 引用的 TargetPriorityRule 资源中配置。

动态预览 → 自身回合锁定 → 原执行器结算流程保留。目标原因和候选分数保存在 EnemyIntent 中，锁定时深复制；侧栏及评分窗口读取这份数据，执行阶段不重新选目标。中文界面通过真实图形截图与字形检查验证。

原沙盒「10 · 敌人职业实验室」保留；新增入口标为「10A · 遭遇实验室」，避免覆盖旧战局编号。旧主场景/F5、角色、技能卡牌、先攻、地形与战斗结算未改变。

验收：九组无界面检查 1404 项、图形检查 1481 项全部通过；三个入口分别通过无界面和图形启动，编辑器导入成功，ERROR/WARNING 均为 0。完整报告与文件清单：`../reports/battle-stage10a/STAGE_10A_REPORT.md`。停止于 Stage 10A；Wave、Boss、奖励和 Roguelike 地图均未实现。以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## Stage 9 敌人职业基础记录（2026-10-02）

新增守护者、暗影刺客、咒术法师、战争号令者；原基础敌人保留为步兵 Grunt。EnemyData 保存基础属性、角色和技能优先级，EnemyAbilityData 保存一次行动的费用、射程、目标、效果、冷却和意图类型。四个轻量策略各自返回统一 EnemyIntent，不使用行为树。

流程继续为动态预览 → 自身回合开始锁定 → 验证并执行 → CombatEffectResolver 结算 → 刷新。新增 DEFEND/BUFF/DEBUFF/CHASE；技能名、目标、移动目的地和预览效果来自同一意图，锁定后不改招。伤害、治疗、状态及位移均使用原效果结算器。

状态支持按受影响单位的自身回合指定时长。狂怒给予直接伤害 +1、持续 2 回合；咒术虚弱持续 2 回合，束缚持续 1 回合。敌人护卫到受保护者下一次自身回合结束或被伤害消耗，现有玩家护盾仍只被直接伤害消耗。暗影步最多 3 格，可穿单位，不能穿墙/木箱，也不能停在占用格。

普通 `scenes/battle_test.tscn` 直接配置守护者、暗影刺客、咒术法师、战争号令者，打开后按 F6 即显示四职业战斗。默认扩展地图，切到紧凑地图后仍保留四职业；地图 default_spawns 保存六个合法出生点，双方距离适合在几回合内交战。四种职业资源与沙盒战局10共用，不另建战斗逻辑。

沙盒“10 · 敌人职业实验室”继续使用原扩展地图测试布局和种子64。旧三步兵阵容作为明确的回归测试夹具保留。EnemyUnit 未指定 enemy_data 时仍支持旧基础属性；地图 enemy_type 可覆盖场景节点的职业配置。

玩家技能、牌库、AP、基础数值、先攻公式与 Stage 8B 地形规则保留。职业系统验收见 `../reports/battle-stage9/STAGE_9_TEST_REPORT.md`；普通入口调整验收见 `../reports/battle-stage9-entry/STAGE_9_BATTLE_ENTRY_REPORT.md`。停止于 Stage 9，不包含 Boss 或地牢推进。以下章节为历史记录。

## Stage 8B 记录（2026-10-02）

普通战斗与沙盒战局 1—9 统一使用 BattlefieldManager 的紧凑/扩展地图目录。切图完整替换战斗实例，清空运行时生命、状态、冷却、手牌、弃牌、选择、意图、物件和占用；配置检查在替换前完成。普通场景保留新实例为 SceneTree.current_scene。默认地图：普通战斗与战局 8 为扩展，其余沙盒为紧凑；旧战局原紧凑布局保留。

攻击视线使用 axial → cube 直线采样与舍入。墙和木箱阻挡中间格，单位、地板、尖刺与掩体不阻挡。普攻、速射、标记猎物需要视线，干扰吠叫不需要。木箱作为普攻目标时不阻挡自身端点。

TargetPattern 支持单体、半径、六方向直线。战局 9“战术几何”提供 A 专属调试技能：地面猛击（2 行动点、自身半径 1、敌方伤害 2）与直线试攻（2 行动点、长度 3、敌方伤害 2）；复用统一伤害结算，只支付一次费用。直线在墙/木箱前截断，单位不截断。

掩体可通行；目标站在掩体且实际距离至少 2 格时，直接伤害 -1。结算顺序为虚弱 → 易伤 → 掩体 → 防护，环境伤害保持独立。动态敌人预览、敌人自身回合锁定快照继续使用；威胁标记显示当前意图的攻击区域或移动目的地。

普通固定种子在牌库未单独指定种子时同步到牌库；先攻和洗牌仍各用独立随机数生成器。角色、现有技能/卡牌和敌人基础数值、尖刺伤害、先攻公式均保持原样。

运行步骤、最终检查与限制见 `../reports/battle-stage8b/STAGE_8B_TEST_REPORT.md`。本阶段停止于战术几何，不包含敌人职业、复杂 AI 或高度系统。下文保留历史阶段记录；当前规则以文档顶部 Stage 12C 为准。

## Stage 8A 记录（2026-10-01）

普通 `scenes/battle_test.tscn` 默认使用 13×9、117 格扩展战场。地图由 BattlefieldData 定义，地板、墙壁、尖刺由 TerrainData 定义。木箱是独立场景物件，不是单位；普通攻击可破坏，破坏后释放路径并刷新敌人意图。

全部移动效果统一在最终落点结算尖刺的 2 点环境伤害。环境伤害不受虚弱、易伤、防护影响，不消耗防护；直接伤害沿用第七阶段规则。角色、技能、现有卡牌数值均保持原样。

沙盒新增战局 8“地形基础”，支持紧凑/扩展战场切换并完整重启。出生点和紧凑图地形覆盖属于战局资源，不改变地图默认出生点。战局 1—7 原有布局保留，禁用切图。牵引仅加入战局 8 牌库。

验收记录见 `../reports/battle-stage8a/STAGE_8A_TERRAIN_TEST_REPORT.md`；原始测试记录见同目录 `verification.json`。本阶段不包含 LOS、AoE、掩体或地形移动费用。


## 第七阶段角色战斗身份（2026-09-29）

普通 battle_test 与七个沙盒战局共用 characters/data/dog_a.tres、dog_b.tres。角色基础属性、稳定 ID 和固定技能只在这两份 CharacterData 中配置；Scenario 只覆盖位置、当前 HP/AP 和初始 statuses。不要再复制基础属性到多个场景。

| 角色 | HP / AP | 速度 / 移动 | 普攻伤害 / 范围 | 固定技能 |
| --- | --- | --- | --- | --- |
| A | 12 / 3 | 4 / 2 | 4 / 1 | 护卫、猛撞 |
| B | 8 / 3 | 6 / 3 | 2 / 2 | 标记猎物、救援步 |

新增七种有序 Effect（伤害、治疗、自身移动、目标移动、推、拉、状态）和四种 Status（易伤、虚弱、护盾、定身）。控制器在整个动作后统一刷新意图/UI。技能不进入牌库，使用自身 AP 与冷却；冷却只在技能拥有者自身回合开始递减。易伤/虚弱/定身持续到下一次自身回合结束；自身回合中施加时保留到随后一次自身回合结束。护盾在下一次直接伤害后消耗，即使伤害变为零。

新增 A 专属重咬、站稳；B 专属速射、干扰吠叫。限制使用稳定角色 ID；速射对易伤目标实际费用为0，可在0 AP时使用。团队共享手牌、每轮开始补至5张、单位换回合不抽牌保持不变。普通入口和战局6/7使用12张混合牌库，旧1～5战局保留10张原牌库。

在Godot打开 scenes/combat_sandbox.tscn 后F6，选6体验标记→重咬、猛撞→速射，选7体验保护和换位。普通 scenes/battle_test.tscn 同样具有技能、状态和角色牌。F5仍为原主场景。

验收：无界面571项、图形612项全部通过；七战局完整运行，新6/7各重启10次且无孤立节点增长；中文截图、旧Timer重启检查正常。最终报告：../reports/battle-stage7/STAGE_7_COMBAT_TEST_REPORT.md。未自动平衡、未修改基础数值、未扩展下一阶段。

## 历史阶段记录

以下为之前阶段的事实记录；当前配置入口和规则以文档顶部 Stage 12C 为准。

## 当前修订：运行入口统一（2026-09-29）

scenes/battle_test.tscn 与 scenes/combat_sandbox.tscn 的角色基础属性现已统一：A 为 HP12/AP3/速度4/移动2/普攻4/射程1；B 为 HP8/AP3/速度6/移动3/普攻2/射程2。两者均可打开后按 F6 运行。普通场景不再保留旧角色数值。空闲时手牌上方显示 A/B 属性对比，卡牌目标、悬停查看及合法攻击预览仍优先显示操作信息。

后续修改约定：通用角色、规则与界面调整必须同步检查普通战斗和全部沙盒战局。普通场景在 HexGrid/DogA、DogB 检查器修改属性；沙盒在 sandbox/scenarios/*.tres 的 player_setup 修改对应字段。sandbox_test_checks.gd 比较两入口的最大生命、最大行动点、速度、移动、伤害、射程与攻击费用，禁止无意漂移。位置、地图、敌人编组、种子及调试初始受伤状态属于战局配置，不要求相同；有意改变基础属性的实验需同步说明测试预期。

本次实际运行：战斗 54/60、卡牌 91/99、先攻 56/60、沙盒 162/174 项（无界面/图形），均通过；两个普通场景入口直接启动成功。报告和最新截图位于 ../reports/entry-unification-20260929/。第六阶段早期报告中“普通场景保留旧数值”仅为历史记录，由本次修订取代。

2026-09-29 交付复核：第六阶段测试报告与 verification.json 已生成于 ../reports/battle-stage6/。本次核对的是 2026-09-24 的实际运行结果；无界面 345 项、图形 374 项全部通过，两种模式观察数据一致。未新增玩法或调整数值。

## 当前开发入口：第六阶段战斗沙盒（2026-09-24）

第六阶段新增可重复战局、两只小狗基础属性原型和轻量战斗诊断。第五阶段的单单位回合、每轮隐藏骰先攻、动态意图、共享牌库规则保持不变。2026-09-29 起，普通 battle_test.tscn 与沙盒使用一致的 A/B 基础属性。

### 启动与操作

Godot 打开 project.godot，双击 scenes/combat_sandbox.tscn，按 F6。沙盒运行窗口为 1280×800，不修改项目全局窗口配置。顶部下拉框立即切换战局；修改固定种子开关/数值后点击“重新开始”。“战斗统计”“事件日志”可随时查看，胜利/失败后自动显示统计，关闭后可重开。F8 停止；F5 仍启动原 main.tscn。

当前小狗可移动、攻击、使用全部现有卡牌；悬停其他单位查看生命、速度、移动、攻击和行动点，不转移控制。普通范围仍需点击当前小狗才显示。卡牌模式保留自己的目标提示，合法普通攻击目标保留伤害预览。

### 五份 Resource 战局

配置位于 sandbox/scenarios/；选中 .tres 可在检查器修改。player_setup/enemy_setup 为属性字典列表，配置不写死在 BattleController 中。

| 资源 | 测试内容 | 默认种子 |
| --- | --- | --- |
| ap_decision.tres | 邻近敌人和远敌，分配移动/普攻/出牌 AP | 64 |
| action_vs_card.tres | 普攻与打击、普通移动与冲刺均有合法目标 | 64 |
| intent_manipulation.tres | A 从 (2,2) 到 (1,2)，B 从 (3,3) 到 (1,4)，观察目标切换 | 64 |
| shared_hand.tres | A 先行动，B 初始生命 5/8；五种起手牌由全队共享 | 64 |
| initiative.tres | A/B 速度 4/6，敌人速度 5/4/3，观察统一先攻 | 12345 |

种子 64 由现有速度+1d6 规则得到开局 A→B→敌人 A→B→C，没有强制队列或速度保证。每次重开重新创建两个局部 RNG；固定配置/种子复现先攻与牌序，关闭开关则随机。起手和指定抽牌顺序属于显式测试配置，所以随机模式仍保留这些指定牌。

### 角色属性与配置入口

| 属性 | 小狗 A | 小狗 B |
| --- | --- | --- |
| 最大生命 | 12 | 8 |
| 最大行动点 | 3 | 3 |
| 速度 | 4 | 6 |
| 普通移动距离 | 2 | 3 |
| 普攻伤害 / 范围 | 4 / 1 | 2 / 2 |

A 生命和单次普攻伤害较高；B 速度、移动距离与普攻范围较大。没有被动、专属牌或职业限制，不据此给出强弱结论。打击仍为 1 AP/4 伤害，冲刺仍为 1 AP/3 格。

每份 .tres 的 player_setup 中，id 为固定唯一编号，display_name 为中文名，hex 为轴向位置；max_hp/hp、max_ap/ap、speed、move_range、attack_damage、attack_range 控制对应数值。enemy_setup 使用同名字段但无 AP。hp 必须在 1..max_hp，ap 必须在 0..max_ap；非法/重叠位置在重开前提示错误并保留当前战斗。

调试初始 AP 仅覆盖各小狗第一次回合；之后仍按第五阶段规则恢复 max_ap。设置初始 HP 不会产生受伤统计。地图为 columns/rows/hex_size，obstacles 为不可通行 axial 格列表。starting_deck 是卡牌 ID 列表；starting_hand 是调试起手（最多五张）；draw_order 是剩余牌中下一张先抽的顺序。空出的起手槽在正常 RoundStart 补齐；牌数不足安全停止。所有调试牌从现有实体实例中重排，不复制卡牌。通用卡牌数值仍位于 cards/data/*.tres，本阶段未修改。

### 诊断口径与安全重开

BattleController 只发出可选 combat_event 数据，不依赖沙盒或诊断类。CombatDiagnostics 保存编号、名称、数值与坐标，不持有 Node/CardInstance；每次重开新建统计对象。只统计成功动作，失败目标、取消、hover 不计数。普通移动、普攻、出牌互斥；冲刺/战术步/推击都只算卡牌。

AP 按移动/普攻/卡牌分别累计；每个小狗回合记录起始、花费、剩余及结束类型（主动/死亡/终局），零费牌出牌次数加一但支出为零。回合数为实际开始的轮数，单位回合数为实际开始次数；轮末手牌在补牌前记录，终局中断轮单独标记。

伤害和治疗取实际 HP 差值，过量伤害/治疗不计超出部分。效果结算入口负责普攻/卡牌效果分类；damaged 信号仅记录各单位承受的伤害，不再次累加输出伤害。死亡后统计保留。

意图比较类型、目标稳定编号及有效目的地/伤害：MOVE 比较 target_hex，ATTACK 忽略无意义的默认格字段；完全相同不计数，首次建立不计变化。目标编号变更同时计入意图变化和目标变化。每轮完整顺序以安全数据保存，正式战斗 UI 与统计不显示 Roll/Total。

“模拟先攻 ×1000”使用独立 RNG 和原 InitiativeEntry 排序，记录当前存活单位首位次数/平均位置，不消耗战斗随机数、不改变队列或回合。事件日志记录移动起止、卡牌效果、意图前后内容与回合剩余 AP，不按帧输出。

重开先 shutdown 撤销旧输入及回调序号，再释放整个旧战斗、子节点、牌库和统计，随后从 Resource 创建新实例。胜负结算增加幂等保护，避免重复冻结统计。未新增存档、奖励、外层地图、状态效果或自动平衡。

### 第六阶段验收

Godot 4.7.2：无界面沙盒 152 项、原回归 193 项；图形沙盒 164 项、原回归 210 项，均通过。五个场景跑完实际战斗，另验证失败流程；10 次连续重开旧实例释放，孤立节点 0→0；敌人 Timer 等待期间重开后无旧行动。补验起始 HP/AP、非法配置、中文字体、真实鼠标、两格普攻、零费卡、过量效果和统计去重。

完整观察数据与统计口径见 ../reports/battle-stage6/COMBAT_TEST_REPORT.md；最终 JSON/截图/日志见同目录。资源导入使用恢复模式隔离既有插件，普通沙盒入口也已直接运行。当前验收范围无未解决错误；中文依赖本机微软雅黑或 Noto Sans CJK SC，其他系统字体和更小窗口未全面验收。

旧图形测试的 0.05～0.15 秒观察夹具在低帧率时过短，已将相应测试等待延长至 1 秒；游戏等待仍为 0.4 秒。旧文档以下保留为阶段历史，沙盒角色配置以本节为准。

## 历史记录：第五阶段统一先攻（2026-09-24）

当前只有一套 Initiative Queue。下方第二至第四阶段说明保留为历史记录，其中阵营大回合、全队恢复 AP、每个玩家回合补牌、全队敌人快照和自由切换单位规则均已废弃；当前操作以本节为准。

### 运行与操作

Godot 4.7.2 打开 project.godot，双击 scenes/battle_test.tscn，按 F6。F8 停止，F5 仍运行原 main.tscn。顶部显示本轮顺序，青色单位外圈表示当前行动者；敌人可能先行动。

小狗自己的回合自动获得逻辑控制权，但不自动显示普通范围。点击当前小狗后可普通移动/攻击，也可直接选牌。点击另一只小狗不能转移控制，急救可把它作为治疗目标。结束按钮仅结束当前单位。AP=0 不自动结束，仍能使用零费战术步。

### 轮次、排序与权限

BATTLE_SETUP → ROUND_START → PLAYER_UNIT_TURN / ENEMY_UNIT_TURN → TURN_TRANSITION → 下一单位；队列耗尽才新建下一轮。全敌人/全小狗死亡分别进入 BATTLE_WON / BATTLE_LOST。

每轮为每个存活单位生成 InitiativeEntry，独立 RNG 各投一次隐藏 1d6，总分为 speed + hidden_roll。按总分降序、速度降序、稳定出生编号 stable_order 升序排序，不重投平局。当前轮不重排，下一轮才重掷。UI 只展示名称、完成/当前/阵亡状态和公开速度，骰点与总分仅保存在逻辑数据及可关闭的调试日志。

current_acting_unit 是唯一权限来源；selected_unit、selected_card 和 _actions_revealed 仅管理交互。所有输入与卡牌入口都验证当前行动者。小狗回合开始只恢复自身 AP，普通范围须主动点击才显示。

end_current_unit_turn 是唯一结束入口，先进入 TURN_TRANSITION 再 deferred 推进，重复按钮被状态拦截。turn_serial 为每次单位回合编号，敌人 Timer 和延迟推进都复核编号，避免旧回调影响下一单位。

### 意图、共享手牌与死亡

每次有效移动、伤害、攻击、推击、治疗、死亡、占用或地形变动统一刷新敌人动态预览。hover、选人、取消不刷新。敌人自己回合开始时最终刷新，然后仅复制自身 intent 为 current_enemy_action_snapshot；显示和执行读取同一副本，其余敌人仍为预览。非法攻击/移动失败，不临时换目标。

reserved_hexes 先按本轮队列规划当前/尚未行动敌人，再把已行动敌人按速度降序、stable_order 升序排后。后者标记为“已行动”，下一步仅是预测，不提前建立下一轮顺序。预留不修改真实占用，也不阻止玩家合法移动。

只有 ROUND_START 将唯一 DeckManager.hand 补到五张。A 用两张后 B 本轮只有剩余三张；未用牌保留，下一轮补齐。抽牌 RNG 与先攻 RNG 独立，原五种卡牌、实例、弃牌洗回和 BFS 不变。

死亡释放 occupancy、隐藏单位并移出存活集合，本轮队列条目保留，到达时跳过，避免下标错位。当前行动者死亡也走统一推进。终局清空当前行动者/目标/快照/高亮并使序号失效，挂起的 Timer 不再推进。未来召唤约定下一轮加入，本阶段未实现召唤。

已删除旧 PLAYER_TURN、ENEMY_TURN、_begin_player_turn、end_turn 和 enemy_turn_plan 的运行实现；不同时维护两套回合系统。

### 修改速度与重复测试

在 battle_test.tscn 检查器选择 HexGrid 下的节点修改 Speed。当前场景值为 DogA=4、DogB=6、EnemyA=5、EnemyB=3、EnemyC=4；两只小狗的属性均由场景显式覆盖脚本默认值，并与沙盒战局同步验收。

BattleTest 根节点 Debug Fixed Seed：-1 随机，42 等非负整数可复现相同单位配置的每轮先攻。DeckManager 的 Shuffle Seed 独立控制洗牌；要整场重复可将两者同时固定。Debug Events 开关控制日志；Enemy Turn Delay 默认 0.4 秒。

玩家 max_hp/max_ap/move_range_per_ap/attack_range/attack_damage 在 test_unit.gd 导出，敌人 max_hp/move_range/attack_range/attack_damage 在 enemy_unit.gd 导出；均可逐节点覆盖。初始位置为 hex_coordinate，棋盘尺寸/格子大小在 HexGrid，卡牌属性在 cards/data/*.tres。

### 当前验证与限制

实际 Godot 4.7.2 无界面及图形模式运行三组测试：battle_test_checks、card_test_checks、initiative_test_checks。覆盖完整合法胜利/失败、先攻与平局、固定种子、权限/AP/补牌、五种卡牌、动态预览、独立快照、死亡跳过、重复推进和过期 Timer。最终计数、日志和实际截图见 ../reports/battle-stage5/verification.json。

中文使用原局部 SystemFont（微软雅黑/Noto Sans CJK SC），当前 Windows 实际截图可读，另做字体覆盖检查。没有安装字体或改动全局设置。1152×648 已检查，更小窗口未全面适配；跨系统需要对应中文字体。敌人仍为局部贪心 BFS，不做多轮规划。既有 Funplay 插件不在本次修改范围；历史 headless 编辑器探测错误与玩法验收分开记录。

在本项目目录执行以下命令可运行先攻测试（检查回合与死亡队列）：

```powershell
& '..\..\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script res://tests/initiative_test_checks.gd -- --report-dir=res://../reports/battle-stage5/initiative
```

将脚本名换为 battle_test_checks.gd/card_test_checks.gd 并给不同报告目录可运行其他套件。去掉 --headless，末尾加 --capture，可保存真实视口截图。测试夹具用大间隔速度指定队列；当前普通场景速度为 4/6/5/3/4。

下一阶段候选仅列出：卡牌奖励、卡组编辑、卡牌升级、房间衔接。均未实现。

## 历史阶段说明（非当前回合规则）

## 2026-09-24 中文界面验收

当前卡牌、右侧状态栏、牌堆计数、攻击预览与目标提示均为中文。卡牌对应：Strike=打击、Dash=冲刺、Tactical Step=战术步、Shove=推击、First Aid=急救。HP 显示为生命，AP 为行动点，End Turn 为结束回合。下文英文类名、变量名及卡牌名是内部技术标识，不代表界面仍显示英文。

场景局部 Theme 使用 SystemFont，优先 Microsoft YaHei（微软雅黑），备选 Noto Sans CJK SC。未复制字体文件、未修改系统字体或项目全局设置。当前 Windows 上实际渲染确认中文无乱码、无缺字；迁移到其他系统时需有对应中文字体。场景多行图例使用明确的换行转义，避免额外行距和底部裁切。

最终带画面测试：卡牌 97 项、战斗 113 项，均零失败。一次性字体检查涵盖 399 个汉字检查项，无缺失；图例位于视口内，中文急救 Tooltip 已实际截图检查。源码和资源均按 UTF-8 读写。玩法、卡牌 ID 和数值未改变。

最终证据位于 ../reports/chinese-ui/，包括 card/、battle/、09-tooltip.png、font-check.json 及三份日志。使用 Godot 打开 project.godot，打开 scenes/battle_test.tscn 后按 F6；运行中的旧窗口需先 F8 停止再运行。

## 第四阶段：共享牌库与六边形卡牌交互

Godot 4.7.2、GDScript、原生 2D 与 Control 节点。保留 9 × 7 尖顶 axial 棋盘、2 个玩家、3 个敌人、6 个障碍，以及普通移动/攻击、动态 Intent、敌人快照与全队胜负。无新增插件、网络逻辑、正式素材或第五阶段系统。

### 运行与操作

1. 用 Godot 4.7.2 打开本目录 project.godot。
2. 双击 scenes/battle_test.tscn，按 F6；F5 仍运行原 main.tscn。F8 停止，F6 重新开始。
3. 开局看到圆形 Dog A/B、方形 Enemy A/B/C、X 障碍和五张共享手牌；Draw 5、Discard 0、Hand 5/5。没有选中单位或玩家行动范围。
4. 点击玩家后，点击绿色格执行普通移动（1 AP，最多 2 格），点击红色合法敌人执行普通攻击（1 AP，3 伤害）。
5. 选中玩家后点击手牌，再点击合法目标。卡牌模式不会同时触发普通移动、攻击或切换单位。
6. 右键或 Esc 取消卡牌，保留玩家选择，恢复普通行动；不扣 AP、不弃牌。再按 Esc 可取消单位选择。
7. 没有单位时点击卡牌提示 Select a unit first，不自动选人；费用不足时卡牌变暗并禁用。AP=0 仍可用 Tactical Step。
8. End Turn 取消卡牌选择，将最终 Intent 复制成快照，再按顺序执行。敌人回合和终局禁用手牌。
9. 新玩家回合恢复存活玩家 AP，清空单位/卡牌选择及行动高亮，只把手牌补到五张；未用手牌保留。
10. 全敌人死亡为 VICTORY，全玩家死亡为 DEFEAT，均禁用操作。

卡面显示名称、费用和效果摘要；悬停显示完整说明。默认 1152 × 648 窗口已检查，过窄窗口未做完整自适应。棋盘在运行时生成，编辑器静态视图不显示全部格子属正常现象。

### 五种卡牌与固定牌库

| 卡牌 | 张数 | AP | 合法目标与效果 |
| --- | --- | --- | --- |
| Strike | 3 | 1 | 一格内存活敌人，4 点伤害 |
| Dash | 2 | 1 | BFS 三步内空闲可通行格，移动行动者 |
| Tactical Step | 2 | 0 | 相邻空闲可通行格，移动行动者 |
| Shove | 2 | 1 | 相邻敌人，沿行动者到敌人的方向推动一格；推后格必须空闲、可通行且在棋盘内 |
| First Aid | 1 | 1 | 两格内存活受伤友军，可选自身；恢复 3 HP，最高 max_hp |

### CardData、实例与 DeckManager

cards/card_data.gd 是 Resource 定义，包含 id、display_name、description、ap_cost、target_type、range、card_type、damage、heal_amount、push_distance。card_type 使用 DAMAGE / MOVE_SELF / PUSH / HEAL 枚举；target_type 为 ENEMY / EMPTY_HEX / FRIENDLY。运行中不修改共享定义。

cards/data/ 下五个 .tres 保存属性。cards/card_instance.gd 为轻量 RefCounted，只保存独立 instance_id 和 CardData 引用。同名 Strike 三张共享定义，但实体牌不同。

DeckManager 是场景中的单个 Node，团队共用 draw_pile、hand、discard_pile。initialize_deck() 每次战斗创建十个实例并洗牌。draw_cards() 受 MAX_HAND_SIZE=5 限制。只在需要抽牌且抽牌堆为空时，将弃牌全部转回抽牌堆、清空弃牌堆、洗牌，再抽牌。两个堆都空则停止。discard_hand() 提供基础接口，但回合流程不调用它。

shuffle_seed 默认 -1，使用局部随机数生成器随机洗牌；非负值可复现抽牌顺序。敌人规划仍完全确定，不使用这个随机数生成器。

validate_deck_integrity() 检查总数、原实例集合、数据引用和唯一编号。抽牌、弃牌、洗回后都有开发期断言。卡牌只能从 Hand 成功移至 Discard 一次。没有消耗区、卡牌生成或销毁，默认 Draw + Hand + Discard 始终等于 10。

### 统一目标与结算流程

selected_unit 是 acting unit，selected_card 非空代表卡牌目标子状态，不新增独立战斗回合枚举。

select_card → 检查玩家回合、手牌成员、存活行动者、AP → get_valid_card_targets → 只显示卡牌目标 → 点击目标 → 再次计算合法性 → 扣行动者 AP → 结算效果 → Hand 转入 Discard → 取消卡牌选择 → _resolve_battlefield_change → 检查胜负、重建全部 Intent/预留、普通行动范围和 UI。

非法目标不扣 AP、不弃牌，也不退回普通攻击分支。目标死亡、目的地被占、费用变化均在执行前复核。行动者死亡或清空选择会取消 targeting；敌人死亡立即释放 occupancy 并退出存活列表。结算期间使用已有 _action_in_progress，避免半完成的占用转移触发规划。

MOVE_SELF 复用现有 BFS，不穿过墙、友军或敌人；_move_actor() 统一释放旧格、占用新格并修改坐标/绘制位置。敌人预留格是预测信息，不阻止玩家合法改变战场。

Shove 的 direction = enemy.hex_coordinate - actor.hex_coordinate，必须属于六个 axial 邻接方向；destination = enemy.hex_coordinate + direction。当前推动距离固定一格，无碰撞伤害，不跳过障碍。

First Aid 调用 TestUnit.heal()，拒绝死亡单位，返回实际治疗量并限制最大 HP。包括治疗在内的所有成功出牌都调用同一个战场刷新入口。玩家因此立即看到 Dash、Step、Shove 后变化的敌人意图。

### 与第三阶段的衔接

PLAYER TURN 的 enemy.intent 是实时 Preview。行动结束后刷新全部敌人；按存活敌人场景顺序选最近存活玩家，再按目标距离、BFS 成本、q、r 确定移动格。reserved_hexes 只影响后续敌人规划，不改变实际 occupancy。

End Turn 先清卡牌选择，再最终刷新并复制 enemy_turn_plan；ENEMY TURN 的显示和行动都读取快照。非法 MOVE/ATTACK 失败，不临时换目标；已死亡敌人跳过。结束后清空快照、恢复 AP、补手牌，保持 selected_unit/selected_card=null。

HexCell 的 card_target 是独立状态：-1 无、0 敌人、1 空格、2 友军。填充为卡牌目标 > 普通攻击 > 障碍 > 占用 > 普通移动 > 普通格；威胁用内框/三角叠加，目标圆环和白色 hover 外框独立绘制。敌人目标红色、移动目标青色、治疗目标紫色。逻辑只看数据，不看颜色。

### 修改参数与增加简单卡牌

| 修改内容 | 位置 |
| --- | --- |
| 卡牌费用、距离、伤害、治疗、描述 | cards/data/ 对应 .tres，在检查器编辑 |
| 测试牌库组成与数量 | 场景 DeckManager 的 starting_deck 数组，每个元素代表一张实体牌 |
| 手牌上限 | cards/deck_manager.gd 的 MAX_HAND_SIZE，当前固定 5 |
| 可复现洗牌 | DeckManager.shuffle_seed；默认 -1 随机 |
| 玩家 HP/AP/移动/攻击距离/伤害 | HexGrid/DogA、DogB 的 max_hp / max_ap / move_range_per_ap / attack_range / attack_damage |
| 敌人 HP/移动/攻击距离/伤害 | HexGrid/EnemyA、B、C 的 max_hp / move_range / attack_range / attack_damage |
| 单位名字/标记/出生格 | 对应单位的 display_name / marker / hex_coordinate |
| 玩家/敌人数量 | HexGrid 下对应单位节点；复制时改名、字母和出生格，避免重叠 |
| 棋盘大小与半径 | HexGrid.columns / rows / hex_size |
| 障碍位置/数量 | HexGrid.obstacle_hexes 数组 |
| 敌人行动间隔/事件日志 | BattleTest.enemy_turn_delay / debug_events |

新增已有四类效果的卡牌：复制同效果 .tres，填写唯一 id、名称、说明、参数和匹配的 target_type；将资源加入 DeckManager.starting_deck。不必改控制器或为卡牌名添加分支。Shove 本阶段只支持相邻推一格。新效果类型才需要扩展枚举、合法目标和结算分支，并补效果摘要和测试。

### 实际验证与问题记录

Godot 4.7.2 最终运行结果：

| 测试 | 无界面 | 带画面 |
| --- | --- | --- |
| 前三阶段战斗回归 | 104 通过，0 失败 | 113 通过，0 失败（含 9 张截图） |
| 第四阶段卡牌 | 89 通过，0 失败 | 97 通过，0 失败（含 8 张截图） |

四份最终游戏测试日志及直接启动场景的 scene-smoke.log 均无 ERROR/WARNING。脚本与五种卡牌资源由实际场景加载验证，没有缺失脚本/节点路径或解析错误。

验收覆盖：
- 需求 1～15：原坐标、hover、BFS、障碍、独立 AP、移动攻击、三敌人、Intent/预留/快照、死亡与完整胜负。
- 16～19：初始五张、数量 UI、无行动者提示、费用不足禁用。
- 20～22：Strike 伤害/费用/弃牌，普通攻击共存。
- 23～27：Dash 三步与阻挡，零 AP Step 及弃牌、占用、即时 Intent。
- 28～30：六个 axial 推动方向、墙/单位/边界拒绝、占用转移与 Intent。
- 31～33：跨单位治疗、上限、满血/超距/死亡目标、自疗。
- 34～36：位置卡立即重规划，伤害卡击杀释放格子和移除意图。
- 37～42：真实鼠标/按键取消且免费、End Turn 清理、敌人回合禁用、保留旧牌并补到五张。
- 43～45：弃牌洗回、重复弃牌拒绝、40 次抽弃循环、重复实例检测、空堆安全停止。
- 46：最终运行日志检查；五张卡与状态文字边界检查、实际截图检查。

首次解析发现 hand_ui.gd 对动态节点返回值推断不出 bool，使用显式 bool 类型修复。首轮截图发现长说明挤出状态文字，卡面改为数据生成的简短摘要、完整说明保留 Tooltip，并限制状态为单行。上述修正均已重新运行测试。

额外的无界面编辑器检查在现有 addons/funplay_mcp 的 _probe_existing_server() 触发关闭套接字访问，以及插件退出资源警告；与四份游戏测试区分记录在 import-final.log。恢复模式导入 import-recovery.log 无错误。插件不属于卡牌功能，本阶段未修改；不将附带插件检查声称为通过。import.log 是最初沙箱/类型错误诊断，非最终验收日志。

当前卡牌与战斗验收范围内没有未解决的功能错误。限制：调试布局按 1152 × 648 验证；长卡名/更小窗口未全面适配。敌人保持原有局部贪心规划，不预测多回合。改变默认牌组/单位数值后需同步调整固定布局测试。

在本项目目录执行：

~~~powershell
& '..\..\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script res://tests/card_test_checks.gd
& '..\..\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script res://tests/battle_test_checks.gd -- --report-dir=res://../reports/battle-stage4/regression
~~~

带画面检查：移除 --headless，在参数末尾增加 --capture（放在 -- 后）。报告、日志、截图来源和提交建议见 DATA_MAP.md、PAGE_MAP.md。

第五阶段候选仅列出：卡牌奖励、卡组编辑、卡牌升级、地牢房间衔接；均未实现。

## 工程

- Godot 工程入口：`project.godot`。
- 主场景：`main.tscn`，包含 `Main` 和 `Icon` 节点。
- `player.gd` 通过 WASD 控制图标移动。
- `addons/funplay_mcp/` 为现有 Funplay MCP 0.9.2 插件，工程已启用。

## MCP 接入

- 本机服务：`http://127.0.0.1:8765/`，仅监听回环地址。
- Codex 项目配置：上级工作区的 `.codex/config.toml`。
- 认证使用 `tools/godot-mcp/auth-headers.mjs`：优先读取 `FUNPLAY_MCP_TOKEN`，未提供时读取本机插件用户配置，仅将令牌放入进程内存；项目配置不保存凭据值。
- 协议验证脚本：上级工作区 `tools/godot-mcp/verify.mjs`。
- Codex 客户端验证脚本：上级工作区 `tools/godot-mcp/verify-codex.mjs`，使用临时上下文调用 MCP，不启动模型任务。
- `codex mcp get godot --json` 确认配置被识别；三个脚本均通过 Node.js 语法检查。
- 2026-09-22 验收通过：Codex 原生 MCP 客户端连接状态为 `connected`，加载 73 个工具，读取工程与场景树，并完成运行／停止测试。
- 整数与字符串请求编号检查通过。`project.godot`、`main.tscn` 和 `player.gd` 的 SHA-256 校验确认游戏文件未改变。
- 配置生效前已打开的 Codex 对话可能仍保留旧工具目录。若未显示 Godot 工具，在 MCP 设置中重新加载；若仍未生效，退出并重新打开 Codex，再进入本工作区。验收报告证明的是独立 Codex 原生客户端连接，不代表旧对话已自动刷新。

## 运行检查

在项目根目录执行以下命令。Godot 编辑器须保持本工程打开；认证助手自动读取本机已有插件令牌，不需要把令牌粘贴到命令行。

```powershell
node .\tools\godot-mcp\verify.mjs
node .\tools\godot-mcp\verify-codex.mjs
```

成功条件为输出 `passed: true`，并在 `reports/` 生成对应 JSON 报告。脚本会启动和停止主场景；若原先正在运行，测试后恢复运行状态。

常见诊断：`credential_environment_available` 失败表示认证信息不可用；HTTP 401 表示令牌不匹配；连接失败表示编辑器服务未运行或端口变化；`codex_mcp_tools_loaded` 失败表示 Codex 尚未完成 MCP 连接。认证助手是内部协议程序，不要单独在终端运行，否则会显示认证头。

## 兼容性修复

Funplay 原实现将 JSON 整数请求编号序列化为 `1.0`，导致 Codex 初始化时报 `JsonRpcMessage` 反序列化失败。`addons/funplay_mcp/core/funplay_mcp_request_handler.gd` 在分发请求前恢复整数编号，字符串编号保持原样。插件升级时需确认这一修复是否被上游包含或覆盖。

文档、插件修复与验证脚本可以提交。`.codex/config.toml` 含本机绝对路径，适合本机使用；跨机器提交前需调整。两份 `reports/` JSON 是最终验收记录，可随工程提交。`../backups/before-mcp-auth-20260922/` 保存认证配置调整前的四份文档、配置和插件处理器，用于回退，不作为最终稿提交。`.godot/`、临时接口 Schema 和包含凭据的插件用户配置不建议提交。没有新增截图、素材或构建产物。

## Stage12D — NORMAL Recruitment 与四犬队伍

NORMAL Run 招募原型完成：初始两名普通成员，通过 V2 两个招募节点扩展至最多四名存活成员；每人独立身份与战斗 Runtime，共享 Deck。V1、正式数值、资源与 Stage12C 框架保持。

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

## Stage16F-A 全项目审计（2026-11-12）

审计基线已交付，待用户审阅。当前源码指纹下复测 45,330 项，45,315 项通过，15 项历史规格断言失败。20 张重做图、49 种敌人和 23 组实验遭遇已核对。重做图与 Stage16E 组合目前在实验室运行，正式 Campaign 继续采用已投放内容。受控标准与隐藏流程以及跨进程恢复已验证。正式长帧、逐图视觉验收、重做机关恢复和自然 Run 平衡列入下一阶段。Stage16F-B 待启动。 [审计总览](../reports/stage16f_a/STAGE16F_A_BASELINE_AUDIT.md)

## Stage16F-B 内容整合战役（2026-11-18）

组队页新增「内容整合战役」。20 张重做地图、49 种敌人与 23 组现有遭遇使用实际 Battle、独立测试 Run 和犬舍。每场胜利结算补给和卡牌，随后可选择下一场。正式 Campaign 与实验室共用战斗装配，正式路线按原配置选择地图和遭遇。 [实现报告](../reports/stage16f_b/STAGE16F_B_IMPLEMENTATION_REPORT.md)

## Stage16F-C 内容整合冒险（2026-11-19）

组队页「内容整合战役」进入三章分支冒险。两犬开局，可救援、邀请和雇佣独立个体，最多四犬在队。路线按 Seed 确定地图、遭遇与事件，商店和营地使用实际补给和牌库。三个章节 Boss 结束标准冒险，三条遗迹线索解锁可选第四章。 [实现报告](../reports/stage16f_c/STAGE16F_C_IMPLEMENTATION_REPORT.md)
