# 场景与操作入口

## 2026-11-30 · 正式敌方棋子

启动工程后进入任意战斗即可看到重绘棋子。敌方召唤物在孵化后显示各自贴图。选中单位、伤害闪烁、血条、状态徽章和危险格继续使用战斗界面的现有显示。

## 2026-11-30 · 冒险路线与问号房

- 冒险路线 → 地图全宽显示，进入页面时定位到下方入口或当前层。选中相连节点后用底部按钮进入。悬停只显示房型，战场、敌群、事件和宝箱金额在入房后揭晓。卡特可从底栏重选普通遭遇。
- 问号房 → 两张选项卡同时出现。卡内显示付出和得到，有目标时可直接选队员、技能槽、替换格或招募席位。点击选项执行，离开按钮保留。选中在队成员的替换席位会提示永久离队。
- 战斗胜利 → 结算奖励页领取基础残响。牵引绳事件战胜利共 24 残响，木箱另计。

## 2026-11-30 · 技能空槽

组队 → 技能配装 → 核对开局。普通犬和卡特任意 Q/W/E 槽都能选择「未装备」，确认页照常显示槽位。战斗中的空槽按钮和热键均不消耗 AP。教习可向 W/E 空槽装入技能，铁匠会显示空槽无法强化。

## 普通战斗地图（2026-11-28）

新冒险从各章 7 张普通地图中为路线节点选图。点普通战斗节点，右栏显示实际地图名、当前布局与打法提示；侦察后的部署坐标也按当前布局显示。进入战斗后，标题、格形、掩体、高地与机关均对应该节点。潮桥显示当前和下轮水位，扫击与热区沿用橙色预警。

## 问号事件界面（2026-11-27 接入）

[三章事件设计](design/QUESTION_EVENTS_25.md)已接入：新档未进的问号显示「？／未知事件」，入房后显示两项及离开入口。选项面板提供队员、双目标、技能槽、类别和背包替换控件，并通过候选状态预览可否提交。G09 确认前显示普通威胁、敌人数和胜利 20 残响起；确认后才进入锁定的战斗，玩家文案不再显示内部规则术语。960×540、1280×720 下 G03、G09、CH2_05、CH3_01、CH3_02、CH3_05 的 A/B 面板通过 30 项控件边界与文字裁切检查；无画面模式未生成截图，实际渲染仍待人工复看。

## 三章美术 Demo（2026-11-25）

| 入口 | Demo 表现 |
| --- | --- |
| 标题和组队 | 主标题位于画面中上方，下方只有等宽居中的主菜单按钮，背景为暗色石砌地牢过道；除中英文标题、按钮和背景外不显示其他内容。组队下拉框同步显示所选犬的帽饰、背包和项圈预览 |
| 路线和节点 | 像素图标区分普通战、精英、首领与补给节点。点选精英或首领时，详情显示固定战场、对手和机关说明 |
| 战斗 | 居中棋盘和较高俯视角。M01 与 M05 底板、坡道和落点同步。点击当前行动角色或按 1 显示移动格，点绿格沿路径逐格移动。2 选普攻，3 立即戒备，Q/W/E 选技能，B 打开背包。双方动作按顺序播放，命中时更新血条并弹出伤害，倒地播完进入结算 |
| 事件、商店和营地 | 使用对应节点、商店服务图标与营地插画，沿用当前选择和结算操作 |
| 专属战场 | 10 张战场保留原有格形。界面按可用空间缩放以显示全图，战场标签和橙色高亮提示机关下轮影响区域 |
| 背包、遗物和结算 | 第一、二章可继续或撤离，第三章确认完成冒险后进入通关结算。两章旧档在第二章确认通关 |

## 七列分岔路线（v4）

| 页面 | 入口与操作 |
| --- | --- |
| 冒险路线 | 第 1 层六个入口均可选。选中地图图标后，右栏显示遭遇或补给内容，点击「进入」确认 |
| 路线滚动 | 地图独立上下滚动，窄窗口支持横向滚动。当前位置或首个入口自动聚焦，七列中的节点纵向对齐 |
| 宝箱 | 第 9 层选择可达宝箱，进房后点「开启宝箱」。发放残响并返回路线，续档可恢复待领取状态 |
| 章末 | 第 15 层营地之后进入第 16 层首领，第 17 层提供原撤离、继续或通关结算 |

## 历史 · 可控随机路线 v3（2026-11-24）

| 入口 | 可查看与操作 |
| --- | --- |
| 冒险路线 | 纵向节点图，同层可混排战斗、精英、事件、商店和营地。节点以图标显示，悬停看名称，点击后在右侧栏看详情并进入 |
| 路线滚动 | 地图在独立视口内上下滚动，进入或完成节点后自动定位到当前位置；右侧详情栏固定可见 |
| 事件 | 事件节点显示问号，进入后触发现有事件、普通战斗或商店 |
| 补给节点 | 每条路线有 1–2 个商店和 1–3 个营地。营地沿用包扎、安抚及专精 |
| 旧存档 | 8 层横向与 17 层纵向地图沿用存档中的节点、连线与样式 |

## P5 地图信息

| 入口 | 可查看与操作 |
| --- | --- |
| 新开局的冒险路线 | 选节点查看该 Seed 的地图轮廓、遭遇布局与战术说明 |
| 正式战斗顶部 | 读取布局、目标进度与当前开放桥组 |
| 正式战斗棋盘 | 高地数字、坡口、金色断面、机关踏板、下轮钟火与潮位，沿用点格移动、Q/W/E 和结束回合 |
| 继续核心战役 | 读回已保存的地图版本；P5 读回潮位、目标与箱位 |

[图形记录](../reports/stage_p5/P5_TEST_REPORT.md)

## 现行核心入口（2026-11-20）

| 页面 | 入口 | 主要操作 |
| --- | --- | --- |
| 核心主界面 | 启动项目 `scenes/core_campaign.tscn` | 新游戏、继续核心战役、开发工具、退出 |
| 角色选择 | 主界面 → 新游戏 | 两列选择不同的犬舍个体或已归返的特殊角色，查看属性、定位、死亡与休整 |
| 技能配装 | 角色选择 → 技能配装 | 普通犬与卡特可调整 Q/W/E，三槽须填满且技能不重复，不限职责；其他特殊角色显示固定三槽的效果、消耗、冷却和公式 |
| Seed 与开局确认 | 确认配装 → 设置 Seed → 核对开局 | 手动填写或随机生成，核对两犬配装；可返回修改 |
| 起始遗物 | 开局确认 → 开始游戏 | 屏幕中央显示「选择一个」与两个遗物图标。悬停看效果，点击选定 |
| 冒险路线 | 确认遗物或完成当前节点 | 查看分支、敌方阵容、地图生态、协同和反制。有存活卡特时显示勘察与普通遭遇重选 |
| 六边形战斗 | 路线 → 普通、精英或首领 | 棋盘居中，敌人脚底显示生命条，头顶显示意图图标。悬停头顶显示意图和生命数值，点击敌人查看属性、反制与下一步行动。底部可打开战斗日志 |
| 战斗背包 | 战斗操作区 | 选择九格物品、可用对象和效果，按战斗权限消耗。返回主界面可继续保存进度 |
| 胜利结算 | 清除当前遭遇敌人 | 查看参战、存活、伤势、生命变化和已触发奖励来源 |
| 失败结算 | 全队倒下 | 查阅阵亡和战斗结果，确认后查看本局结算 |
| 战后奖励 | 胜利结算 → 查看并选择奖励 | 有遗物时先居中二选一，赋能遗物需绑定队员。随后处理残响、物品和课程，完成后直接返回路线 |
| 探索背包与遗物 | 路线或非战斗节点底栏 | 查物品详情、使用、移动、堆叠和确认丢弃。查遗物并选择可用持有者 |
| 事件 | 路线 → 事件 | 查看 P3 候选人的出场、费用和席位后果，也可选当地资源或离开 |
| 商店 | 路线 → 商店 | 看货架、价格、库存和条件。按需选择队员、技能槽或物品格，再确认交易 |
| 营地 | 路线 → 营地 | 休整、整理物资、购买在队特殊角色专精或按条件恢复岩伴 |
| 章末撤离 | 首领奖励 → 路线 → 撤离点 | 预览携带物、记忆、残响和休整；第一章可撤离或继续第二章，第二章确认通关 |
| 冒险结算与档案 | 撤离、通关或失败 | 查看本局结果、记忆、收藏入库和历史记录，按余额解锁后续冒险技能池 |
| 开发工具 | 主界面 → 开发工具 | 打开 Battlefield Lab 或 Enemy Sandbox，返回开发工具菜单 |

「继续核心战役」恢复最近的路线、房间、战斗、结算步骤或冒险档案。旧核心档可继续原盐灯院流程。历史战役入口为 `scenes/balance_startup.tscn`。界面规格与图形采集分别见 [设计线框](design/UI_WIREFRAMES.md) 和 [P2 界面证据](../reports/stage_p2/evidence/)。

<!-- STAGE16B_FINAL_CLOSURE -->
## Stage16B 最终收束（2026-10-28）

中央数值已正式接入：16 NORMAL、2 SPECIAL原型、9敌人、9 Card、36 Skill；迁移前后实际数值差异0。
原26套：H 421,043 / G 422,045项；永久个体V1：H 5,815 / G 5,863项，均通过。
性能仍部分完成，存在长帧与未完全解释的内存增长。最终依据为项目外reports/stage16b/STAGE16B_FINAL_REPORT.md；以下旧阶段记录保留历史用途。
新增 scenes/balance_startup.tscn → survival_campaign.tscn。原地图、犬舍、Build、招募、Battle及Summary界面流程保持原样；错误页显示配置原因。
<!-- /STAGE16B_FINAL_CLOSURE -->


## Stage16B 第二轮性能收尾（2026-10-27）

入口仍为project.godot → F5 → scenes/survival_campaign.tscn；犬舍、Build、地图、Battle、奖励和Summary导航不变。本轮图形十战与相关图形回归通过；Profiler补充采集带11条远程启动错误，未纳入零诊断性能采用组。

证据与恢复：../reports/stage16b/performance-followup/STAGE16B_PERFORMANCE_FOLLOWUP_FINAL.md、ACCEPTED_EVIDENCE.json、SOURCE_AUDIT.json；../backups/before-stage16b-performance-followup。旧日期章节为历史结果。

## Stage16B 当前检查点（2026-10-26）

页面与导航流程保持现有结构，F5入口仍为scenes/survival_campaign.tscn。保存链优化未新增页面或按钮；犬舍、Build、地图、Battle、技能奖励/共享牌库奖励、Summary沿用现有界面。

连续测试已覆盖上述真实流程，H/G基线各3轮10场；修复后H各3轮10场通过。当前用户要求暂不使用computer use；实际UI Profiler与图形after尚未执行，不构成图形验收通过。新增证据入口为../reports/stage16b，不是游戏内页面。


## Stage16A 性能诊断与定向修复（2026-10-26）

Godot4.7.2打开project.godot，F5仍进入scenes/survival_campaign.tscn。组队→犬舍/Build→开始Run→Battle，操作流程保持；放大窗口按原生栅格渲染。没有新增玩家缩放/拖动。功能兼容：原52组H/G 421043/422045项；普通永久个体V1各12部分 5807/5863项，均通过。性能条件部分未达：500个体Meta/Run保存P95上升约14%/25%，部分UI仍超过100ms。未认证自然全战役60FPS；未开发Stage16B/15A/SPECIAL。

最终报告：../reports/stage16a/STAGE16A_FINAL_REPORT.md；全部文件/证据：FILE_MANIFEST.md、TEST_EVIDENCE.md、SOURCE_AUDIT.json（同报告目录）。旧图形提前退出保留失败原文，最终52组采用新串行补验；历史弹窗独占错误未复现，未标记修复。Windows既有rename空窗和编辑器旧退出提示保留。


## 普通小狗永久个体系统 V1（2026-10-21）

新增正式个体专项12部分在Headless／Graphic分别通过5794／5865项；每模式99次独立进程检查点恢复，采用进程诊断均为0，583个运行源文件指纹一致。图形中断尝试与补验分别保留，完整采用索引见`../reports/normal-individual-v1/final-visual3/ACCEPTED_SUMMARY.json`。

原26套双模式兼容回归52组也全部通过：Headless421043／Graphic422045项，原断言保持，采用诊断为0。完整机器索引：`../reports/normal-individual-v1/VERIFICATION.json`；一次未复现的旧图形弹窗诊断单列于最终报告，不作为已修复记录。

界面核验补充：正式开局说明改为两只不同永久小狗、沿用各自出生记录；犬种标签与个体详情分离。52张采用截图见../reports/normal-individual-v1/SCREENSHOT_INDEX.md。零战斗放弃／收容循环采用确认后的恢复期例外，正式流程专项同时验证原恢复者不减期。

Godot 4.7.2打开project.godot，F5为正式入口。犬舍可筛选可出战／恢复／冒险中／失踪／阵亡及犬种收藏；个体页显示可见属性、了解进度、个人历史、生成信息和名字修改。未知法术与沉着显示问号。

构筑编辑选择永久小狗。预设绑定死亡、失踪或恢复个体时显示原因，须明确选择其他个体或恢复默认再保存。活动Run需要先继续并合法结束，不能通过覆盖／删除绕过个体归档。

营地“观察伙伴”占用原主要行动，不兼得恢复。后续事件“寻找失踪伙伴”找回原ID并送回犬舍恢复，不加入当前队伍。新旧招募确认、死亡与失踪后果在原流程显示。

界面及截图验收入口：../reports/normal-individual-v1/SCREENSHOT_INDEX.md。以下为历史阶段记录。

## Stage14B 验收（2026-10-18）

正式F5入口：`res://scenes/survival_campaign.tscn`。组队页提供继续、明确覆盖、删除及损坏档恢复；冒险内提供保存与保存退出，忙碌时等到稳定点。

地图显示求救声/破损牢笼、陌生犬吠/失联足迹、地下旅商。三来源共用候选、取消、确认、满员对比及结果页；存档或犬舍同步失败可重试。Summary显示实际战斗数及来源费用，区分死亡/DISMISSED/FLED。

1152×648与1280×800实际输入、布局断言及真实视口证据通过；31类主题见`../reports/stage14b/SCREENSHOT_INDEX.md`。完整52组验收通过。

## Stage14A（2026-10-15）

Godot导入project.godot，F5进入scenes/campaign_run.tscn。局外Build/研究/犬舍继续原入口；开始冒险显示V4第一章地图。地图显示当前章、房间进度、线索、精英/Boss标识；战斗沿原界面显示Boss原型HP/阶段/范围预警。第一二章完成后查看路线/队伍/资源/牌库并继续；第三章结束或选择隐藏章，最终Summary只出现一次。

1152×648与1280×800验证布局和实际继续/返回/撤退/线索按钮；项目画布1152×648，1280×800物理窗口逻辑视口1152×720。旧V1/V2/V3场景保持显式回归入口。

25套×Headless/Graphic，共50次完整运行通过；检查407598 / 408377项。最终失败、ERROR、WARNING、释放访问、重复连接、孤立节点与运行器失败均为0。

证据：../reports/stage14a/final/summary.json。完整报告：../reports/stage14a/STAGE_14A_REPORT.md。后续各节为历史阶段记录。

## Stage13B-4 局外构筑

日期：2026-10-14

正式组队页新增开局预设选择与编辑入口；犬舍已拥有角色可进入构筑编辑。编辑页包括队伍槽、属性、技能槽、完整详情、真实联动、共享牌库、预设管理与删除确认。研究中心三个分页共用余额、预览、确认和失败重试。开始前显示最终配置；活动 Run 不开放局外编辑。

24 套 × Headless/Graphic，共 48 次完整运行通过；检查 361832 / 362539 项，Stage13B04 专项 5109 / 5126 项。最终采用结果失败、ERROR、WARNING、释放对象访问、重复信号及孤立节点诊断均为零。

正式证据：../reports/stage13b04/final/summary.json；完整说明：../reports/stage13b04/STAGE_13B04_REPORT.md。以下均为此前阶段记录；当前行为以本节为准。

## Stage13B-3 当前入口

Godot 4.7.2 打开 project.godot → F5，组队页或 Run Summary 点击“技能实验室”。左侧技能列表，右侧真实技能详情，顶部余额；选中锁定技能后点击研究并再次确认。取消、Esc 或返回在未提交时不消费。保存成功后刷新余额与状态，保存失败显示原因并允许重试。两种分辨率的鼠标、滚动、返回和重复进入均已验证。

正式入口接入 Meta 权限；kennel_run_test.tscn、meta_run_test.tscn、run_test.tscn 保留为显式 Legacy 全池测试/旧版兼容入口。

23 套测试 × Headless/Graphic，共 46 次完整运行通过。检查 356723 / 357413 项；Stage13B03 专项 3925 / 3935 项。最终采用的通过记录中，失败、ERROR、WARNING、释放对象访问、重复信号、孤立节点及运行器失败均为零；早期故障另行保留，不计入最终通过。

正式证据：../reports/stage13b03/final/summary.json；验收：../reports/stage13b03/STAGE_13B03_REPORT.md。开发止于 Stage13B-3。

以下为此前阶段验收记录；当前入口和技能权限以 Stage13B-3 节为准。

## Stage13B-2 当前入口

Godot 4.7.2 打开 project.godot → F5，组队页点击“犬舍”。左侧列表显示已拥有、已发现/锁定和未发现状态；右侧显示全部基础属性、模板说明及八项历史。Home/End 可跳到首末项，Esc 或“返回”回到原页面。1152×648、1280×800 的布局和真实按钮交互通过验证。

Run Summary 的“犬舍”按钮可查看本次归档结果。历史保存失败显示重试入口，未保存时不允许重开覆盖本局信息。Research Point 仍经原奖励面板确认领取。scenes/kennel.tscn 可 F6 独立查看；原 meta_run_test.tscn 和 run_test.tscn 保留为历史测试入口。

22 套 × Headless/Graphic，共 44 次完整运行通过；检查 352798 / 353478 项。失败、ERROR、WARNING、freed、duplicate、orphan 和 runner 失败均为零。犬舍专项 490 / 501 项；每模式 100 次重复历史提交、100 次犬舍 Save/Load、3 次独立进程重启验证。

本阶段止于普通角色所有权、档案及 Run 同步。未来解锁字段仅预留。正式证据：../reports/stage13b02/final/summary.json；完整交付：../reports/stage13b02/STAGE_13B02_REPORT.md。

以下版本内容为历史验收记录，当前行为以 Stage13B-2 节为准。

## Stage13B-0/1 入口记录（历史）

Godot 4.7.2 打开 `project.godot` → F5。组队页显示永久研究点及待结算入口；Run结束后查看原Summary，点击“领取永久奖励”打开小型面板，确认后同时保存研究点、统计和领取凭证。关闭不领取，重启后可继续领取。F8停止。原 `scenes/run_test.tscn` → F6 仍是独立Stage13A入口，不接入永久奖励。

Stage13B-0/1 验收完成。21 套 × Headless/Graphic，共42次完整运行通过；检查 352308 / 352977 项，所有失败、ERROR、WARNING、freed、duplicate、orphan和runner失败均为零。Meta专项 4166 / 4179 项，每模式1000次奖励计算、1000次Save/Load、1000次重复领取拒绝及3次独立Godot进程重启验证。两模式重放同一控制样本，不能叠加为自然游玩样本。

独立MetaState、JSON恢复与原子提交、Research Point奖励、持久化去重与小型奖励面板已完成。Stage13B-0/1验收时，后续内容未开始；无研究点消费、解锁、犬舍、装备、等级或永久属性强化。最终证据 `../reports/stage13b01/final/summary.json`。

## Stage13A 验收记录（历史）

Stage13A 功能及最终验收通过：20 套 × Headless/Graphic，共 40 次完整运行；检查 348142 / 348798 项，失败、ERROR、WARNING、freed、duplicate、orphan 均为零。Stage13A 九分部 53808 / 53928 项。最终证据 `../reports/stage13a/final/summary.json` 与 `verification.json`。

默认 V3 八层二十四房间，另有 START/END，固定四场 Battle。满员招募支持确认换人，DISMISSED 保留历史；食物、手动配粮、Hunger/Stress、Camp、五种 Event、有限库存 Shop、主动撤退 RETREATED 和完整结算已接入既有 Run 模型。V1/V2 保留。

生命周期每模式实际完成 100 次 Battle 创建/释放、100 次 DebugClear、50 次 Restart、50 次 Camp 和 50 次 Shop 进出；1000 资源/事件种子、1000 V3 招募种子、120 地图种子、100 满员替换。两模式重放同一组控制样本，不叠加为独立自然样本。真实截图覆盖 34 类。Gate 快照保留于 `../backups/stage13a-gate*/`。Stage13A验收时Stage13B尚未开始。

## Stage13A 当前操作入口

打开 `project.godot` → F5（主场景）或打开 `scenes/run_test.tscn` → F6。选择两名 NORMAL 成员和初始技能后开始，地图只允许沿连线选择绿色可进入房间。每次推进按存活在队人数扣粮；不足时选择进食成员并确认。功能房间结算后返回地图。满员 Recruit 依次选择新成员、旧成员并确认；安全地图可主动撤退。F8 停止。战斗与 SPECIAL 实验室旧入口保留。

## Stage 12C 历史入口（2026-10-11）

Godot 4.7.2 打开 `project.godot` → FileSystem 双击 `scenes/run_test.tscn` → F6 运行当前场景。组队并开始 Run，点击路线「可选」节点进入战斗。F8 停止；F5 仍运行原主场景。独立战斗使用 `scenes/battle_test.tscn` → F6，其中「特殊角色实验室」保持原入口。

战斗手牌区的计数栏可选 1× / 2× / 4×，并可跳过动画。动画锁定期间不能重复移动、出牌或结束回合；完成或 Skip 后恢复。当前行动单位外圈呼吸，但普通移动/攻击范围仍需点击当前单位显示。手牌悬停放大、选中抬高，取消回位；牌堆标签显示真实抽牌 / 弃牌数量。

路线仍为七层两节点。可选节点有呼吸提示与悬停反馈，接受选择后有一次短确认；已访问、后续和锁定节点不能误进入。Skill / Card 默认随机三个不同合法候选，正面显示完整效果与必要消耗，悬停 Tooltip 查看技术信息。Trait 保持原候选策略。

奖励三卡在居中紧凑窗口并排，背景为进入奖励前的静态视口。选择接收成员后新增或确认替换；「尚未获得」表示替换仍待确认。取消不授予、不重抽；确认成功后的反馈结束才允许下一步。选择 Skip 无补偿，按现有阶段返回路线。1152×648 / 1280×800 为本阶段实际操作检查窗口。

最终十八套双模式：Headless 273,483 / Graphic 273,923 项通过，失败及ERROR / WARNING / freed / duplicate / orphan诊断全为零；Stage12C九分部2964 / 3099。权威总表 `../reports/stage12c/final/verification.json` 共36行并保留各行实际证据路径，摘要为 `final/summary.json`。123张采用PNG覆盖40类，完整文件清单与保护哈希分别见 `FILE_MANIFEST.md`、`SOURCE_AUDIT.json`。

动画测试入口为 `tests/stage12c_test_checks.gd`，专项参数为 `--part=foundation/cards/movement/feedback/random/reward/route/integration/lifecycle/all`（斜杠表示可选值，每次传一个）；统一执行器为 `../tools/verify_stage12c.py`。运行诊断、逐帧采样与原生截图见 `../reports/stage12c/`；最终操作和证据索引见 `STAGE_12C_REPORT.md`、`SCREENSHOT_INDEX.md`。123张采用原生PNG覆盖40类要求；1152×648 / 1280×800关键图及原Special Lab已目视核对。以下为历史入口说明。

## Stage 12B 历史入口（2026-10-09）

Godot 4.7.2 打开本目录 `project.godot` → FileSystem 双击 `scenes/run_test.tscn` → F6。点击「开始 Run」或「快速开始（默认 A/B）」后，首先显示七层路线图；点击绿色「可选」节点进入第一场。F5 仍运行旧 main.tscn，F8 停止；直接运行 battle_test 仍是独立战斗。

路线图每层两个节点。状态同时使用文字和颜色：当前、已访问、可选、后续、锁定；返回路线时最近完成节点作为「当前」显示。未选分支会锁定，只有可选节点按钮能进入。悬停或查看右侧预览可读取全部后续内容；战斗预览显示遭遇、敌人组成与数量、阵型、元数据难度。路线与预览区可滚动，1152×648 / 1280×800 通过实际按钮操作检查。

流程：战斗一 → 技能奖励 → 休息或卡牌 → 战斗二 → 技能奖励 → 休息或特质 → 战斗三 → 技能奖励 → 卡牌或特质 → 战斗四 → 结算。技能与功能奖励处理后点击「返回路线」；每节点只处理一次，跳过无补偿。

卡牌节点：查看三张候选的完整效果、实际角色、回退原因与当前/上限份数 → 选择一张 → 查看牌库前后张数 → 返回路线。卡牌直接加入本局共享牌库。正式初始 12 张已包含全部九种定义，Bridge 槽实际降为 Wildcard，界面同时公开请求角色和实际角色；受控 Bridge 截图有独立的非正式 Run 标签。

特质节点：选择存活成员 → 三选一 → 空槽直接新增，已有特质时确认替换；取消只取消替换，不重抽。仅一名成员存活时自动指定接收者，特质仍须手选。休息节点：单体选项先选存活成员，集体休整无需指定目标；「处理伤势」「安抚情绪」「集体休整」只启用实际有效选项，并始终允许合法跳过。死亡成员不可选择，不被集体恢复。

战斗顶部「调试：一键清场」只在启用开发工具时可用。敌人行动中一次点击即可排队，按钮禁用并等待安全点处理，不能重复提交；敌人当前行动结束后正常胜利。Run 内使用外层 Header 按钮，嵌入 Battle 的同名按钮隐藏。独立 battle_test 使用自身顶部按钮。清场不代表普通攻击或自然胜利。

Summary 显示胜利 / 失败 / 已放弃、DEBUG_ASSISTED 或 NATURAL 标签、四战结果、访问路径、技能获得/替换/跳过计数及最终技能构筑、每次卡牌/特质/休息变化、最终牌库份数、最终特质、成员状态与真实统计。详情可滚动；「相同种子重新组队」「新种子重新组队」创建全新 Run，清空路径、加卡、奖励、恢复和清场历史。NATURAL 标签只表示未使用清场，不证明控制夹具属于自然游玩。

运行时职责树（示意，不作为 NodePath）：

```text
RunTest（Control / run_controller.gd）
├─ RunSetupUI：两名 NORMAL 组队、构筑和种子
├─ RunRouteUI：七层十四节点、路径、五态、公开预览、牌库张数与滚动
├─ BattleFrame
│  ├─ RunHeader：场次、分支路线、存活人数、种子
│  └─ SubViewportContainer / SubViewport
│     └─ BattleTest：按场新建与释放
├─ DebugClearButton：开发环境一键清场
├─ RunRewardUI：原技能三选一、替换与变化
├─ RunNodeUI：卡牌三选一 / 特质接收者与替换 / 休息三选一
├─ RunResultUI：路线、成长历史、最终牌库/特质和只读统计
├─ AbandonButton：确认放弃
└─ ConfirmationDialog：确认或取消放弃
```

正常现象：新单位自身回合开始不自动显示普通绿色范围；点击当前行动者才显示。跨场 HP / Stress / 生死与本局构筑保留，AP / CD / Status / Memory / Trait 次数与牌堆实例重建。配置错误会明确提示，不伪装为普通失败或发放奖励。

最终十七套 Headless 270,412 / Graphic 270,717 项通过，失败/ERROR/WARNING 均零；Stage12B 为 177,440 / 177,480。两模式各重放同一组三十五局完整 Debug Run 与三十组生命周期样本，不合并为七十局独立自然游玩；自然记录为零。三十九张采用截图覆盖编号 01～38，另含卡牌 1152×648 布局图。

采用截图与索引：`../reports/run-stage12b/screenshots/`、SCREENSHOT_INDEX.md；权威结果为 final/verification.json（十七套、三十四行），每行附原始 evidence_directory / log_path，摘要为 final/summary.json。旧阶段、首次失败与分步截图仍保留在各自原目录；以下入口说明属于历史版本。

## Stage 12A 历史入口（2026-10-09）

Godot 4.7.2 打开本目录 `project.godot` → FileSystem 中双击 `scenes/run_test.tscn` → F6。组队后点击「开始 Run」或「快速开始（默认 A/B）」。F5 仍运行旧 main.tscn，F8 停止；直接对 battle_test 按 F6 仍是原独立战斗。

组队：两个模板下拉菜单、各两个起始技能、可选一个特质、种子输入；同模板允许出现两次。长内容与菜单使用滚轮，底部开始按钮固定。没有 Sandbox 属性预设或 SPECIAL 入口。

战斗：顶部显示第几场、路线、存活人数和种子；原六边形移动、攻击、技能、共享卡牌和公开敌人预览继续使用。「放弃本次 Run」打开确认框，取消继续，确认释放战斗并显示结算。

前三场胜利：选择存活成员 → 查看三张技能卡与实际角色/原因 → 空槽新增或选择旧槽并确认替换 → 查看前后构筑和直接联动 →「进入下一场」。取消替换不会刷新候选。「跳过奖励」无补偿；仅一个成员存活时自动选成员，技能仍需手选。第四场不发技能奖励。

结算：胜利 / 失败 / 已放弃，以及路线、种子、轮数、成员状态和实际统计。详情可滚动，底部「相同种子重新组队」「新种子重新组队」固定；返回后是全新 Run，起始两技能恢复，第三槽为空。

运行时职责树（tscn 只保存根节点，子节点由控制器创建；不依赖这些示意名称作为 NodePath）：

```text
RunTest（Control / run_controller.gd）
├─ RunSetupUI：组队与初始校验
├─ BattleFrame
│  ├─ RunHeader：场次 / 路线 / 存活 / 种子
│  └─ SubViewportContainer / SubViewport
│     └─ BattleTest：按需实例化，结算后释放
├─ RunRewardUI：成员、三选一、替换与变化说明
├─ RunResultUI：只读结算与重新组队按钮
├─ AbandonButton：仅战斗与奖励时显示
└─ ConfirmationDialog：确认或取消放弃
```

正常现象：新战斗没有自动显示绿色移动范围；HP / Stress 承接上一战，AP / 牌堆等战斗状态重新初始化；死亡成员不再生成。遇到「配置错误」表示输入、遭遇或结算契约不合法，不会伪装为正常失败或发奖励。

## Stage 11E 历史入口（2026-10-08）

Godot 4.7.2 打开本目录 project.godot → scenes/battle_test.tscn → F6。F5 仍为旧 main.tscn；F8 停止。默认 A/B、敌人、遭遇及棋盘配置保持。

右上「普通角色构筑」：队伍槽 → 正式普通模板 → 三个主动技能槽 → 一个特质槽 →「应用构筑并重新开始战斗」。可选 16 模板、36 技能、16 特质；测试属性预设独立于正式 Stats。长菜单用滚轮滚动；整局重启后生命、AP、压力、状态、冷却、Memory、Trait 次数和牌堆复位，切图与遭遇保留配置。

面板内「技能协同观察」列供给 Setup、利用 Payoff、Package 和当前直接联动。「模拟种子」+「模拟技能三选一」展示 Complement / Bridge / Wildcard 的实际角色、技能与原因；仅调试，不授予技能，不是奖励界面。下方应用按钮固定，详细内容滚动。

scenes/combat_sandbox.tscn → F6 → 顶部「15 · 角色构筑实验室」复用同一面板。Scene16、特殊角色实验室入口及固定配置保持只读；特殊角色不能被普通模板替换。

## Stage 11D 历史入口（2026-10-07）

用Godot4.7.2打开本目录project.godot → 打开scenes/battle_test.tscn → F6。默认仍为A/B与06暗影小队；F5仍运行旧main，F8停止。

右上「普通角色构筑」保留普通配置；「特殊角色实验室」进入战斗沙盒Scene16并打开配置面板。选择重型獒犬/血猎犬、测试战局、压力0/3/4/5、队友站位和已有遭遇，然后点击「应用测试配置并重新开始战斗」。属性、3技能与特质/规则为只读。

重型獒犬测试战局：铁钩、伤害+推开、猛撞。血猎犬可选择相邻、无相邻、双相邻、2HP友军；压力4/5初始只警告，不提前武装。结束血猎犬自己的回合后才ARMED；侧栏公开潜在目标及扣血。可由队友移动离开，或通过普通角色配置给队友装备「安抚」后，在真实回合中减压取消。

scenes/combat_sandbox.tscn按F6后也可在顶部直接选「16 · 特殊角色实验室」；矩形小型/大型地图、重开与遭遇切换保留测试选项。普通「15 · 角色构筑实验室」继续自由编辑18技能/8特质/4预设。特殊角色在普通配置中只能查看，不能更换技能、特质或属性预设。

```text
BattleTest
├─ HexGrid：地形、物件、单位与occupancy
├─ DeckManager：原共享牌库
└─ DebugUI：原状态/手牌/3技能按钮
   ├─ CharacterConfiguration：普通构筑入口
   ├─ SpecialCharacterLab：进入Scene16的入口按钮
   └─ SpecialRules：仅有特殊角色时显示公开规则/风险
CombatSandbox
├─ 工具栏/地图/角色配置/特殊角色配置
├─ SubViewportContainer/SubViewport：复用BattleTest
├─ CharacterArchitectureLab：NORMAL可编辑，SPECIAL只读
└─ SpecialCharacterLab：只改调试战局，应用后整局重建
```

十四套双模式最终验收：Headless 7,599 项、Graphic 7,783 项；Stage11D 专项 412/445 项，失败、Parser/ERROR/WARNING 均为 0。独立数据校验 81 项通过；四个入口两种模式启动均通过。专项33张原生截图完成接触图核对和关键画面原尺寸检查，中文及所需字形正常，固定配置行不与手牌重叠。

小窗口中的嵌入棋盘会自动缩小；扩大运行窗口可提高格子可见性。完整报告与33张原生截图在 ../reports/battle-stage11d/。Food、Hunger、Run、正式Special招募、Meta Unlock、Kennel、Permanent Roster、Permanent Death、Run结束离队、Trauma、Save尚未实现。本阶段只建立数据契约、战斗规则和调试入口；RUN/META元数据不会影响当前战斗。

以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## Stage 11BC 入口历史记录（2026-10-06）

Godot4.7.2打开本目录project.godot，打开 scenes/battle_test.tscn，按F6；F8停止。F5仍为旧main.tscn。普通战斗默认Rect Expanded与06暗影小队。

点击右上角「角色配置 · 构筑实验室」，选A/B、正式默认或四测试属性、三个技能、一个特质；十八技能/八特质无硬锁。草稿显示五属性、公式与当前整数。应用完整重开，关闭不应用；地图/遭遇/重开保留构筑。

点击当前小狗显示基础范围，技能按钮选目标。护阵步/扑袭先选单位、再选相邻空格；右键或Esc取消。完整说明悬停技能按钮查看，预览仅显示关键数值/落点。技能区只有三个按钮与单Trait文本。

scenes/combat_sandbox.tscn按F6；战局15为「角色构筑实验室」，工具栏提供角色配置；原1—14保留。精神实验室压力0/3/5设置准确初态，不提前消耗抗性Trait。

最终13套双模式：Headless 7183项、Graphic 7334项；11BC专项1392/1422项，最终失败/Parser/ERROR/WARNING均0，Orphan Node=0。30张中文截图及四入口双模式启动通过。精神图形首轮限时失败/超时，独立复跑236项通过，失败记录保留。报告/观察/日志/文件清单位于 ../reports/battle-stage11bc/。

Special/固定技能/代价、正式Roster、永久个体、Level/XP、装备、解锁、存档和Meta Progression均未实现。以下为历史记录；当前行为以文档顶部 Stage 12C 为准。

## Stage 11A 入口记录（2026-10-05）

1. 用 Godot 4.7.2 打开 `project.godot`，打开 `scenes/battle_test.tscn`，按 F6；F8停止。F5仍运行旧 `main.tscn`。
2. 默认仍是 Rect Expanded 与06暗影小队。当前小狗的技能区显示三个主动槽与独立「特质：无」，空槽不可点击。
3. 点击右上角「角色配置 · 属性与技能」，选择 A/B，查看生命、攻击力、敏捷、法术强度、沉着；三个下拉框可选择四个原技能或空槽。重复配置会禁用应用按钮。
4. 点击「应用配置并重新开始战斗」后配置生效。关闭弹窗不会改变战斗；配置不热切换。重新开始、切图与切换遭遇均保留当前配置并清空旧战斗状态。
5. 打开 `scenes/combat_sandbox.tscn` 按 F6，选择「15 · 角色架构实验室」，点击工具栏「角色配置」。紧凑测试场方便立即试用技能；切换矩形图遵循原阵型部署。

```text
BattleTest（原场景文件保留）
├─ HexGrid：格子、地形、木箱、玩家与敌人
├─ DeckManager：共享牌库
└─ DebugUI
   ├─ Panel / TurnOrder / HandUI：原状态栏、先攻和手牌
   ├─ Skills：三个主动按钮 + Trait Label
   ├─ CharacterConfiguration：右上配置按钮（运行时创建）
   └─ CharacterArchitectureLab：属性与三槽配置弹窗（运行时创建）
```

沙盒外层拥有独立配置弹窗，通过原控制器重建 SubViewport 中的战斗和诊断；未重复展示普通战斗的配置按钮。最终十二套headless 5755项、graphic 5876项通过，失败/ERROR/WARNING均0；三个入口均通过双模式启动，13张专项中文截图正常。旧sandbox图形截图首轮超时，独立复跑174项通过并保留原记录。报告和截图：`../reports/battle-stage11a/`。以下为历史阶段入口记录。

2026-10-05 验收完成：11组双模式回归，headless 5569项、graphic 5677项，失败/ERROR/WARNING均为0；36组遭遇配置、28组沙盒配置与30次切图通过。最终报告和17张截图位于 `../reports/battle-stage10d/`。 沙盒出生解析先合并地形/物件覆盖，墙、箱、尖刺覆盖均有回退测试；鼠标测试统一等待系统定位事件入队。

## Stage 10D 入口记录（2026-10-03）

1. Godot 4.7.2 打开 `project.godot`，打开 `scenes/battle_test.tscn`，按 F6；F8停止。F5仍是旧 `main.tscn`。
2. 默认矩形扩展战场，左侧两只小狗、右侧暗影小队，中部为战术地形。顶部可切换矩形小图、大图及两张 Legacy 地图。
3. 选择01—18遭遇后点击「加载遭遇」；预览列出阵型与每个敌人的出生职责。「重新开始」保留当前地图和遭遇。
4. 「部署区」开关显示 P=玩家、N=中立、E=敌方；F/M/B/FT/FB为前、中、后、上侧翼、下侧翼槽位。悬停格子的右侧坐标同时显示 axial 与 offset 列行。该开关只改显示。
5. 遭遇实验室提供同一18项配置。机制沙盒14个战局均能切换矩形部署；旧贴近目标的专项夹具仍由相应 Legacy 地图承载。

```text
BattleTest / CombatEncounterSandbox
├─ HexGrid
│  ├─ axial 格子、地形与木箱
│  ├─ DogA / DogB / 敌人实例
│  └─ DeploymentOverlay（运行时创建，默认隐藏）
└─ DebugUI
   ├─ 原侧栏 / 回合 / 技能 / 手牌
   └─ 遭遇、四地图、阵型职责预览、部署区开关
```

正常现象：负q可悬停、棋盘每行等长、玩家在左敌人在右、切图重新分配出生点。部署区不足属于配置校验提示，旧战斗应继续存在。Parser Error、missing script、Invalid access属于异常。源码和配置位于项目目录；`.godot`为可重建缓存，不是交付源码。截图、日志和报告位于项目外 `../reports/battle-stage10d/`。

## Stage 10BC 入口记录（2026-10-03）

1. 用 Godot 4.7.2 打开本目录 `project.godot`，按F8停止旧实例。
2. 打开 `scenes/battle_test.tscn`，按F6；默认仍显示06「暗影小队」。顶部下拉选择09—18，只更新敌人列表；点击「加载遭遇」才开始新战斗。09「钩与獠牙」、10「梦魇狩猎」、11「疫病防线」、12「猎杀区」可分别观察四种新敌人。
3. 侧栏显示小狗压力、恐慌状态和中文敌人意图。精神意图显示压力前后值与恐慌；铁钩显示拉拽落点/尖刺；腐疫显示命中人数；猎手显示瞄准、狙击和失败原因。敌人意图区域可滚动。
4. 点击「目标评分」查看本份预览/锁定意图的合法候选、特征值、权重、分数及原因；窗口不重新计算或执行行动。选择新遭遇、重开与切图仍共用完整战斗初始化。
5. `scenes/combat_encounter_sandbox.tscn` 后F6提供同一18项目录和固定种子；`scenes/combat_sandbox.tscn` 后F6保留战局1—10并增加以下四个实验室。

| 战局 | 可观察内容 / 操作 |
| --- | --- |
| 11 · 精神战斗实验室 | 默认A压力0、B压力3；「压力0/3/5」完整重开并设置双方初始压力；结束小狗回合观察低语/梦魇、压力预览与恐慌后下一自身回合AP减少 |
| 12 · 位置控制实验室 | 铁钩拉入尖刺、刺客意图随新位置刷新；定身阻止推拉，锁链束缚按受害者自身回合计时 |
| 13 · 范围压力实验室 | 「聚集站位 / 分散站位」完整重开；比较半径威胁格和命中2人/1人，执行后查看生命与虚弱 |
| 14 · 猎手实验室 | B初始生命5且在掩体；先瞄准再狙击。移动到墙/箱后、离开射程或救援步可使原目标狙击失败；破坏木箱可恢复动态LOS预览 |

实验室按钮直接加载完整预设，不在当前战斗中修改资源。重开恢复预设；切图完整重开并隔离旧Timer，压力、恐慌、瞄准、状态、冷却、占用和威胁预览从新局生成。敌人先行动时等待当前回合完成再操作小狗。F5仍为原 `main.tscn` 图标/WASD演示。

```text
BattleTest / CombatEncounterSandbox
├─ Background、DeckManager
├─ HexGrid
│  ├─ DogA、DogB（实例压力和状态）
│  ├─ EnemyA—D（复用）及必要额外敌人（实例瞄准和冷却）
│  └─ 格子、木箱
└─ DebugUI
   ├─ 侧栏、回合序列、技能、手牌、预览
   └─ 遭遇选择01—18、敌人列表、目标评分弹窗
CombatSandbox
├─ 战局选择1—14、战场选择、压力/站位预设、统计/事件日志
└─ SubViewport / 同一BattleTest
```

正常现象：中文完整、切换遭遇改变组合、预览不执行行动、恐慌只影响对应小狗下一自身回合、狙击失败保持原目标且清除瞄准。Parser Error、missing script、Node not found、Invalid access 都属于异常。当前地图仍非矩形边界，没有Spawn Slot；新敌人扩展战场截图使用现有13×9 axial布局。

运行截图、检查与边界见 [STAGE 10BC REPORT](../reports/battle-stage10bc/STAGE_10BC_REPORT.md)，事实统计见 [ENEMY ECOLOGY OBSERVATION](../reports/battle-stage10bc/ENEMY_ECOLOGY_OBSERVATION.md)。原始日志与截图在 `../reports/battle-stage10bc/`。以下入口说明为历史记录。

## Stage 10A 入口历史记录（2026-10-02）

1. 在 Godot 4.7.2 打开本目录 `project.godot`，F8 停止旧运行。
2. 打开 `scenes/battle_test.tscn`，按 F6。顶部默认「遭遇：06 · 暗影小队」，棋盘显示两个小狗和四种敌人。
3. 下拉选择遭遇只更新「敌人列表」预览；点击「加载遭遇」开始该配置的新战斗。可用「01 · 初次接触」观察两步兵，用「07 · 支援堡垒」观察两个编号不同的战争号令者。
4. 「重新开始」清空本局运行状态，保留当前遭遇和地图；右侧「战场」下拉框切图并重开；再次加载遭遇恢复该遭遇默认地图。
5. 侧栏敌人意图显示目标与原因，可滚动查看；「目标评分」显示每个合法候选的特征、权重、分数、选中目标和预览/锁定状态。
6. 可选打开 `scenes/combat_encounter_sandbox.tscn` 后 F6：同套功能，标注「10A · 遭遇实验室」，种子64、1280×800窗口。原 `combat_sandbox.tscn` 战局1—10继续保留。

普通入口先攻仍随机；敌人先行动时操作小狗的按钮暂不可用，等待小狗回合即可。F5 保留原 `main.tscn` 图标/WASD演示，不作为新战斗入口。

```text
BattleTest（新遭遇实验室继承此场景）
├─ Background / Color
├─ DeckManager
├─ HexGrid
│  ├─ DogA、DogB
│  ├─ EnemyA—D（按遭遇复用；多余节点隐藏）
│  └─ 运行时格子、木箱、必要的额外敌人
└─ DebugUI
   ├─ Panel / Margin / Info / IntentScroll / EnemyIntents
   ├─ TurnOrder、Skills、HandUI、AttackPreview
   └─ 运行时战场选择、遭遇工具栏、敌人列表、目标评分弹窗
```

截图：`../reports/battle-stage10a/stage10a/04-encounter-sandbox-expanded.png`、`05-encounter-debug-panel.png`、`06-normal-compact-1152.png`。正常现象为中文完整、不同遭遇数量正确、评分与意图目标一致；Parser Error / missing script / Node not found 属于异常，最终启动日志中没有这些错误。以下入口说明为历史记录。

## Stage 9 入口与操作（2026-10-02）

在 Godot 4.7.2 打开 `project.godot`，F8 停止旧实例，打开 `scenes/battle_test.tscn` 后 F6。场景直接显示两个小狗与四种敌人，无需选择沙盒战局。默认扩展地图，顶部切到紧凑地图后仍显示相同四种职业；切图完整重启战斗。普通入口默认随机先攻，敌人先行动时等待其行动完成再操作小狗。

可选沙盒入口：打开 `scenes/combat_sandbox.tscn` 后 F6，选择“10 · 敌人职业实验室”。该战局保持原布局、种子64，仅支持扩展地图，因此地图选择器及切图提示隐藏；统计与事件日志由沙盒提供。

- 右侧敌人列表显示中文名称、职业、生命、当前技能和目标；“已锁定”标识正在执行的快照，其他单位仍是动态预览。
- T/蓝灰色为守护者，S/紫色为暗影刺客，H/绿色为咒术法师，W/橙色为战争号令者。旧步兵保留原标记和颜色。
- 红三角显示当前攻击/减益技能的有效射程与视线；橙色内框显示移动/暗影步的目的地。护卫、强化和治疗通过技能名称及友军目标公开。
- 点击结束当前小狗回合，可观察暗影步、激怒战歌、束缚/虚弱、护卫同伴。通过攻击制造伤员后可观察援护治疗。重开恢复生命、状态、冷却和起手牌。
- 悬停小狗可查看虚弱/定身等状态；状态提示按自身回合显示剩余到期次数。战斗统计和事件日志显示敌人实际技能名称及使用次数。
- 普通场景的 EnemyA/B/C/D 分别绑定守护者/暗影刺客/咒术法师/战争号令者资源。职业名称与行为来自 EnemyData；地图 enemy_type 可覆盖这些默认值。

场景树保持原结构：BattleTest 中 HexGrid 持有 DogA、DogB、EnemyA、EnemyB、EnemyC、新增 EnemyD，以及运行时格子/物件；DebugUI 持有侧栏和玩家卡牌技能。CombatSandbox 通过 SubViewport 创建 BattleTest，再按战局资源替换单位。战局10仍动态创建 Guardian、Assassin、HexMage、WarCaller，不另建职业专用场景。

普通入口截图：`../reports/battle-stage9-entry/stage9/08-normal-expanded_tactical_arena-1152.png`、`08-normal-compact_test_arena-1152.png`；报告见同验收目录 `STAGE_9_BATTLE_ENTRY_REPORT.md`。沙盒历史截图：`../reports/battle-stage9/stage9/06-archetype-lab.png`，统计为同目录 `07-lab-diagnostics.png`。

## Stage 8B 入口与操作（2026-10-02）

- Godot 4.7.2 打开 `project.godot`；先 F8 停止旧运行，再打开 `scenes/battle_test.tscn` 或 `scenes/combat_sandbox.tscn` 后 F6。F5 的原主场景不变。
- 普通战斗顶部、沙盒第二行都有战场下拉框。全部九个沙盒战局均可切换；只有一张支持地图时隐藏下拉框。切图即完整重新开始，棋盘继续自动适配可用区域。
- 新沙盒入口：选择“9 · 战术几何”，默认种子 64、A 首先行动。点击第二行“地面猛击”，再点击 A 自身：三个邻近敌人生命 8→6，A 行动点 3→1。普通战斗不提供这两个调试技能。
- 直线试攻：点击按钮，悬停/点击 A 的相邻格确定六个方向之一；紫色内圆标出有效格，预览显示命中数/总伤害。墙与木箱提前截断，越界截断，单位不会截断。右键/Esc 取消。
- B 的速射/标记猎物及普攻遇到墙或木箱时无合法目标；悬停敌人显示“墙壁阻挡视线”或“木箱阻挡视线”。干扰吠叫可穿过这些阻挡。须先结束 A 回合轮到 B，才能测试 B 的牌与技能。
- 蓝色 U 形标记为掩体；红三角为当前攻击意图的有效区域，橙色内框为当前移动意图目的地。白色悬停、绿色移动等填充保留。范围技能以紫色内圆叠加，不覆盖悬停边框。
- “战斗统计”增加掩体减伤/范围命中计数；完整截图在 `../reports/battle-stage8b/stage8b/`。

```text
BattleTest（现有场景）
├─ Background / Color、DeckManager
├─ HexGrid / DogA、DogB、EnemyA—C、运行时 HexCell / Crate
└─ DebugUI / 原侧栏、预览、技能、手牌 + 运行时 BattlefieldSelector

CombatSandbox（现有场景，UI 由脚本创建）
├─ VBoxContainer / 战局工具栏、战场选择、调试技能、说明
│  └─ SubViewportContainer / SubViewport / BattleTest
└─ AcceptDialog / RichTextLabel（统计/事件日志）
```

以下 Stage 8A 的禁用切图记录属于历史；现由所有战局支持全局切图取代。

## Stage 8A 入口与显示（2026-10-01）

- `scenes/battle_test.tscn`：F6 默认扩展战场；原回合、角色状态、技能、手牌、结束回合界面保留。
- `scenes/combat_sandbox.tscn`：选择“8 · 地形基础”，战场下拉框切换紧凑/扩展地图；切换即重启，重新开始保留当前地图。战局 1—7 下拉框禁用。
- 格子：墙壁叉号、尖刺三角、木箱方框加叉和生命条；移动/攻击/悬停高亮继续独立存在。
- 悬停：尖刺显示环境伤害规则，木箱显示 HP 与阻挡；敌人危险移动意图显示“尖刺 -2”。
- 棋盘沿用可用区域自动等比缩放；鼠标经相同变换逆映射 axial 坐标。未增加相机操作。
- `main.tscn` 与 F5 主入口保持原样；本阶段使用上述战斗场景 F6 验收。


## 第七阶段入口与操作（2026-09-29）

Godot 4.7.2打开 project.godot；先F8停止旧实例，双击 scenes/battle_test.tscn 或 scenes/combat_sandbox.tscn 后F6。两个入口复用同一战斗控制器、角色资源与界面。普通1152×648和沙盒1280×800均完成图形检查；更大窗口棋盘会更清楚。

手牌上方是当前小狗的两个固定技能按钮，显示费用、就绪/冷却。点击后紫色格为合法技能目标；救援步先选友军（含自身），再选其相邻空格。右键/Esc取消，不付AP或冷却。技能/卡牌选择互斥。状态在右侧显示，悬停状态/单位查看说明。角色不符的卡牌变灰但留在手牌；速射默认显示1/0 AP，选中后悬停易伤目标显示实际0费用与伤害预览。

```text
BattleTest
├─ Background / Color
├─ DeckManager
├─ HexGrid / DogA、DogB、EnemyA、EnemyB、EnemyC、运行时HexCell
└─ DebugUI
   ├─ Title、TurnOrder
   ├─ Panel / Margin / Info
   │  └─ Heading、Team、SelectedUnit、Stats、Status、Hex、Separator、EnemyIntents、EndTurn、LastAction、Legend
   ├─ AttackPreview
   ├─ Skills / 两个运行时按钮
   └─ HandUI / 运行时卡牌
```

CombatSandbox另有顶部工具栏、SubViewport内的BattleTest、统计弹窗。保留战局1～5，新增6“角色配合”（种子42）、7“保护与换位”（种子64）。种子只是正常Speed+1d6的输入，不强制角色顺序。

复现：战局6，B标记敌人A→结束B回合→A重咬该敌人，HP8→2。改种子64重开：A猛撞→结束A回合→B速射，敌人8→6→3且速射0费用。战局7，A护卫B，双方结束回合后B受到0伤害；重开后也可让B用救援步移动自身至(2,3)，观察意图变化。

截图：../reports/battle-stage7/stage7/00-normal-entry-skills-cards.png为真实普通入口属性；03-rescue-targeting.png、05-quick-shot-zero.png、07-scenario.png、08-scenario.png、10-stage7-summary.png记录新交互。部分隔离测试截图的速度100/90仅为稳定测试顺序，非角色配置。

## 历史页面记录

以下为前阶段布局与验收记录，当前入口以文档顶部 Stage 12C 为准。

## 2026-09-29 统一入口验收

打开 battle_test.tscn 或 combat_sandbox.tscn 后按 F6，均使用 A：12生命/3行动点/速度4/移动2/伤害4/射程1，B：8生命/3行动点/速度6/移动3/伤害2/射程2。按 F8 停止旧实例后再运行即可。普通场景无需进入沙盒才能体验区别。

手牌上方原攻击预览区在空闲时显示两行角色属性对比，无新增节点；目标预览和悬停信息继续复用此区域。最新普通入口真实属性截图：../reports/entry-unification-20260929/initiative/00-default-speeds.png；沙盒截图：同目录 sandbox/01-scenario.png。battle/ 部分隔离测试截图的速度 100/90 仅用于控制测试顺序。

2026-09-29 交付入口：../reports/battle-stage6/COMBAT_TEST_REPORT.md 已包含启动步骤、场景树及实际截图索引；截图和图形验收来自 2026-09-24 的运行。

## 第六阶段：Combat Sandbox

打开 scenes/combat_sandbox.tscn 后 F6，运行时 1280×800。battle_test.tscn 可单独 F6，使用相同角色基础属性，地图和敌人编组保持各自配置。

```text
CombatSandbox（Control）
├─ VBox（运行时原生 UI）
│  ├─ 工具栏：场景选择、固定种子、种子值、重新开始、战斗统计、事件日志、模拟先攻
│  ├─ 场景说明
│  └─ SubViewportContainer / SubViewport
│     └─ BattleTest（复用当前场景）
│        ├─ Background、DeckManager
│        ├─ HexGrid / 小狗、敌人、运行时格子
│        └─ DebugUI / 属性、行动队列、意图、手牌
└─ AcceptDialog / RichTextLabel：可滚动的统计、事件日志、先攻模拟结果
```

下拉框切换后自动重建战斗；种子改动需点击“重新开始”才应用。统计窗口有关闭按钮及默认焦点反馈；胜负后自动弹出。正式 UI 不显示隐藏骰或总分。悬停非当前单位显示完整属性，不改变行动者；卡牌和合法普攻目标优先保留各自提示。

五个场景依次为行动点决策、普通行动与卡牌、意图操纵、共享手牌压力、速度与先攻。默认起手顺序为打击/冲刺/推击/急救/战术步。共享压力场景 B 初始生命 5/8，其他场景 B 为 8/8；原型 A 为 12/12。

当前截图：../reports/battle-stage6/sandbox/01-scenario.png 至 05-scenario.png 为五个开局；06-initiative-simulation.png 为独立 1000 轮模拟；07b-event-log.png 为实际目标切换日志；08-live-summary.png 为进行中统计；09-victory-summary.png、10-defeat-summary.png 为胜负统计。全部来自实际 Godot 视口，中文已检查。

旧 battle/card/initiative 的本轮回归截图在 ../reports/battle-stage6/ 对应子目录；第五阶段以下场景树仍描述沙盒内部复用的 BattleTest。

## 第五阶段当前入口与场景树

打开 project.godot → scenes/battle_test.tscn → F6；F8 停止。F5 仍运行原图标测试。棋盘格和手牌按钮运行时生成，编辑器静态场景未显示所有格子属正常。

```text
BattleTest（唯一先攻队列、回合与结算）
├─ Background / Color
├─ DeckManager（团队共享牌库）
├─ HexGrid
│  ├─ DogA、DogB
│  ├─ EnemyA、EnemyB、EnemyC
│  └─ Hex_q_r × 63（运行时）
└─ DebugUI
   ├─ Title
   ├─ TurnOrder（新增：本轮顺序和当前/完成/阵亡）
   ├─ Panel / Margin / Info
   │  ├─ Heading、Team、SelectedUnit、Stats、Hex
   │  ├─ Separator、EnemyIntents
   │  └─ EndTurn、LastAction、Legend
   ├─ AttackPreview
   └─ HandUI / Margin / VBox（运行时）
      ├─ Counters
      └─ CardsRow / CardUI × 手牌数
```

青色外圈为当前行动者，只有当前小狗可操作。当前小狗无需重新选人即可使用卡牌，但普通绿色范围需点击它才显示。右侧显示当前单位公开速度；顶部不显示骰点/总分。敌人意图按队列规划顺序展示，当前敌人标记“已锁定”，完成本轮的敌人标记“已行动”，其下次行动仍为预测。

结束按钮只结束当前小狗；敌人回合/切换/终局禁用卡牌与结束按钮。手牌仅每轮补齐。卡面、目标提示、悬停说明与右侧状态栏均为中文。

当前截图来自 ../reports/battle-stage5/（Godot 实际 1152×648 视口）：initiative/00-default-speeds.png 为默认速度；01-enemy-lock.png 为锁定；02-round-two.png 为新轮；03-interleaved-queue.png 为交错队列。cards/02-strike-targeting.png 显示五张中文牌和完整状态栏，其余 cards/ 与 battle/ PNG 覆盖效果、范围及胜负。

隔离测试截图可能显示速度 100/90 等，用于稳定指定队列；当前普通场景默认值为 4/6/5/3/4。下方旧截图和操作描述保留为历史参考，角色当前属性以上方统一入口说明为准。

## 当前界面语言：中文

卡牌：打击、冲刺、战术步、推击、急救。右侧显示玩家回合/敌人回合、生命/行动点、已选单位、坐标、敌人意图、结束回合、操作反馈和图例。单位为小狗 A/B 与敌人 A/B/C，节点名和单位字母标识保留。共享牌库计数与卡牌 Tooltip 同步汉化。

中文最终截图：../reports/chinese-ui/card/02-strike-targeting.png（五种卡与状态栏）、../reports/chinese-ui/09-tooltip.png（完整中文悬停说明）；card/ 与 battle/ 其余截图覆盖回合、目标、攻击和胜负。旧阶段截图是历史英文界面。

## 第四阶段战斗场景

入口 res://scenes/battle_test.tscn，Godot 打开后按 F6。F5 主场景仍为 main.tscn。

~~~text
BattleTest (选择、卡牌结算、回合、动态意图与快照)
├─ Background / Color
├─ DeckManager (团队共享 Draw / Hand / Discard)
├─ HexGrid
│  ├─ DogA、DogB
│  ├─ EnemyA、EnemyB、EnemyC
│  └─ Hex_q_r × 63 (运行时生成)
└─ DebugUI
   ├─ Title
   ├─ Panel / Margin / Info
   │  ├─ Heading、Team、SelectedUnit、Stats、Hex
   │  ├─ Separator、EnemyIntents
   │  └─ EndTurn、LastAction、Legend
   ├─ AttackPreview (手牌上方；普通攻击或卡牌目标提示)
   └─ HandUI
      └─ Margin / VBox (运行时生成)
         ├─ Counters
         └─ CardsRow / CardUI × 手牌数量
~~~

HandUI 显示团队共享计数。卡牌 Button 的内部 Label 忽略鼠标事件，由 Button 消费点击，避免穿透棋盘。未选单位仍允许点击提示选人；费用不足、敌人回合、终局禁用按钮。鼠标进入手牌不产生棋盘 hover。

卡牌模式优先接管 hex 点击；不会意外切换行动者。红色圆环是敌人目标，青色是移动目标，紫色是治疗目标。普通行动范围在卡牌模式隐藏，取消后恢复；橙色敌人目的地、红色危险三角仍可见。右键/Esc 取消当前卡牌；End Turn 自动取消。新回合补牌不选人。

Team 显示全体存活玩家 HP/AP。Intent 仍按敌人顺序显示玩家回合 live 与敌人回合 snapshot。普通攻击 hover 的伤害/HP/AP 预览保持；卡牌模式显示名称、行动者、费用、目标类型/距离和合法目标数。

### 最终截图来源

../reports/battle-stage4/cards/（Godot 真实游戏视口，1152 × 648）：
- 01-opening-hand.png：默认棋盘与五张共享手牌，无选人提示。
- 02-strike-targeting.png：五种卡牌及 Strike 目标。
- 03-dash-targeting.png：BFS 三步目标。
- 04-after-shove.png：推动后的占用与新意图。
- 05-first-aid.png：Dog B 对受伤 Dog A 的治疗目标。
- 06-enemy-turn.png：快照与禁用手牌。
- 07-new-turn.png：保留旧牌、补到五张且无选择。
- 08-card-victory.png：卡牌击杀最后敌人完成胜利。

../reports/battle-stage4/regression/ 的九张截图覆盖原有选择、攻击预览、预留、回合及胜负。除开局/完整战斗外，卡牌边界截图使用隔离测试布局与重排的实际牌实例，可能只显示一张手牌；不是运行时额外获得卡牌功能。测试洗牌种子固定 42，普通游戏默认随机。

旧阶段报告保留为历史参考，第四阶段最终验收以 battle-stage4 为准。

| 入口 | 用途 |
| --- | --- |
| `project.godot` | 在 Godot 4.7 中导入或打开工程 |
| `main.tscn` | 主场景，根节点 `Main` 为 Node2D |
| `Main/Icon` | Sprite2D 图标，挂载 `player.gd` |
| Godot 编辑器 Funplay MCP 面板 | 查看 MCP 服务与插件状态 |
| Codex 设置中的 MCP 服务器 | 查看 `godot` 连接；修改配置后重新加载，必要时重新打开 Codex |

运行入口为 Godot 编辑器的“运行项目”（F6 为当前场景，F5 为项目）。正常现象为显示 Godot 图标，WASD 可移动图标；F8 停止运行。

MCP 验证使用 `get_project_info`、`get_scene_tree`、`get_play_state`、`play_main_scene` 和 `exit_play_mode`。

2026-09-22 验收读取到 `Main(Node2D) → Icon(Sprite2D)`，并通过 Codex 原生 MCP 客户端完成主场景运行与停止，测试后恢复为停止状态。保持 Godot 编辑器开启，才能继续使用编辑器内的 MCP 服务。

## Stage12D — NORMAL Recruitment 与四犬队伍

Setup → V2 Route → Battle → Skill Reward → Recruit（候选/确认/取消/跳过）→ Route；新成员下一战登场。第二招募点最多补至四人。队伍概览为只读弹窗；结算显示来源、招募/死亡历史、参战及最终构筑。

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

## Stage16F-A 入口与窗口复核（2026-11-12）

F5 经 `scenes/balance_startup.tscn` 校验数值后进入 `scenes/survival_campaign.tscn`。组队页「敌人生态实验室」或 F6 `scenes/enemy_sandbox.tscn` 进入临时战斗。已复测潮汐群岛 e03 的普通与最大化窗口、缩放、技能、敌方单步与重置。默认潮汐场另以 agent-desktop MCP 验证开始战斗及最大化。普通窗手牌文字密，日志展开会压缩战斗区，20 图完整视觉矩阵仍待验。 [窗口证据](../reports/stage16f_a/STAGE16F_PERFORMANCE_BASELINE.md#窗口检查)

## Stage16F-B 内容整合战役入口（2026-11-18）

F5 后在组队页点「内容整合战役」，也可对 `scenes/content_integration_campaign.tscn` 按 F6。选择地图、编组、Seed 和两只待命测试小狗后点「开始测试 Run」。战斗页显示目标、机关状态和当前可操作项。结算后从卡牌奖励页返回整合路线，可进入下一场或结束测试。重开入口会继续最后一次已保存的测试状态。 [桌面入口](../reports/stage16f_b/evidence/desktop-final/01-entry.png)

## Stage16F-C 内容整合冒险入口（2026-11-19）

F5 后在组队页点「内容整合战役」，进入 `scenes/content_integration_adventure.tscn`。在「编辑构筑」选择两只测试犬，设定 Seed 后点「开始整合冒险」。路线图显示相连房间、消耗口粮、事件线索和章节 Boss。用「存档」菜单保存，再从「继续整合冒险」进入已保存的房间。Stage16F-B 手选战斗可从 `scenes/content_integration_campaign.tscn` 按 F6 打开。 [路线截图](../reports/stage16f_c/evidence/final/graphics/chapter-1-route.png)
