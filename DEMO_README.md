# 群犬无梦 / The Dreamless Pack · 三章 Demo

在 Godot 4.7.2 的项目管理器点「导入」，选中本目录的 `project.godot`，打开后按 **F5**。正常启动后出现以暗色地牢过道为背景的「群犬无梦 / The Dreamless Pack」标题页。选择「新游戏」，选择 2–4 只小狗、分别为每只配三个技能并完成开局确认。每章从六个普通战入口中任选其一，点地图节点后在右栏确认进入。第 9 层进入宝箱后点「开启宝箱」，三章分别可领取 8、10、12 残响。第 15 层是营地。战斗中点击空地移动、点击敌人普攻；Q/W/E 选择技能，B 打开背包。第一、二章首领之后可继续或撤离。第三章首领之后选择「确认完成冒险」。用原有两章存档继续时，第二章首领之后可通关。

也可在本目录用 PowerShell 启动。首次导入可能需要几秒。

```powershell
$godot = '..\..\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --editor --import
& $godot --path .
```

本 Demo 使用 Godot 4.7.2 Compatibility。首次导入的资源进度属于正常现象。若启动提示 OpenGL 初始化失败，应检查设备的 OpenGL 驱动。若提示存档无法写入，应检查 Windows 下 `%APPDATA%\DogDungeon Art Demo` 的写入权限。已有 Demo 进度时，启动新冒险会弹出替换确认。用户目录名 `DogDungeon Art Demo` 为兼容旧存档保留，不影响游戏显示名称。

## 资源与运行边界

- 小狗采用 64×64 画布、四种毛色、两种基础轮廓及四方向步态。短身尖耳犬和长腿垂耳犬分别使用逐向锚点。矿帽、皮帽、背包和项圈共 32 张部件层，运行时从犬 ID 取得预设搭配。
- 棋盘使用固定逻辑格径及 2D 纵深投影，窗口按宽高比整体缩放。高地层级和预警统一映射到原有轴向坐标。精英与首领使用临时像素造型，恐惧低语者沿用变色的首领剪影。
- 357 张 PNG 和运行时绘制均为项目原创。字体从系统选择，Windows 优先使用微软雅黑。像素路径、生成源码和逐项授权登记位于 `tools/demo_art_details.py`、`tools/build_demo_art.py`、`tools/build_battlefield_art.py`、`assets/demo/ASSET_LICENSE_REGISTRY.csv`。
- 代码以根目录 `LICENSE`（MIT）发布。授权登记中 GDQuest 的 CC BY-NC-SA 4.0 美术条目标为「参考，未引入」，本仓库不包含该批素材；若后续引入，需按该条款的非商业要求处理。
- 当前交付为可编辑 Godot 工程。普通敌人为静态像素立绘，受击和治疗使用运行时反馈；角色纸娃娃部件及完整动作库后续可扩充。

## 专属精英和首领战场

| 章节 | 精英与战场 | 首领与战场 |
| --- | --- | --- |
| 盐钟外廊 | 铁索记账官 / 黑帆船坞，断纹典狱 / 圣钉刑场 | 断针钟尉 / 断钟回廊 |
| 沉炉深庭 | 余烬守炉人 / 脊刺荒坛，熔刻监工 / 双祭坛裂原 | 不熄炉心 / 熔管工坊 |
| 噩梦回路 | 闸门执卒 / 囚笼月台，高缝扳爪 / 绞盘矿井，错拍司犬 / 折叠剧场 | 恐惧低语者 / 脑室回路 |

配对位于 `data/core_demo/fixed_arenas.json`，地格与机关来自 `battlefield_lab/definitions/`。剩余十张特殊地图可在实验室查看。

## 战场重绘样图

M01 盐灯院和 M05 叠墙阶场使用原创矩形石室底板。M01 以暖光池、后墙投影和灯笼贴花表现院落。M05 以每级 13 像素的前向和侧向立面区分三级阶台，西坡两段各有四级带暗侧壁的踏步。内墙与角色按 Y 排序。待机时用圆点提示鼠标落点，M05 用较亮的暖白圆心。按 `1`、`2`、`3` 或 `Q/W/E` 显示当前行动可选格，确认、Esc 或右键收起。其余六张战场沿用原地板。

参考项目均为观察构图、材质和交互，未引入第三方图块或代码。墙体与石砖参考 [Flare](https://github.com/flareteam/flare-game) 和 [Dungeon Crawl Stone Soup Tiles](https://github.com/crawl/tiles)。局部照明参考 [Godot 2D Lights and Shadows](https://github.com/godotengine/godot-demo-projects/tree/master/2d/lights_and_shadows)。行动提示与坐标分层参考 [GDQuest Tactical RPG Movement](https://github.com/gdquest-demos/godot-2d-tactical-rpg-movement) 和 [Hex Strategy Map Free](https://github.com/JavierIslas/hex-strategy-map-free)。

在工程目录运行以下命令，可复现两张底板、授权登记和 M08 裁切夹具。接着运行下文的导入及 `art_demo_checks.gd`，可复拍待机、移动、悬停、墙前后站位和西坡上下双犬。图形检查读取裁切夹具时，会在 960×540 的 M08 战斗里临时显示围墙和前沿。实机截图、日志及改前备份位于 `../art_demo_evidence/battlefield-m05-steps/`。

```powershell
py -X utf8 tools/build_battlefield_art.py
py -X utf8 tools/build_demo_art.py --registry-only
$env:DOGDUNGEON_BATTLEFIELD_FIT_PREVIEW = Join-Path $env:TEMP 'dogdungeon-M08-fit.png'
py -X utf8 tools/build_battlefield_art.py --fit-preview $env:DOGDUNGEON_BATTLEFIELD_FIT_PREVIEW
```

## 验证与材料

- 三章全功能实机以 Seed 2235 完成 24 场战斗并通关。专属配对、机关和读档专项在 960×540 与 1280×720 各通过 95 项。截图与执行日志位于 `../art_demo_evidence/three-chapter-campaign/`。
- 旧版美术总检回归 575/575。组队页换犬后底部已选计数即时刷新，两档分辨率均已复核。
- 两章版本历史记录：Seed 2235 使用正式流程打完 17 场战斗，进入胜利结算。早期完整图形运行 90/90，含商店、事件、营地、战后结算和章末截图。M05 修订后无窗口复跑 84/84。
- 1280×720 和 960×540 各检查八张地图的三种布局。图形检查 563/563，含西坡双犬脚底、围墙遮挡和行动格显隐。M05 的 960×540 实机悬停圆心为 5×5 像素。另通过战中读档 14/14、地图机制 47/47、地图显示 21/21、输入回归 37/37 和 Demo 规则 228/228。
- 36 个正式基础技能、33 个专精技能、2 个沙盒测试技能均有独立轮廓。63 个敌方和召唤单位共有 50 种透明度轮廓。部分旧遭遇单位与临时首领仍共用轮廓。EC01/EC04、EC02/EC06、EC08/EC13 使用正式战斗界面作测试同屏部署，正式遭遇沿用原有敌人组合。
- 验证脚本位于 `tests/core/`。输入测试中的生命值按核心战役现行换算校验，主工程使用更早的原始生命值断言。
- 角色与技能美术的验收材料位于 `../art_demo_evidence/art-clarity-followup/`。工程源码、配置、资产、测试和文档可提交。`.godot/` 导入缓存、临时用户目录、日志及改前备份用于核对。

## 复跑辨识度与战役检查

在本工程目录使用 PowerShell。检查命令使用单独的临时用户目录。

```powershell
$godot = '..\..\Godot_v4.7.2-stable_win64_console.exe'
py -X utf8 tools/build_demo_art.py
if ($LASTEXITCODE -ne 0) { throw '素材生成失败' }

function Invoke-DemoCheck([string[]]$GodotArgs) {
    $priorAppData = $env:APPDATA
    $priorCaptures = $env:DOGDUNGEON_ART_CAPTURES
    try {
        $env:APPDATA = Join-Path $env:TEMP ('dogdungeon-art-' + [guid]::NewGuid())
        $env:DOGDUNGEON_ART_CAPTURES = Join-Path $env:APPDATA 'screenshots'
        New-Item -ItemType Directory -Force -Path $env:DOGDUNGEON_ART_CAPTURES | Out-Null
        & $godot --path . @GodotArgs
        if ($LASTEXITCODE -ne 0) { throw "Godot 检查失败 $GodotArgs" }
    } finally {
        $env:APPDATA = $priorAppData
        $env:DOGDUNGEON_ART_CAPTURES = $priorCaptures
    }
}

Invoke-DemoCheck @('--headless', '--editor', '--import')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/demo_campaign_checks.gd', '--', 'smoke')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/demo_campaign_checks.gd', '--', 'full', 'features')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/map_route_checks.gd')
Invoke-DemoCheck @('--resolution', '960x540', '--script', 'res://tests/core/demo_campaign_checks.gd', '--', 'smoke', 'features')
Invoke-DemoCheck @('--resolution', '1280x720', '--script', 'res://tests/core/demo_campaign_checks.gd', '--', 'full', 'features')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/demo_campaign_checks.gd', '--', 'legacy', '../art_demo_evidence/route-v4/route.json')
Invoke-DemoCheck @('--resolution', '960x540', '--script', 'res://tests/core/fixed_campaign_checks.gd')
Invoke-DemoCheck @('--resolution', '1280x720', '--script', 'res://tests/core/fixed_campaign_checks.gd')
Invoke-DemoCheck @('--script', 'res://tests/core/map_run_checks.gd', '--', 'normal', '2235', 'advance')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/map_mechanism_checks.gd')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/map_visual_checks.gd')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/input_state_checks.gd')
Invoke-DemoCheck @('--headless', '--script', 'res://tests/core/demo_rules_checks.gd')
Invoke-DemoCheck @('--script', 'res://tests/core/art_demo_checks.gd')
```
