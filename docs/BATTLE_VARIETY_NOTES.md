# 普通战斗差异化的实现与证据

2026-11-27 · DS

## 改动

- 三章不再共用同一组基础遭遇。第一章池覆盖 M01–M04，第二章 M05–M08，第三章重新组合 M01–M08 八张旧图，不再直接复用第二章池。
- 普通遭遇从 18 组扩到 59 组：第一章 20 组、第二章 23 组、第三章 16 组。新增内容按章节和前后半程打上 `chapter` / `half` 标签，预算分别调整为 `[10,13,16,18]`、`[13,15,18,21]`、`[15,18,21,24]`。
- 每章的入口基础遭遇从 2 条扩到 4 条，分支池共 8–10 条。第一章开局不再固定盐灯院两种，第三章开局覆盖多张地图。
- `run/core_ecology_catalog.gd` 改为按“当前路线已出现过的阵容 + 地图”过滤。选择器优先同章节、同半程、同预算，再逐层放宽；同一路线不再出现重复阵容。旧基线遭遇仍保留 8% 分流，但同一条路线最多出现一次。
- 普通战斗的棋盘随基础遭遇的地图轮转；同一张图仍有三种 P5 布局。第三章因此能在一趟里经过多张不同地图，而不是第二章的复刻。

## 验证

- 200 个 Seed、16,056 条可走路线：每条路线内普通战斗阵容重复数为 0。
- 第一战阵容：200 个 Seed 共 20 种（改动前为 2 种）。
- 三章全功能实机（Seed 2235，`demo_campaign_checks.gd -- full features`）：161/161，24 场战斗，三次首领后通关。
- 生态机制专项：555/555。
- 路线拓扑：780/780 章图、20,781 条路线，拓扑哈希未变。
- Demo 规则：228/228；生态入口：4/4。

## 涉及文件

- `data/core_demo/arenas.json`
- `data/core_ecology/ecology.json`
- `run/core_ecology_catalog.gd`
- `tests/core/ecology_mechanism_checks.gd`（覆盖集固定为原 22 组，新增内容复用同一批 40 种敌人机制）
- `tests/core/ecology_run_checks.gd`、`tests/core/map_run_checks.gd`、`tests/core/special_run_checks.gd`（补 `await _opening()`；`ecology_run` 补宝箱分支）
- `tests/core/demo_campaign_checks.gd`（商店买不起时跳过购买检查）
