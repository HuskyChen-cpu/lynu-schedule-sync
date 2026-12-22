#!/usr/bin/env python3
"""Pick 10 frontier AI papers covering vision / VLA / LLM / RL / world model / autonomous driving."""
import glob, re, html, json

def parse_arxiv_list(h, default_cat="cs"):
    out = []
    for m in re.finditer(r"arXiv:(\d{4}\.\d{4,5}).*?</dt>\s*<dd>(.*?)</dd>", h, re.S):
        aid, body = m.group(1), m.group(2)
        tm = re.search(r"list-title[^>]*>.*?</span>\s*(.*?)</div>", body, re.S)
        title = html.unescape(re.sub(r"<[^>]+>", "", tm.group(1))).strip() if tm else ""
        am = re.search(r"list-authors[^>]*>(.*?)</div>", body, re.S)
        authors = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", am.group(1))).split()).replace("Authors:", "").strip() if am else ""
        sm = re.search(r"<p class='abstract mathjax'>(.*?)</p>", body, re.S)
        abstract = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", sm.group(1))).split()) if sm else ""
        if title:
            out.append({"id": aid, "title": " ".join(title.split()), "authors": authors,
                        "abstract": abstract, "url": "https://arxiv.org/abs/" + aid,
                        "text": (title + " " + abstract).lower()})
    return out

def parse_arxiv_search(h):
    out = []
    for m in re.finditer(r'<li class="arxiv-result">(.*?)</li>', h, re.S):
        b = m.group(1)
        aid = re.search(r"arxiv\.org/abs/(\d{4}\.\d{4,5})", b)
        tm = re.search(r'<p class="title is-5 mathjax">(.*?)</p>', b, re.S)
        am = re.search(r'<p class="authors">(.*?)</p>', b, re.S)
        sm = re.search(r'<span class="abstract-full[^>]*>(.*?)</span>', b, re.S)
        if not (aid and tm): continue
        title = " ".join(html.unescape(re.sub(r"<[^>]+>", "", tm.group(1))).split())
        authors = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", am.group(1))).split()) if am else ""
        abstract = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", sm.group(1))).split()) if sm else ""
        out.append({"id": aid.group(1), "title": title, "authors": authors,
                    "abstract": abstract, "url": "https://arxiv.org/abs/" + aid.group(1),
                    "text": (title + " " + abstract).lower()})
    return out

papers, seen = [], set()
for f in sorted(glob.glob("/tmp/arxiv_cs.*.html")):
    for p in parse_arxiv_list(open(f, encoding="utf-8", errors="ignore").read()):
        if p["id"] not in seen:
            seen.add(p["id"]); papers.append(p)
search_papers = {q: parse_arxiv_search(open("/tmp/q_" + q + ".html", encoding="utf-8", errors="ignore").read())
                 for q in ["autonomous+driving", "vision-language-action", "world+model"]}
for arr in search_papers.values():
    for p in arr:
        if p["id"] not in seen:
            seen.add(p["id"]); papers.append(p)

print("total:", len(papers), "search:", {k: len(v) for k, v in search_papers.items()})

TOPICS = [
    ("视觉 / 多模态", r"vision|visual|multimodal|image|video|segmentation|3d|depth|render|diffusion"),
    ("VLA / 具身智能", r"\bvla\b|vision-language-action|embodied|manipulation|robot|policy"),
    ("大模型 / LLM", r"\bllm\b|language model|reasoning|agent|transformer|pretrain|inference"),
    ("强化学习 / RL", r"reinforcement learning|\brl\b|\bppo\b|\bgrpo\b|reward|policy optimization"),
    ("世界模型", r"world model|world-model|jepa|simulator|dynamics model|video prediction"),
    ("自动驾驶", r"autonomous driving|self-driving|driving|waymo|nuscenes|end-to-end driving"),
]

picked, used = [], set()
# 定向主题从专项搜索优先取（用严格标题关键词避免误命中）
STRICT = {
    "VLA / 具身智能": r"\bvla\b|vision-language-action|manipulation|humanoid|embodied|robot",
    "世界模型": r"world model|world generation|world-model|jepa|spatial memory",
    "自动驾驶": r"driving|nuscenes|waymo|lane detection|autonomous vehicle",
}
for label, q in [("VLA / 具身智能", "vision-language-action"),
                 ("世界模型", "world+model"),
                 ("自动驾驶", "autonomous+driving")]:
    pat = STRICT[label]
    for p in search_papers[q]:
        if p["id"] not in used and re.search(pat, p["title"].lower()):
            used.add(p["id"]); picked.append((label, p)); break

# 其余主题从通用列表取（严格匹配）
for label, pat in TOPICS:
    if any(t == label for t, _ in picked):
        continue
    cands = [p for p in papers if p["id"] not in used and re.search(pat, p["text"])]
    # 过滤掉物理/材料类误命中
    cands = [p for p in cands if not re.search(r"magnetization|magnetic structure|superconduct", p["text"])]
    for p in cands[:2]:
        if len(picked) >= 10: break
        used.add(p["id"]); picked.append((label, p))

# 补足到 10 篇（每主题最多 2 篇）
for label, pat in TOPICS:
    if len(picked) >= 10: break
    cnt = sum(1 for t, _ in picked if t == label)
    if cnt >= 2: continue
    for p in papers:
        if p["id"] not in used and re.search(pat, p["text"]):
            used.add(p["id"]); picked.append((label, p)); break

picked = picked[:10]
json.dump([{"topic": t, **p} for t, p in picked],
          open("/var/minis/workspace/papers_today.json", "w"), ensure_ascii=False, indent=2)
for i, (t, p) in enumerate(picked, 1):
    print(f"{i}. [{t}] {p['title'][:95]} ({p['id']})")
