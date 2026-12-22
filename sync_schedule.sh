#!/bin/sh
# 洛阳师范学院课表 → 系统日历同步程序
#
# 用法:
#   sh sync_schedule.sh [起始日期] [结束日期|--fresh]
#   sh sync_schedule.sh 2026-09-07 2027-01-10
#   sh sync_schedule.sh 2026-09-07 --fresh 2027-01-10   # 先删除旧事件再写入
#
# 依赖: android-calendar (nanoMuse), python3 (仅日期算术)
# 每节课写入系统日历并设 15 分钟提醒；事件 notes 含 SYNC_JW 标记便于去重。

set -e
HERE=$(cd "$(dirname "$0")" && pwd)
START="${1:-2026-09-07}"
END="${2:-2027-01-10}"
DATA="${COURSES_TSV:-$HERE/courses.tsv}"
LOG="${SYNC_LOG:-$HERE/sync_schedule.log}"

# 节次对应的上课时间（北京时间），可按学校校历调整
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

day_num() {
  case "$1" in
    一) echo 1 ;; 二) echo 2 ;; 三) echo 3 ;; 四) echo 4 ;;
    五) echo 5 ;; 六) echo 6 ;; 日|天) echo 7 ;; *) echo 0 ;;
  esac
}

# 纯日期算术（无网络，毫秒级）
week_date() {
  python3 -c "import datetime; d=datetime.date.fromisoformat('$1')+datetime.timedelta(days=($2-1)*7+($3-1)); print(d.isoformat())"
}

expand_weeks() {
  echo "$1" | tr ',' '\n' | while read -r seg; do
    case "$seg" in
      *-*) a=${seg%-*}; b=${seg#*-}; i=$a; while [ $i -le $b ]; do echo $i; i=$((i+1)); done ;;
      '') ;;
      *) echo $seg ;;
    esac
  done
}

echo "=== 课表同步 $(date '+%Y-%m-%d %H:%M') ===" >> "$LOG"

# --fresh: 删除本程序之前写入的旧事件（notes 含 SYNC_JW）
if [ "$2" = "--fresh" ]; then
  END="${3:-$END}"
  android-calendar list --start "$START" --end "$END" --limit 500 2>/dev/null | \
    python3 -c "
import sys,json,subprocess
try: d=json.load(sys.stdin)
except Exception: d={'events':[]}
for e in d.get('events',[]):
    if 'SYNC_JW' in e.get('notes',''):
        subprocess.run(['android-calendar','delete','--id',str(e['id'])], capture_output=True)
" 2>/dev/null
fi

count=0
tail -n +2 "$DATA" | while IFS='	' read -r code name credit teacher weeks day period location; do
  [ -z "$name" ] && continue
  dnum=$(day_num "$day")
  [ "$dnum" = "0" ] && continue
  times=$(case_time "$period")
  st=${times% *}; et=${times#* }
  for w in $(expand_weeks "$weeks"); do
    dt=$(week_date "$START" "$w" "$dnum")
    if [ "$dt" \< "$START" ] || [ "$dt" \> "$END" ]; then continue; fi
    notes="SYNC_JW | 代码:$code | 学分:$credit | 教师:$teacher | 第${w}周 | ${period}"
    out=$(android-calendar create --title "$name" \
      --start "${dt}T${st}:00+08:00" --end "${dt}T${et}:00+08:00" \
      --notes "$notes" --location "${location:-未指定}" --alarm 15 2>&1)
    if echo "$out" | grep -q '"id"'; then
      echo "OK $dt 第${w}周 $day $period $name" >> "$LOG"
    else
      echo "FAIL $dt $name : $out" >> "$LOG"
    fi
  done
done

echo "同步完成，详见 $LOG"
tail -3 "$LOG"
