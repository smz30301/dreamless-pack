# 集中数值配置

`characters.json`、`enemies.json`、`cards.json`、`skills.json` 是当前正式数值的权威来源。
同名 `.tres` 保留类型、稳定 ID、引用、顺序、目标规则和历史/测试默认值；正式目录与启动装配会覆盖其中的数值。
`balance_schema.gd` 是结构白名单，不保存另一套正式数值。Stage16C起，正式玩家伤害的基础值与系数以cards/skills中的damage_formulas为准；原values.amount/scaling_terms保留Resource和历史测试默认值，不再作为这些伤害效果的公式来源。枚举、RNG算法和测试专用内容保持现有来源。

配置在进程首次使用时完整校验并缓存。普通攻击、技能、抽牌和详情查询不重新读取文件。
停止游戏后修改配置，再按 F5 启动。活动游戏拒绝热改共享 Resource。
配置错误显示在启动页，Meta 和 Run 服务进入只读保护，不尝试修复存档。

## 普通永久个体

模板中心、移动、攻击范围或生成参数发生变化时，增加 `generation.version`。
`history/generation_v1.json` 是原 v0/v1 个体的冻结依据，不能编辑。
从版本 N 升级前，导出 `BalanceDataService.generation_profile(N)` 为
`history/generation_vN.json`，在 `generation_archives` 登记版本、规范路径和文件 SHA256。
必须保留 1 至当前版本之前的所有版本；缺档、重复、错误 SHA 或缺少合法生成组合均拒绝启动。
旧个体保持出生属性、行动参数、Seed 和版本；新个体使用当前版本。

## 文件职责

- `balance_data_service.gd`：严格读取、缓存、版本解析和 Resource 装配。
- `balance_schema.gd`：现有资源/ID/字段/类型/范围白名单；扩展内容时需审查更新。
- `balance_startup.gd`：加载成功后进入现有主菜单，错误时显示原因。
- `history/`：只用于解析和验证历史出生记录，不作为现行模板数值来源。

完整迁移字段与原值见项目外 `reports/stage16b/final-evidence/MIGRATION_FIELDS.json`。

## 伤害公式与进行中冒险

cards/skills使用schema_version 2，新增damage_formulas与damage_descriptions。角色和敌人配置仍为schema_version 1。fixed必须无系数，attribute_scaled必须有显式合法系数；重复JSON键、未知属性、非法数值和未覆盖正式伤害效果均拒绝启动。说明模板仅引用本卡牌/技能的稳定效果资源ID。

新Run固定保存规则2的完整公式表和指纹；后续修改当前JSON只影响之后创建的Run。格式1至5旧档绑定SHA保护的history/damage_v1.json，保存为格式6后继续规则1。不要编辑历史文件。保存格式、伤害规则、公式指纹和出生generation版本分别管理。

伤害公式快照不冻结敌人属性、消耗、条件阈值、Trait或非伤害效果配置；修改这些内容仍需另行处理跨版本兼容。数据服务在首次准备后缓存，活动游戏禁止热改。
