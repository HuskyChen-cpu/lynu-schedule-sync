#!/bin/sh
# 洛阳师范学院课表 → 系统日历同步程序
# 用法: sh sync_schedule.sh [起始日期 2026-09-07] [结束日期]
# 默认同步整学期，每节课前 15 分钟提醒。
#
# ⚠️ 已停用（2026-12-25）：用户要求课表不再写入日历，已清空全部 SYNC_JW 事件。
#    如未来恢复使用，运行前请确认用户明确同意；清理用：
#    android-calendar list ... | 删除 notes 含 SYNC_JW 的事件。

set -e
START="${1:-2026-09-07}"
END="${2:-2027-01-10}"
DATA="/var/minis/workspace/courses.tsv"
LOG="/var/minis/workspace/sync_schedule.log"

# 节次对应的上课时间（北京时间）
case_time() {
  local p=$(echo "$1" | tr -d '节')
  case "$p" in
    1-2)  echo "08:00 09:35" ;;
    3-4)  echo "10:00 11:35" ;;
    5-6)  echo "14:00 15:35" ;;
    7-8)  echo "16:00 17:35" ;;
    9-11) echo "18:30 21:05" ;;
    4-6)  echo "11:00 13:20" ;;
    5-7)  echo "14:00 16:35" ;;
    6-8)  echo "15:00 17:35" ;;
    *)    echo "08:00 09:35" ;;
  esac
}

# 星期中文 → 数字 (一=1 ... 日=7)
day_num() {
  case "$1" in
    一) echo 1 ;; 二) echo 2 ;; 三) echo 3 ;; 四) echo 4 ;;
    五) echo 5 ;; 六) echo 6 ;; 日|天) echo 7 ;; *) echo 0 ;;
  esac
}

# 计算某周某星期几的日期 (用 python 做纯日期算术，无网络、毫秒级)
week_date() {
  local base="$1" week="$2" day="$3"
  python3 -c "import datetime; d=datetime.date.fromisoformat('$base')+datetime.timedelta(days=($week-1)*7+($day-1)); print(d.isoformat())"
}

# 展开周次字符串 "1-18" / "2" / "6-7,12" 成循环
expand_weeks() {
  echo "$1" | tr ',' '\n' | while read -r seg; do
    case "$seg" in
      *-*) a=${seg%-*}; b=${seg#*-}; i=$a; while [ $i -le $b ]; do echo $i; i=$((i+1)); done ;;
      '') ;;
      *) echo $seg ;;
    esac
  done
}

count=0
echo "=== 课表同步 $(TZ=Asia/Shanghai date '+%Y-%m-%d %H:%M') ===" >> "$LOG"

# 可选：先清除本程序之前写入的旧事件（notes 含标记 SYNC_JW），避免重复
if [ "$2" = "--fresh" ]; then
  android-calendar list --start "$START" --end "${3:-2027-01-10}" --limit 500 2>/dev/null | \
    python3 -c "
import sys,json
try: d=json.load(sys.stdin)
except: d={'events':[]}
for e in d['events']:
    if 'SYNC_JW' in e.get('notes',''):
        import subprocess; subprocess.run(['android-calendar','delete','--id',str(e['id'])],capture_output=True)
" 2>/dev/null
  END="${3:-2027-01-10}"
fi

tail -n +2 "$DATA" | while IFS='	' read -r code name credit teacher weeks day period location; do
  [ -z "$name" ] && continue
  dnum=$(day_num "$day")
  [ "$dnum" = "0" ] && continue
  times=$(case_time "$period")
  st=${times% *}; et=${times#* }
  for w in $(expand_weeks "$weeks"); do
    dt=$(week_date "$START" "$w" "$dnum")
    # 跳过范围外日期
    if [ "$dt" \< "$START" ] || [ "$dt" \> "$END" ]; then continue; fi
    title="$name"
    notes="SYNC_JW | 课程代码:$code | 学分:$credit | 教师:$teacher | 第${w}周 | ${period}"
    loc="${location:-未指定}"
    out=$(android-calendar create --title "$title" \
      --start "${dt}T${st}:00+08:00" --end "${dt}T${et}:00+08:00" \
      --notes "$notes" --location "$loc" --alarm 15 2>&1)
    if echo "$out" | grep -q '"id"'; then
      count=$((count+1))
      echo "OK $dt $w $day $period $name" >> "$LOG"
    else
      echo "FAIL $dt $name : $out" >> "$LOG"
    fi
  done
done

echo "完成，共写入 $count 条事件" >> "$LOG"
tail -5 "$LOG"
