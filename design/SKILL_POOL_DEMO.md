# Demo 技能池与三槽合同

定义 8 种 Demo 普通狗、8 名 Demo 特殊角色与教习的技能选择。来源为《POST_CARD_TACTICAL_DESIGN》《SKILL_AND_UPGRADE_MODEL》、执行计划和实际技能资源目录。

## 技能与来源

直接沿用既有技能 ID；属性缩放、AP、基准范围与冷却读正式配置。锚定阵脚指资源 brace，基础戒备为另一动作。六边形地形反制可使用合法位移技能，也可使用正常步行或远程。

| 技能 ID | 名称 | 职责标签 | 教习 |
| --- | --- | --- | --- |
| ambush | 伏袭 | SINGLE,DEBUFF | 依赖首次命中与行动记忆；保留给既有配置验证 |
| arcane_barrier | 奥术壁垒 | TERRAIN,CONTROL | 须先验收临时物件和地图连通性 |
| arcane_bolt | 奥术弹 | SINGLE | 可教 |
| arcane_burst | 奥术爆裂 | AOE | 可教 |
| backstab | 背刺 | SINGLE,EXECUTE | 可教 |
| battering_ram | 猛撞 | FORCE_MOVE,DEBUFF | 可教 |
| binding_curse | 束缚咒 | CONTROL | 可教 |
| bodyguard | 护卫 | PROTECT | 可教 |
| brace | 锚定阵脚 | PROTECT | 可教 |
| calm_rally | 安抚 | STRESS | 可教 |
| chain_spark | 连锁电弧 | AOE | 可教 |
| cleave | 横扫 | AOE | 可教 |
| disrupt | 断术 | CONTROL | 意图封锁优先用于读心固定槽验证 |
| disrupting_howl | 扰乱嚎叫 | AOE,DEBUFF | 可教 |
| execute | 处决 | SINGLE,EXECUTE | 可教 |
| follow_through | 追势 | SINGLE | 可教 |
| fortifying_hymn | 坚心颂 | HEAL,STRESS | 多效果结算先由坚心颂场景单验 |
| ghost_retreat | 脱影 | MOBILITY,PROTECT | 可教 |
| gravity_grip | 引力牵引 | FORCE_MOVE,CONTROL | 跨层拉拽落点的读档测试后加入 |
| guard_breaker | 破阵击 | SINGLE,ANTI_GUARD | 可教 |
| hamstring | 断筋 | SINGLE,CONTROL | 可教 |
| heavy_blow | 重击 | SINGLE | 可教 |
| hold_the_line | 守住阵线 | PROTECT | 可教 |
| inspire | 鼓舞 | BUFF | 可教 |
| interpose | 介入 | MOBILITY,PROTECT | 可教 |
| mark_prey | 标记猎物 | DEBUFF | 可教 |
| mend | 治疗 | HEAL | 可教 |
| overrun | 越阵 | MOBILITY,PROTECT | 可教 |
| phase_exchange | 相位互换 | MOBILITY | 双端合法落点的 UI 待验收 |
| pin_down | 钉制 | FORCE_MOVE,CONTROL | 多效果顺序与先后控制待验证 |
| pounce | 扑袭 | SINGLE,MOBILITY | 可教 |
| protector_step | 护阵步 | MOBILITY,PROTECT | 可教 |
| repulsion_pulse | 斥力波 | FORCE_MOVE,CONTROL | 多目标强制位移待地图兼容测试 |
| rescue_step | 救援步 | MOBILITY | 可教 |
| shared_burden | 共担 | HEAL,STRESS | 压力转移与免疫边界待角色实测 |
| shield_bash | 盾击 | SINGLE,ANTI_GUARD | 可教 |

实验室 `ground_slam_test`、`line_attack_test` 为测试资源，不进入池。后续任何角色专属效果仅归所属固定槽，不可被教习传授。没有足够合法候选时，教习不提供该目标的确认按钮。

## 普通狗

A 和 B 给出两个可替换槽的默认候选，后续从可教池换入技能。推荐第一章首发柯基与金毛，输出、范围、保护、治疗和控制齐全。

| 犬种 ID | 名称 | 核心 Q | 可替换 W | 可替换 E |
| --- | --- | --- | --- | --- |
| CORGI | 柯基 | heavy_blow | bodyguard | cleave |
| GERMAN_SHEPHERD | 德国牧羊犬 | guard_breaker | interpose | hold_the_line |
| BORDER_COLLIE | 边境牧羊犬 | arcane_bolt | binding_curse | inspire |
| GOLDEN_RETRIEVER | 金毛 | mend | arcane_burst | binding_curse |
| BEAGLE | 比格犬 | mark_prey | pounce | rescue_step |
| DOBERMAN | 杜宾犬 | execute | hamstring | brace |
| HUSKY | 哈士奇 | battering_ram | heavy_blow | overrun |
| TIANYUAN_HOUND | 中华田园犬 | pounce | mend | chain_spark |

## 特殊角色

| 角色 ID | Q | W | E |
| --- | --- | --- | --- |
| CLOCKWORK_POINTER | heavy_blow | cleave | brace |
| CONDUCTOR | arcane_bolt | binding_curse | inspire |
| MAGNET | shield_bash | interpose | battering_ram |
| MINDREADER | arcane_bolt | disrupt | mend |
| CREDITOR | backstab | hamstring | rescue_step |
| LONER | execute | ghost_retreat | mark_prey |
| DECOY | heavy_blow | hold_the_line | cleave |
| DEAF_HOUND | pounce | overrun | pin_down |

角色装配校验包含三个不同的技能 ID、至少一个输出（SINGLE／AOE／EXECUTE）、至少一个应对（MOBILITY／PROTECT／CONTROL／HEAL），以及不存在三个技能共有的标签。固定槽禁止被学习覆盖。普通单位同槽不重复购买，每局至多两次学习，选定后仍须通过合同。

## 自检清单

- [x] 36 个正式技能各有一到两个标签。
- [x] 8 名普通狗与 8 名特殊角色的三槽均通过合同。
- [x] 可教池和排除理由可追溯；特殊固定槽与练习资源不进入课程。

## 待定

地图宽度、尖刺布局和敌人站位需验证仅凭三基础动作也有通关路径。数值取正式配置初值，P6 再调平衡。
