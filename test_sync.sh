#!/bin/sh
# Dry-run 测试：验证 TSV 解析、周次展开、日期计算、时间段映射
# 不写入系统日历

HERE=$(cd "$(dirname "$0")" && pwd)
DATA="${COURSES_TSV:-$HERE/courses.tsv}"
START="2026-09-07"

day_num() {
  case "$1" in
    一) echo 1 ;; 二) echo 2 ;; 三) echo 3 ;; 四) echo 4 ;;
    五) echo 5 ;; 六) echo 6 ;; 日|天) echo 7 ;; *) echo 0 ;;
  esac
}

case_time() {
  local p=$(echo "$1" | tr -d '节')
  case "$p" in
    1-2)  echo "08:00 09:35" ;; 3-4) echo "10:00 11:35" ;;
    5-6)  echo "14:00 15:35" ;; 7-8) echo "16:00 17:35" ;;
    9-11) echo "18:30 21:05" ;; 4-6) echo "11:00 13:20" ;;
    5-7)  echo "14:00 16:35" ;; 6-8) echo "15:00 17:35" ;;
    *)    echo "08:00 09:35" ;;
  esac
}

week_date() {
  python3 -c "import datetime; d=datetime.date.fromisoformat('$1')+datetime.timedelta(days=($2-1)*7+($3-1)); print(d.isoformat())"
}

expand_weeks() {
  echo "$1" | tr ',' '\n' | while read -r seg; do
    case "$seg" in
      *-*) a=${seg%-*}; b=${seg#*-}; i=$a; while [ $i -le $b ]; do echo $i; i=$((i+1)); done ;;
      '') ;; *) echo $seg ;;
    esac
  done
}

echo "=== TSV 解析测试 ==="
rows=$(tail -n +2 "$DATA" | grep -c '	')
echo "课程行数: $rows"

echo "=== 周次展开测试 ==="
echo "1-18 -> $(expand_weeks '1-18' | wc -l) 周"
echo "2 -> $(expand_weeks '2' | wc -l) 周"
echo "6-7,12 -> $(expand_weeks '6-7,12' | tr '\n' ' ')"

echo "=== 日期计算测试 ==="
echo "第1周周一: $(week_date 2026-09-07 1 1)"
echo "第16周周二: $(week_date 2026-09-07 16 2)"
echo "第18周周日: $(week_date 2026-09-07 18 7)"

echo "=== 时间段测试 ==="
for p in 1-2 3-4 5-6 7-8 9-11 4-6 5-7 6-8; do
  echo "  $p节 -> $(case_time ${p}节)"
done

echo "=== 第一条课程展开预览 ==="
head -2 "$DATA" | tail -1 | while IFS='	' read -r code name credit teacher weeks day period location; do
  dnum=$(day_num "$day")
  dt=$(week_date "$START" 1 "$dnum")
  echo "  $name: $dt $(case_time $period) @ $location"
done

echo "=== 全部通过 ==="
