#!/usr/bin/env python3
"""Build daily brief: GitHub trending + AI competitions + 10 frontier AI papers."""
import json, re, html

papers = json.load(open("/var/minis/workspace/papers_today.json", encoding="utf-8"))
old = open("/var/minis/workspace/daily_brief.md", encoding="utf-8").read()

# 保留 GitHub 热榜和比赛两部分
cut = old.find("## 三、AI / 计算机方向学习路线")
head = old[:cut] if cut > 0 else old
head = head.replace("# 每日简报 · 2026-12-22（详细版）",
                    "# 每日简报 · 2026-12-23（前沿 AI 版）")

lines = ["## 三、前沿 AI 论文速递（10 篇 · arXiv 最新）", "",
         "覆盖：视觉/多模态、VLA/具身智能、大模型、强化学习、世界模型、自动驾驶。",
         "数据来源：arXiv 2026-12-22 最新提交。", ""]

for i, p in enumerate(papers, 1):
    abs_txt = p["abstract"]
    if len(abs_txt) > 320:
        abs_txt = abs_txt[:320] + "…"
    lines.append(f"**{i}. [{p['topic']}] {p['title']}**")
    lines.append(f"   作者：{p['authors'][:120]}")
    lines.append(f"   中文解读：{abs_txt}")
    lines.append(f"   链接：{p['url']}")
    lines.append("")

brief = head + "\n".join(lines)
open("/var/minis/workspace/daily_brief.md", "w", encoding="utf-8").write(brief)
print("written", len(brief), "chars,", len(papers), "papers")
