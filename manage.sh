#!/bin/sh
# 每日简报系统统一管理入口
#
# 用法:
#   sh manage.sh users                     列出订阅用户
#   sh manage.sh add-user <email>          添加用户并重建任务
#   sh manage.sh remove-user <email>       移除用户并重建任务
#   sh manage.sh set-time <HH:MM>          修改推送时间
#   sh manage.sh rule "<自定义要求>"        追加自定义要求
#   sh manage.sh rules                     查看自定义要求
#   sh manage.sh rebuild                   重新生成提示词并重建定时任务
#   sh manage.sh send-test [email]         发测试邮件（不填则发给全部）
#   sh manage.sh replies                   检查邮件回复
#   sh manage.sh sync                      同步变更到 GitHub（需 GITHUB_TOKEN）
#   sh manage.sh status                    查看定时任务与配置状态

set -e
HERE=$(cd "$(dirname "$0")" && pwd)
SUBS="$HERE/config/subscribers.txt"
SETTINGS="$HERE/config/settings.sh"
RULES="$HERE/config/custom_rules.md"
PROMPT="$HERE/daily_brief_prompt.txt"
. "$SETTINGS"

EMAIL_RE='^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'

valid_email() {
  echo "$1" | grep -Eq "$EMAIL_RE"
}

list_users() {
  grep -vE '^\s*(#|$)' "$SUBS" | sort -u
}

write_prompt() {
  # 由配置文件动态生成任务提示词
  USERS=$(list_users | tr '\n' ',' | sed 's/,$//')
  cat > "$PROMPT" <<EOF
请生成今天的早间简报，全部用中文、Markdown 格式，结构清晰。

【开头】
先用一小段自我介绍：你是 nanoMuse，运行在用户手机上的 AI 助手；并说明本简报支持定制化——用户可回复本邮件或直接在对话里告诉你想增减哪些板块、调整时间或收件人，你会按需修改每日推送。

【自定义要求（来自 config/custom_rules.md，优先级最高）】
$(cat "$RULES")

【内容板块】
1）GitHub 热点：抓取 https://github.com/trending?since=daily 今日热榜前 10，用 GitHub API 补充总星数、Fork、最近提交、许可证、核心能力（2-3 条）、适用场景、值得关注的理由、GitHub 链接；最后补一句趋势观察。

2）热门比赛：按自定义要求里的分类规则，汇总近期（未来 2-4 周）技术算法类正式比赛 5-8 条，按含金量/影响度/内容/投入产出四维度分析并给优先级排序；AI 创作类（水赛）单独附列，不计名额。

3）前沿 AI 论文 10 篇：从 arXiv 最新列表（https://arxiv.org/list/cs.CV/recent、cs.LG、cs.AI、cs.RO 及 https://arxiv.org/search/ 定向搜索）抓取真实论文，覆盖视觉/多模态、VLA/具身智能、大模型、强化学习、世界模型、自动驾驶，每篇给方向标签、英文标题、作者、中文解读、arXiv 链接。禁止编造。

【硬性要求】
- 每一条 GitHub 项目和比赛必须有「中文解释」和「可点击链接」，禁止只贴英文原句。
- 若某项抓取失败，注明原因并给替代建议，不要编造数据。

【发送邮件】
把完整简报写入 /var/minis/workspace/daily_brief.md，运行 python3 /var/minis/workspace/send_mail.py /var/minis/workspace/daily_brief.md，发到以下收件人：
$USERS

【检查回复】
运行 python3 /var/minis/workspace/check_replies.py，若发现针对简报的回复，把回复内容摘要附在会话末尾。
EOF
}

rebuild_task() {
  write_prompt
  OLD=$(minis-scheduled list 2>/dev/null | python3 -c "import sys,json; d=json.load(sys.stdin); print(' '.join(t['id'] for t in d['tasks'] if '简报' in (t.get('label') or '')))" 2>/dev/null || true)
  for id in $OLD; do minis-scheduled delete --id "$id" >/dev/null 2>&1 || true; done
  PROMPT_TEXT=$(cat "$PROMPT")
  LABEL=$(echo "$TASK_LABEL" | sed "s/8 点/$(echo "$SCHEDULE_TIME" | sed 's/:00$//')点/")
  minis-scheduled create --time "$SCHEDULE_TIME" --repeat daily --target new \
    --label "$LABEL" --prompt "$PROMPT_TEXT" >/dev/null
  echo "定时任务已重建：$SCHEDULE_TIME 每天，收件人 $(list_users | wc -l) 个"
}

sync_github() {
  TOKEN="${GITHUB_TOKEN:-$(printenv GITHUB_TOKEN 2>/dev/null || true)}"
  if [ -z "$TOKEN" ]; then echo "ERROR: 需要 GITHUB_TOKEN 环境变量" >&2; return 1; fi
  cd "$HERE"
  git add -A
  git diff --cached --quiet || git commit -q -m "chore: 更新简报配置 $(date '+%Y-%m-%d %H:%M')"
  CHANGED=$(git diff-tree --no-commit-id --name-only -r HEAD 2>/dev/null || true)
  python3 - "$TOKEN" "$GITHUB_REPO" $CHANGED <<'PY'
import sys, base64, urllib.request, json, time
token, repo = sys.argv[1], sys.argv[2]
files = sys.argv[3:]
h = {'Authorization':'Bearer '+token,'User-Agent':'nanoMuse','Content-Type':'application/json'}
for f in files:
    try:
        r = urllib.request.Request('https://api.github.com/repos/'+repo+'/contents/'+f, headers=h)
        sha = json.load(urllib.request.urlopen(r, timeout=15)).get('sha')
    except Exception:
        sha = None
    data = {'message':'chore: 同步配置变更 - '+f,
            'content':base64.b64encode(open(f,'rb').read()).decode(),
            'committer':{'name':'nanoMuse','email':'nanoMuse@local'}}
    if sha: data['sha'] = sha
    req = urllib.request.Request('https://api.github.com/repos/'+repo+'/contents/'+f,
                                 data=json.dumps(data).encode(), headers=h, method='PUT')
    d = json.load(urllib.request.urlopen(req, timeout=30))
    print('PUSHED', f, d.get('commit',{}).get('sha','')[:8])
    time.sleep(0.3)
PY
}

case "${1:-status}" in
  users)
    echo "收件人 ($(list_users | wc -l) 个):"
    list_users | sed 's/^/  /'
    ;;
  add-user)
    EMAIL="$2"
    if ! valid_email "$EMAIL"; then echo "ERROR: 邮箱格式不对: $EMAIL" >&2; exit 1; fi
    if list_users | grep -qx "$EMAIL"; then echo "已存在: $EMAIL"; exit 0; fi
    echo "$EMAIL" >> "$SUBS"
    echo "已添加: $EMAIL"
    rebuild_task
    ;;
  remove-user)
    EMAIL="$2"
    if ! list_users | grep -qx "$EMAIL"; then echo "不存在: $EMAIL"; exit 1; fi
    grep -vx "$EMAIL" "$SUBS" > "$SUBS.tmp" && mv "$SUBS.tmp" "$SUBS"
    echo "已移除: $EMAIL"
    rebuild_task
    ;;
  set-time)
    T="$2"
    if ! echo "$T" | grep -Eq '^([01][0-9]|2[0-3]):[0-5][0-9]$'; then echo "ERROR: 时间格式应为 HH:MM" >&2; exit 1; fi
    sed -i "s/^SCHEDULE_TIME=.*/SCHEDULE_TIME=\"$T\"/" "$SETTINGS"
    echo "推送时间改为 $T"
    rebuild_task
    ;;
  rule)
    [ -z "$2" ] && { echo "ERROR: 请提供规则文本" >&2; exit 1; }
    echo "- $2" >> "$RULES"
    echo "已追加规则: $2"
    rebuild_task
    ;;
  rules)
    cat "$RULES"
    ;;
  rebuild)
    rebuild_task
    ;;
  send-test)
    if [ -n "$2" ]; then
      MAIL_TO="$2" python3 /var/minis/workspace/send_mail.py /var/minis/workspace/daily_brief.md
    else
      MAIL_TO=$(list_users | tr '\n' ',') python3 /var/minis/workspace/send_mail.py /var/minis/workspace/daily_brief.md
    fi
    ;;
  replies)
    python3 /var/minis/workspace/check_replies.py
    ;;
  sync)
    sync_github
    ;;
  status)
    echo "=== 配置状态 ==="
    echo "推送时间: $SCHEDULE_TIME"
    echo "收件人: $(list_users | wc -l) 个"
    list_users | sed 's/^/  /'
    echo "=== 定时任务 ==="
    minis-scheduled list 2>/dev/null | python3 -c "
import sys,json
d=json.load(sys.stdin)
for t in d['tasks']:
    if '简报' in (t.get('label') or ''):
        print(' ',t['id'],'|',t.get('time'),'| enabled:',t.get('enabled'),'|',t.get('label'))
"
    ;;
  *)
    echo "用法: sh manage.sh [users|add-user EMAIL|remove-user EMAIL|set-time HH:MM|rule TEXT|rules|rebuild|send-test [EMAIL]|replies|sync|status]"
    exit 1
    ;;
esac
