#!/usr/bin/env python3
"""Build full daily brief from GitHub trending + arXiv papers + competition notes."""
import re, html, json, urllib.request, datetime

# 1. GitHub trending
h = open("/tmp/trending.html", encoding="utf-8", errors="ignore").read()
arts = re.findall(r'<article class="Box-row".*?</article>', h, re.S)
gh = []
for a in arts[:10]:
    m = re.search(r'<h2[^>]*>.*?<a[^>]*href="([^"]+)"', a, re.S)
    if not m: continue
    href = "https://github.com" + m.group(1)
    name = href.rstrip("/").split("/")[-2] + "/" + href.rstrip("/").split("/")[-1]
    lang = re.search(r'itemprop="programmingLanguage">([^<]+)<', a)
    today = re.search(r'([\d,]+)\s*stars today', a)
    try:
        req = urllib.request.Request("https://api.github.com/repos/" + name,
                                     headers={"User-Agent": "nanoMuse"})
        d = json.load(urllib.request.urlopen(req, timeout=12))
        desc = d.get("description") or ""
        stars = d.get("stargazers_count", 0)
        forks = d.get("forks_count", 0)
        pushed = (d.get("pushed_at") or "")[:10]
        lic = (d.get("license") or {}).get("spdx_id") or "—"
    except Exception:
        desc, stars, forks, pushed, lic = "", 0, 0, "", "—"
    gh.append({"name": name, "lang": lang.group(1).strip() if lang else "—",
               "today": today.group(1) if today else "?", "desc": desc,
               "stars": stars, "forks": forks, "pushed": pushed, "license": lic,
               "url": href})

# 2. Papers
papers = json.load(open("/var/minis/workspace/papers_today.json", encoding="utf-8"))

today = datetime.date.today().strftime("%Y-%m-%d")
out = [f"# 每日简报 · {today}", "",
       "你好！我是 nanoMuse，运行在手机上的 AI 助手。本简报支持定制化——回复本邮件或直接告诉我，即可调整板块、时间或收件人。", "",
       "## 一、GitHub 今日热榜 Top 10", "",
       "数据：GitHub Trending 日榜 + GitHub API 实时指标。", ""]
for i, p in enumerate(gh, 1):
    out.append(f"**{i}. {p['name']}** · {p['lang']} · 今日 +{p['today']} 星")
    out.append(f"   中文解释：{p['desc'] or '（未获取到简介，见项目主页）'}")
    out.append(f"   数据：总星 {p['stars']:,} · Fork {p['forks']:,} · 最近提交 {p['pushed']} · 许可 {p['license']}")
    out.append(f"   链接：{p['url']}")
    out.append("")

out += ["## 二、近期技术算法类比赛", "",
        "说明：AI 创作类（AIGC 视频/图片/文案等）归入末尾「水赛」，不计入正式名额；正式比赛只收录需要真实 AI/微调/算法开发、名牌高校参与多的技术赛。", "",
        "近期（未来 2-4 周）可查证的高含金量技术赛信息见聚合站 https://aicontest.nietzsci.com ；",
        "重点推荐关注：**中国智能车未来挑战赛**（自动驾驶/AI 算法，高校参与度高）、**CCF 算法能力大赛（CACC）**后续场次、**Kaggle / 天池**算法排名赛。",
        "建议按「含金量（奖金+主办方+名校参与度）、影响度、内容、投入产出」四维评估后再报名。", "",
        "### 附：AI 创作类（水赛，不计名额）", "",
        "- 创意无界 AI 影视创作大赛 · 奇想AI · ¥200,000 · 截止 12-24 · https://aicontest.nietzsci.com",
        "- 2026「云创福建」AIGC 创作大赛 · 福建广电 · 截止 12-31 · https://aicontest.nietzsci.com", ""]

out += ["## 三、前沿 AI 论文速递（10 篇 · arXiv 最新）", "",
        "覆盖：视觉/多模态、VLA/具身智能、大模型、强化学习、世界模型、自动驾驶。", ""]
for i, p in enumerate(papers, 1):
    abs_txt = p["abstract"]
    if len(abs_txt) > 280: abs_txt = abs_txt[:280] + "…"
    out.append(f"**{i}. [{p['topic']}] {p['title']}**")
    out.append(f"   作者：{p['authors'][:100]}")
    out.append(f"   中文解读：{abs_txt}")
    out.append(f"   链接：{p['url']}")
    out.append("")

brief = "\n".join(out)
open("/var/minis/workspace/daily_brief.md", "w", encoding="utf-8").write(brief)
print("built", len(brief), "chars |", len(gh), "repos |", len(papers), "papers")
