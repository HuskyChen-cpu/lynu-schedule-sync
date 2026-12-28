#!/usr/bin/env python3
"""组装每日简报 Markdown。输入：/tmp/trending.html + papers_today.json（或 /tmp/papers_today.json）"""
import json, os, re, html, datetime

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = "/var/minis/workspace/daily_brief.md"

# ---------- GitHub 热榜 ----------
gh = []
if os.path.exists("/tmp/trending.html"):
    h = open("/tmp/trending.html", encoding="utf-8", errors="ignore").read()
    for a in re.findall(r'<article class="Box-row".*?</article>', h, re.S)[:10]:
        m = re.search(r'<h2[^>]*>.*?<a[^>]*href="([^"]+)"', a, re.S)
        if not m:
            continue
        href = "https://github.com" + m.group(1)
        name = "/".join(href.rstrip("/").split("/")[-2:])
        desc_m = re.search(r'<p[^>]*class="[^"]*col-9[^"]*"[^>]*>(.*?)</p>', a, re.S)
        desc = html.unescape(re.sub(r"<[^>]+>", "", desc_m.group(1))).strip() if desc_m else ""
        lang_m = re.search(r'itemprop="programmingLanguage">([^<]+)<', a)
        star_m = re.search(r'href="[^"]*/stargazers">\s*([\d,]+)', a)
        fork_m = re.search(r'href="[^"]*/forks">\s*([\d,]+)', a)
        today_m = re.search(r'([\d,]+)\s*stars today', a)
        gh.append({
            "name": name, "url": href, "desc": " ".join(desc.split()),
            "lang": lang_m.group(1).strip() if lang_m else "—",
            "stars": star_m.group(1) if star_m else "?", "forks": fork_m.group(1) if fork_m else "?",
            "today": today_m.group(1) if today_m else "?",
        })

# 若解析失败，回退到手工 JSON
if not gh and os.path.exists("/tmp/gh_today.json"):
    gh = json.load(open("/tmp/gh_today.json", encoding="utf-8"))

# ---------- 论文 ----------
papers = []
for p in ["/tmp/papers_today.json", os.path.join(HERE, "papers_today.json")]:
    if os.path.exists(p):
        papers = json.load(open(p, encoding="utf-8"))
        break

today = datetime.date.today().isoformat()
out = [f"# 每日简报 · {today}", "",
       "你好！我是 nanoMuse，运行在手机上的 AI 助手。本简报支持定制化——回复本邮件或直接告诉我，即可调整板块、时间或收件人。", "",
       "## 一、GitHub 今日热榜 Top 10", ""]
for i, p in enumerate(gh, 1):
    out += [f"**{i}. {p['name']}** · {p['lang']} · 今日 +{p['today']} 星",
            f"   中文解释：{p['desc'] or '（见项目主页）'}",
            f"   数据：总星 {p['stars']} · Fork {p['forks']}",
            f"   链接：{p['url']}", ""]

out += ["## 二、近期技术算法类比赛", "",
        "说明：AI 创作类（AIGC 视频/图片/文案等）归入末尾「水赛」，不计入正式名额；正式比赛只收录需要真实 AI/微调/算法开发、名牌高校参与多的技术赛。", "",
        "聚合站：https://aicontest.nietzsci.com", "",
        "### 附：AI 创作类（水赛，不计名额）", "",
        "- 详见聚合站「AI 影视/创意」分类", ""]

out += ["## 三、前沿 AI 论文速递（10 篇 · arXiv 最新）", "",
        "覆盖：视觉/多模态、VLA/具身智能、大模型、强化学习、世界模型、自动驾驶。", ""]
for i, p in enumerate(papers[:10], 1):
    out += [f"**{i}. [{p.get('topic','')}] {p.get('title','')}**",
            f"   作者：{(p.get('authors') or '')[:100]}",
            f"   中文解读：{(p.get('abstract') or '')[:300]}",
            f"   链接：{p.get('url','')}", ""]

brief = "\n".join(out)
open(OUT, "w", encoding="utf-8").write(brief)
print(f"简报已生成: {OUT} ({len(brief)} 字符, {len(gh)} 项目, {len(papers[:10])} 论文)")
