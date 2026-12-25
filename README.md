# 洛阳师范学院课表同步 + 每日前沿 AI 简报

两个功能：
1. **课表 → 系统日历**：教务系统课表自动同步到手机日历，每节课前 15 分钟提醒
2. **每日 8:00 前沿 AI 简报**：GitHub 热榜 + 技术算法类比赛 + 10 篇 arXiv 前沿论文，自动发到 3 个邮箱，并支持回复邮件定制推送

## 背景

洛阳师范学院教务系统（老版青果 `.aspx`）的课表**只以 JPG 图片返回**，没有文本/JSON 接口。所以流程是：抓图 → 视觉模型读图 → 结构化 TSV → shell 脚本展开到日历。

## 文件

| 文件 | 作用 |
|------|------|
| `fetch_schedule_image.sh` | 用登录 Cookie 抓课表图片 |
| `courses.tsv` | 视觉识别后的结构化课程数据（关键数据文件） |
| `sync_schedule.sh` | 主程序：把 TSV 展开成日历事件（纯 shell，仅日期算术用 python3） |
| `test_sync.sh` | 测试脚本（dry-run，不写日历） |
| `send_mail.py` | 每日简报发信脚本（SMTP，多收件人，凭证从环境变量读） |
| `check_replies.py` | IMAP 读取对简报的邮件回复，支持双向定制 |
| `pick_papers.py` | 从 arXiv 最新列表筛选 10 篇前沿 AI 论文（六大方向） |
| `build_brief.py` | 组装每日简报 Markdown |
| `daily_brief_prompt.txt` | 每日 8:00 定时任务的完整提示词与分类规则 |

## 每日简报系统（配置驱动）

所有 customization 集中在 `config/` 三个文件，**一处修改，全链路生效**：

| 配置文件 | 管什么 |
|---------|--------|
| `config/subscribers.txt` | 收件人列表，每行一个邮箱 |
| `config/settings.sh` | 推送时间、任务标签、GitHub 仓库 |
| `config/custom_rules.md` | 自定义要求（比赛分类、板块增减、格式要求等） |

`manage.sh` 是统一入口，改完自动重建定时任务：

```sh
sh manage.sh users                     # 查看收件人
sh manage.sh add-user a@b.com          # 加用户 + 自动重建任务
sh manage.sh remove-user a@b.com       # 移除用户 + 重建
sh manage.sh set-time 07:30            # 改推送时间
sh manage.sh rule "论文改成 5 篇"       # 追加自定义要求
sh manage.sh rules                     # 查看所有规则
sh manage.sh rebuild                   # 从配置重新生成提示词并重建任务
sh manage.sh send-test a@b.com         # 发测试邮件（不填则发全部）
sh manage.sh replies                   # 检查邮件回复
sh manage.sh sync                      # 同步变更到 GitHub（需 GITHUB_TOKEN）
sh manage.sh status                    # 查看状态
```

`daily_brief_prompt.txt` 由 `manage.sh` 从配置自动生成，不要手改。
`send_mail.py` 发信时直接读 `config/subscribers.txt`（`MAIL_TO` 环境变量可临时覆盖）。

- 定时：每天 08:00（nanoMuse 定时任务，新建会话运行生成的提示词）
- 内容：GitHub 日榜 Top 10（详细指标+中文解释+链接）→ 技术算法类比赛（四维分析+优先级）→ 10 篇 arXiv 前沿论文（视觉/VLA/大模型/强化学习/世界模型/自动驾驶）
- **比赛分类规则**：AI 创作类（AIGC 视频/图片/音乐/文案等）统一归为「水赛」，单独附列、不计入正式名额；正式比赛只收需要真实 AI/微调/算法开发、名牌高校参与多的技术赛（如中国智能车未来挑战赛）
- 双向定制：回复简报邮件后，`check_replies.py` 通过 IMAP 拉取回复内容

### 发送纪律（硬规则）
- **测试/验证只发 `2499116409@qq.com`**：`send_mail.py --test` 或 `manage.sh send-test` 强制单一收件人，且不写入正式发送记录
- **正式简报每天只发一次**：`send_mail.py` 用 `state/sent.log` 按「日期+内容摘要+收件人集合」去重，重复调用会 `SKIP`；确需重发加 `--force`
- 定时任务提示词里也写明：先查 `state/sent.log`，今天发过就不再发

环境变量（不要提交到仓库）：`SMTP_USER`、`SMTP_PASSWORD`（QQ 邮箱授权码，同时用于 SMTP 发信和 IMAP 收信），可选 `MAIL_TO`、`SMTP_HOST`、`SMTP_PORT`、`GITHUB_TOKEN`。

## 依赖

- nanoMuse 环境（提供 `android-calendar` 命令行）
- `curl`、`awk`、`sed`、`python3`（仅日期算术）
- 视觉模型：用于把课表图片读成结构化数据（nanoMuse 内置）

## 使用方法

### 1. 获取课表图片

浏览器登录 `http://211.67.81.81/jwweb`，F12 → Network 复制 `ASP.NET_SessionId` Cookie 值：

```sh
JW_COOKIE='你的sessionid' sh fetch_schedule_image.sh schedule.jpg
```

### 2. 视觉识别 → 填入 courses.tsv

让视觉模型读取 `schedule.jpg`，按以下 TSV 格式（Tab 分隔）写入 `courses.tsv`：

```
代码	课程名	学分	教师	周次	星期	节次	地点
0008102005	数据结构	3.5	陈露露	1-18	一	1-2节	J1-405
```

字段说明：
- 周次：`1-18` / `2` / `6-7,12` 单双周直接写（如只写"双"需人工转成具体周）
- 星期：一/二/三/四/五/六/日
- 节次：`1-2节` / `3-4节` / `5-6节` / `7-8节` / `9-11节` 等

### 3. 同步到日历

```sh
# 同步整学期
sh sync_schedule.sh 2026-09-07 2027-01-10

# 先删除旧事件（notes 含 SYNC_JW 标记）再重新写入
sh sync_schedule.sh 2026-09-07 --fresh 2027-01-10
```

每个事件带 `SYNC_JW` 标记，避免与其他日历事件混淆；重复运行会生成重复事件，需要先用 `--fresh` 清理。

## 学期时间基准

- 2026-2027 学年第一学期第 1 周周一：**2026-09-07**
- 当前第 16 周（2026-12-21）
- 节次时间表（可按学校实际调整 `sync_schedule.sh` 的 `case_time()`）：
  - 1-2 节 08:00-09:35
  - 3-4 节 10:00-11:35
  - 5-6 节 14:00-15:35
  - 7-8 节 16:00-17:35
  - 9-11 节 18:30-21:05

## 测试

```sh
sh test_sync.sh
```

## 局限

- Cookie 会过期，需要重新登录获取
- 图片识别依赖视觉模型，偶有识别错误需人工核对 `courses.tsv`
- 考试安排接口（`KSSW/stu_ksap.aspx`）尚未接入
- 课表变化后需手动重新抓图、识别、更新 TSV
