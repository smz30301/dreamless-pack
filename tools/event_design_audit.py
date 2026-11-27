#!/usr/bin/env python3
"""事件设计静态体检（只读）。

用途：在事件数据提交后，快速检查结构、章节池、选项一致性、效果处理器覆盖，
以及进入问号节点前的信息泄漏。行为层（实际结算、数值增减）由
tools/event_pool_probe.gd 与 tests/core 的事件用例覆盖。

用法：
    py tools/event_design_audit.py [--json out.json]

退出码：0 = 无硬性问题；1 = 有硬性问题；2 = 无法读取数据。
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "data" / "core_demo" / "content.json"
ARENAS = ROOT / "data" / "core_demo" / "arenas.json"
EVENTS_GD = ROOT / "run" / "core_events.gd"
VIEW_FILES = [
    ROOT / "run" / "core_route.gd",
    ROOT / "run" / "core_route_canvas.gd",
    ROOT / "run" / "core_adventure_view.gd",
]

MAX_EVENT_NODES_PER_CHAPTER = 5   # route compositions cap (probe: 4.49 avg / 5 max)
MAX_EVENT_NODES_PER_RUN = 15       # 5 per chapter x 3
MAX_CHOICES = 3
MIN_CHOICES = 2

problems: list[str] = []
warnings: list[str] = []
info: list[str] = []


def fail(msg: str) -> None:
    problems.append(msg)


def warn(msg: str) -> None:
    warnings.append(msg)


def load_json(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        fail(f"无法读取 {path.relative_to(ROOT)}：{exc}")
        return {}


def handler_cases() -> set[str]:
    """从 core_events.gd 的 match spec[2] 中收集已实现的效果类型。"""
    try:
        source = EVENTS_GD.read_text(encoding="utf-8")
    except OSError as exc:
        fail(f"无法读取 {EVENTS_GD.relative_to(ROOT)}：{exc}")
        return set()
    match = re.search(r"match\s+spec\[2\]:\s*\n(.*?)(?:\n\treturn|\n\nstatic)", source, re.S)
    if not match:
        return set()
    return set(re.findall(r'^\t\t"(?P<name>[a-z0-9_]+)":', match.group(1), re.M))


def chapter_pools(arenas: dict) -> dict[int, list[str]]:
    pools: dict[int, list[str]] = {}
    for index, chapter in enumerate(arenas.get("chapters", []), start=1):
        pools[index] = list(chapter.get("events", []))
    return pools


def check_structure(events: dict, recruits: dict) -> None:
    if not events:
        fail("content.json 没有任何 events。")
        return
    names: dict[str, str] = {}
    stories: dict[str, str] = {}
    for event_id, event in events.items():
        if not isinstance(event, dict):
            fail(f"{event_id} 不是对象。")
            continue
        name = str(event.get("name", "")).strip()
        story = str(event.get("story", "")).strip()
        choices = event.get("choices", [])
        if not name:
            fail(f"{event_id} 缺少 name。")
        elif name in names:
            fail(f"{event_id} 与 {names[name]} 事件名重复：{name}")
        names[name] = event_id
        if not story:
            fail(f"{event_id} 缺少 story。")
        elif story in stories:
            warn(f"{event_id} 与 {stories[story]} 故事文本完全相同。")
        stories[story] = event_id
        if len(story) > 120:
            warn(f"{event_id} 故事 {len(story)} 字，战斗前阅读可能过长（建议 ≤120）。")
        if not isinstance(choices, list) or not (MIN_CHOICES <= len(choices) <= MAX_CHOICES):
            fail(f"{event_id} 选项数 {len(choices)}，应为 {MIN_CHOICES}–{MAX_CHOICES}。")
            continue
        for index, choice in enumerate(choices):
            if not isinstance(choice, list) or len(choice) < 4:
                fail(f"{event_id} 选项 {index + 1} 不是至少四元组。")
                continue
            label, caption, effect, param = choice[0], choice[1], choice[2], choice[3]
            if not str(label).strip():
                fail(f"{event_id} 选项 {index + 1} 缺少标题。")
            if not str(caption).strip():
                fail(f"{event_id} 选项 {index + 1} 缺少代价/结果说明。")
            if len(str(caption)) > 90:
                warn(f"{event_id} 选项 {index + 1} 说明 {len(str(caption))} 字，按钮内可能截断（建议 ≤90）。")
            if effect == "recruit":
                if param not in recruits:
                    fail(f"{event_id} 选项 {index + 1} 招募目标 {param!r} 不存在于 recruits。")


def check_handlers(events: dict) -> None:
    implemented = handler_cases()
    if not implemented:
        warn("未能从 core_events.gd 解析效果分支，跳过处理器覆盖检查。")
        return
    info.append("已实现效果：" + "、".join(sorted(implemented)))
    used: set[str] = set()
    for event_id, event in events.items():
        for index, choice in enumerate(event.get("choices", [])):
            if len(choice) < 4:
                continue
            effect = str(choice[2])
            used.add(effect)
            if effect not in implemented:
                fail(f"{event_id} 选项 {index + 1} 的效果 {effect!r} 没有结算分支。")
    unused = implemented - used
    if unused:
        info.append("已实现但当前事件未使用：" + "、".join(sorted(unused)))


def check_chapters(events: dict, pools: dict[int, list[str]]) -> None:
    referenced: dict[str, list[int]] = {}
    for chapter, pool in pools.items():
        if not pool:
            fail(f"第 {chapter} 章事件池为空。")
        if len(pool) != len(set(pool)):
            fail(f"第 {chapter} 章事件池有重复 ID。")
        for event_id in pool:
            if event_id not in events:
                fail(f"第 {chapter} 章事件池引用了不存在的事件 {event_id}。")
            referenced.setdefault(event_id, []).append(chapter)
    unused = sorted(set(events) - set(referenced))
    if unused:
        warn("已定义但未进入任何章节池：" + "、".join(unused))

    general = sorted(e for e, chapters in referenced.items() if len(chapters) == 3)
    specific = {c: sorted(e for e, chapters in referenced.items() if chapters == [c]) for c in pools}
    mixed = sorted(e for e, chapters in referenced.items() if 1 < len(chapters) < 3)
    if mixed:
        warn("只出现在部分章节、但不是单章专属的事件（跨章复用）：" + "、".join(mixed))

    info.append(f"通用事件 {len(general)} 个：" + ("、".join(general) if general else "无"))
    for chapter in pools:
        info.append(f"第 {chapter} 章专属 {len(specific[chapter])} 个：" + ("、".join(specific[chapter]) if specific[chapter] else "无"))

    if len(pools) >= 2 and set(pools.get(2, [])) == set(pools.get(3, [])):
        fail("第三章与第二章事件池完全相同，第三章没有自己的问号内容。")
    for chapter, pool in pools.items():
        if len(pool) < MAX_EVENT_NODES_PER_CHAPTER:
            warn(f"第 {chapter} 章池只有 {len(pool)} 个事件；若仍按章内池轮转，单章最多 {MAX_EVENT_NODES_PER_CHAPTER} 个事件节点，必然重复。")
    unique_in_run = len(set().union(*pools.values())) if pools else 0
    if unique_in_run < MAX_EVENT_NODES_PER_RUN:
        fail(f"三章合计可用事件 {unique_in_run} 个，少于一趟最多 {MAX_EVENT_NODES_PER_RUN} 个事件节点，整趟不可能不重复。")
    else:
        info.append(f"三章合计可用事件 {unique_in_run} 个，满足一趟最多 {MAX_EVENT_NODES_PER_RUN} 个事件节点的不重复下限。")

    for chapter, pool in pools.items():
        recruit_events = 0
        recruit_first = 0
        for event_id in pool:
            event = events.get(event_id, {})
            effects = [str(c[2]) for c in event.get("choices", []) if len(c) >= 3]
            if any(e in ("recruit", "p3_recruit") for e in effects):
                recruit_events += 1
                if effects and effects[0] in ("recruit", "p3_recruit"):
                    recruit_first += 1
        share = 100.0 * recruit_events / max(1, len(pool))
        info.append(f"第 {chapter} 章招募事件 {recruit_events}/{len(pool)}（{share:.0f}%），招募放在首选项 {recruit_first} 个。")
        if share > 34:
            fail(f"第 {chapter} 章招募事件占比 {share:.0f}%，超过 1/3；事件会重新退化为招募入口。")
        if recruit_first > 1:
            warn(f"第 {chapter} 章有 {recruit_first} 个事件把招募放在首选项，首屏仍会像招募列表。")


def check_leaks() -> None:
    patterns = [
        (r"events\[node\.content\]\.name", "路线描述直接显示事件名"),
        (r"event_definition\(data, node\)\.story", "节点详情提前显示事件故事"),
        (r"item\.has\(\"recruit\"\)", "卡特勘察追加招募对象名"),
        (r"可能转入战斗", "提前暴露事件隐藏战斗分支"),
        (r"可能通向商店", "提前暴露事件隐藏商店分支"),
    ]
    seen: set[tuple[str, int]] = set()
    for path in VIEW_FILES:
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except OSError:
            continue
        for line_number, line in enumerate(lines, start=1):
            for pattern, label in patterns:
                if re.search(pattern, line):
                    key = (str(path), line_number)
                    if key in seen:
                        continue
                    seen.add(key)
                    fail(f"信息泄漏：{path.relative_to(ROOT)}:{line_number} {label} → {line.strip()}")


def main() -> int:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", type=Path, default=None)
    args = parser.parse_args()

    content = load_json(CONTENT)
    arenas = load_json(ARENAS)
    events = content.get("events", {}) if isinstance(content, dict) else {}
    recruits = content.get("recruits", {}) if isinstance(content, dict) else {}
    pools = chapter_pools(arenas)

    check_structure(events, recruits)
    check_handlers(events)
    check_chapters(events, pools)
    check_leaks()

    report = {"problems": problems, "warnings": warnings, "info": info,
              "events": len(events), "pools": pools}
    if args.json:
        args.json.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    print(f"事件总数：{len(events)}；章节池：" + "，".join(f"{c}={len(p)}" for c, p in pools.items()))
    for line in info:
        print("INFO  " + line)
    for line in warnings:
        print("WARN  " + line)
    for line in problems:
        print("FAIL  " + line)
    print(f"RESULT problems={len(problems)} warnings={len(warnings)}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
