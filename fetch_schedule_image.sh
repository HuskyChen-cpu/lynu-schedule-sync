#!/bin/sh
# 从洛阳师范学院教务系统抓取当前学期课表图片
# 用法: JW_COOKIE='ASP.NET_SessionId=xxx' sh fetch_schedule_image.sh [输出文件]
#
# 获取 Cookie: 浏览器登录 http://211.67.81.81/jwweb 后从开发者工具复制
# Cookie 中的 ASP.NET_SessionId 值（不含前缀）。

set -e
COOKIE="${JW_COOKIE:?请设置 JW_COOKIE 环境变量 (ASP.NET_SessionId 的值)}"
OUT="${1:-schedule.jpg}"
BASE="http://211.67.81.81/jwweb"
XNXQ="${XNXQ:-20260}"  # 2026-2027学年第一学期

echo "1) 获取课表页面..."
curl -sS --max-time 30 -A 'Mozilla/5.0' \
  -H "Cookie: ASP.NET_SessionId=$COOKIE" \
  "$BASE/znpk/Pri_StuSel.aspx" -o /tmp/jw_sel.html

# 模拟页面 ChkVal() 提交
s=$(awk 'BEGIN{srand(); print substr(int(rand()*1e12),1,15)}')
sj=$(printf '%s' "10482${XNXQ}${s}" | md5sum | awk '{print toupper($1)}')
viewstate=$(sed -n "s/.*name=['\"]__VIEWSTATE['\"] value=['\"]\([^'\"]*\)['\"].*/\1/p" /tmp/jw_sel.html | head -1)
hidyzm=$(sed -n "s/.*name=['\"]hidyzm['\"] value=['\"]\([^'\"]*\)['\"].*/\1/p" /tmp/jw_sel.html | head -1)

echo "2) 提交检索..."
curl -sS --max-time 30 -A 'Mozilla/5.0' \
  -H "Cookie: ASP.NET_SessionId=$COOKIE" \
  -e "$BASE/znpk/Pri_StuSel.aspx" \
  --data-urlencode "__VIEWSTATE=$viewstate" \
  --data-urlencode "Sel_XNXQ=$XNXQ" \
  --data-urlencode "rad=0" --data-urlencode "px=0" \
  --data-urlencode "zc_flag=1" --data-urlencode "zc_input=1-18" \
  --data-urlencode "hidyzm=$hidyzm" --data-urlencode "hidsjyzm=$sj" \
  "$BASE/znpk/Pri_StuSel_rpt.aspx?m=$s" -o /tmp/jw_rpt.html

# 提取图片 URL 中的 param_xh
param=$(sed -n "s/.*param_xh=\([0-9]*\).*/\1/p" /tmp/jw_rpt.html | head -1)
if [ -z "$param" ]; then
  echo "ERROR: 未找到课程数据参数，Cookie 可能已过期" >&2
  exit 1
fi

echo "3) 下载课表图片 (param_xh=$param)..."
curl -sS --max-time 30 -A 'Mozilla/5.0' \
  -H "Cookie: ASP.NET_SessionId=$COOKIE" \
  -e "$BASE/znpk/Pri_StuSel_rpt.aspx?m=$s" \
  "$BASE/znpk/Pri_StuSel_Drawimg.aspx?type=2&w=996&h=520&xnxq=$XNXQ&px=&param_xh=$param" \
  -o "$OUT"

echo "已保存: $OUT ($(wc -c < "$OUT") bytes)"
echo "下一步: 用视觉模型读取此图，将课程信息填入 courses.tsv，再运行 sync_schedule.sh"
