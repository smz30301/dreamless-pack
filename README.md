# 群犬无梦 / The Dreamless Pack

回合制 PVE 六边形战棋与 Roguelike 三章冒险的 Godot 4.7.2 Demo。

## 运行

1. 用 Godot 4.7.2 的项目管理器导入本目录的 `project.godot`。
2. 首次导入会扫描并生成资源缓存，等待完成。
3. 按 **F5** 启动，进入标题页后点「新游戏」。

也可以在 PowerShell 中启动：

```powershell
$godot = '..\..\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --editor --import
& $godot --path .
```

本目录不包含 `.godot/` 导入缓存。第一次打开或直接用命令行运行前，必须先让 Godot 完成一次导入；否则纹理尚未生成，画面会缺资源。

## 玩法

- 新游戏选择 2–4 只小狗，每只配三个技能，确认 Seed 后出发。
- 每章 7 列、15 层房间；第 9 层为宝箱，第 15 层为营地，第 16 层为首领，第 17 层章末结算。
- 战斗中点击空地移动，点击敌人普攻；`Q/W/E` 选技能，`B` 打开背包。
- 第一、二章首领后可继续或撤离，第三章首领后确认完成冒险。
- 存档目录为 `%APPDATA%\DogDungeon Art Demo`，该目录名为兼容旧存档保留，不影响游戏显示名称。

## 验证基线

- 核心规则：373/373
- 战役入口：20/20
- 四犬 Seed 2235 三章完整试玩：146/146
- 生态入口：4/4
- 标题页：39/39，另有 1280×720、960×540 实机截图
- 按钮反馈与四犬存档/部署：22/22
- 事件面板 960×540、1280×720：36/36

## 目录

```text
project.godot            工程入口
run/                     核心战役、事件、战斗、存档
data/                    事件目录、生态、遗物和平衡数据
scenes/                  主场景与测试场景
presentation/            UI、像素美术和按钮反馈
assets/                  角色、战场、UI 与素材授权登记
tests/core/              核心规则、战役、生态和界面检查
design/                  事件设计与逐选项参数表
docs/                    架构与交接资料
```

更详细的美术、事件和历史验证说明见 `DEMO_README.md`、`PROJECT_BRIEF.md`、`PAGE_MAP.md` 和 `CHANGELOG.md`。

## 许可与素材

代码以根目录 `LICENSE`（MIT）发布。素材清单与逐项来源见 `assets/demo/ASSET_LICENSE_REGISTRY.csv`；其中 GDQuest 的 CC BY-NC-SA 4.0 美术条目标为「参考，未引入」，本仓库不包含该批素材。若后续引入，需按该条款的非商业要求处理。
