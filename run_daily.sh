#!/bin/sh
# 每日简报一键入口 —— 定时任务只需运行本脚本，不要重写任何抓取/发信脚本
#
# 用法:
#   sh run_daily.sh            生成今日简报并正式发送（当天已发会自动跳过）
#   sh run_daily.sh --test     生成并只发给 2499116409@qq.com 测试
#   sh run_daily.sh --force    无视去重强制重发
#
# 流程: 抓 GitHub 热榜 → 抓 arXiv 论文 → 组装 daily_brief.md → 发信 → 查回复

set -e
HERE=$(cd "$(dirname "$0")" && pwd)
MODE="$1"
DATE=$(date +%Y-%m-%d)
OUT_MD=/var/minis/workspace/daily_brief.md
GH_JSON=/tmp/gh_today.json
PAPER_JSON="$HERE/papers_today.json"

echo "=== 每日简报 $DATE ==="

# 1. GitHub 热榜（curl 抓不到时用浏览器兜底，见 README）
echo "[1/5] 抓 GitHub 热榜..."
curl -sS -L --max-time 30 -A 'Mozilla/5.0' \
  'https://github.com/trending?since=daily' -o /tmp/trending.html 2>/dev/null || true
if [ ! -s /tmp/trending.html ]; then
  echo "  curl 失败（DNS/网络），请用 browser_use 打开 https://github.com/trending 并读取 article.Box-row"
  exit 1
fi

# 2. arXiv 论文（六大方向）
echo "[2/5] 抓 arXiv 论文..."
for cat in cs.CV cs.LG cs.AI cs.RO; do
  curl -sS --max-time 25 "https://arxiv.org/list/$cat/recent" -o "/tmp/arxiv_$cat.html" 2>/dev/null || true
done
for q in 'autonomous+driving' 'vision-language-action' 'world+model'; do
  curl -sS --max-time 25 "https://arxiv.org/search/?query=$q&searchtype=all&abstracts=show&order=-announced_date_first&size=25" \
    -o "/tmp/q_$q.html" 2>/dev/null || true
done

# 3. 生成简报
echo "[3/5] 组装简报..."
python3 "$HERE/build_brief_today.py" || exit 1

# 4. 发信
echo "[4/5] 发信..."
if [ "$MODE" = "--test" ]; then
  python3 "$HERE/send_mail.py" "$OUT_MD" --test
elif [ "$MODE" = "--force" ]; then
  python3 "$HERE/send_mail.py" "$OUT_MD" --force
else
  python3 "$HERE/send_mail.py" "$OUT_MD"
fi

# 5. 检查回复（最多等 60 秒，IMAP 卡住也不影响主流程）
echo "[5/5] 检查邮件回复..."
if command -v timeout >/dev/null 2>&1; then
  timeout 60 python3 "$HERE/check_replies.py" || echo "  （回复检查超时/失败，跳过）"
else
  python3 "$HERE/check_replies.py" || true
fi
echo "=== 完成 ==="
