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
今天是 $(date +%Y-%m-%d)，请生成并发送今日简报。

⚠️ 最重要的一条：**所有脚本都已经写好了，禁止重新编写或修改任何抓取/发信脚本**。
直接运行已有脚本完成整套流程：
  sh /var/minis/workspace/lynu-schedule-sync/run_daily.sh
该脚本会自动完成：抓 GitHub 热榜 → 抓 arXiv 论文 → 组装简报 → 发信 → 查回复。
如果脚本报错，只报告错误原因，不要另写新脚本替代；可以用 browser_use 兜底抓数据。

脚本会读取 config/ 下的配置：
- config/subscribers.txt  收件人（当前 $USERS）
- config/custom_rules.md  自定义要求
- config/settings.sh      推送时间等

【自定义要求（优先级最高）】
$(cat "$RULES")

【补充：如果需要手工补内容，参考以下口径】
- GitHub 热榜每条必须有：中文解释 + 链接（禁止只贴英文原句）
- 比赛按 含金量/影响度/内容/投入产出 四维度分析，并给优先级排序
- 论文 10 篇覆盖：视觉/多模态、VLA/具身智能、大模型、强化学习、世界模型、自动驾驶
- 若抓取失败，注明原因并给替代建议，不要编造数据

【发送纪律】
- 正式简报每天只发一次，脚本自带同日去重；不要重复运行正式发送
- 测试只发 2499116409@qq.com（脚本 --test 模式）

【最后】
运行完成后，把今日简报要点和发送结果简短汇报即可。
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
import sys, base64, urllib.request, json, time, os
token, repo = sys.argv[1], sys.argv[2]
files = [f for f in sys.argv[3:] if os.path.isfile(f)]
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
    # 硬规则：测试只发 2499（send_mail.py --test 强制单一收件人）
    TARGET="${2:-$TEST_EMAIL}"
    echo "测试发送到: $TARGET （不会影响正式去重记录）"
    python3 "$HERE/send_mail.py" /var/minis/workspace/daily_brief.md --test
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
