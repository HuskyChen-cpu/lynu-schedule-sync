#!/usr/bin/env python3
"""Send a daily brief markdown file to the configured mailbox.

Credentials are read from environment variables; values are never printed.
"""
import os
import sys
import smtplib
import ssl
from email.mime.text import MIMEText
from email.header import Header
from email.utils import formataddr


TEST_EMAIL = "2499116409@qq.com"   # 测试/验证默认收件人（硬规则：只发这个）


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    is_test = "--test" in sys.argv
    force = "--force" in sys.argv
    if not args:
        print("ERROR: usage: send_mail.py <markdown_file> [--test] [--force]")
        sys.exit(1)
    with open(args[0], "r", encoding="utf-8") as f:
        body = f.read()

    user = os.environ.get("SMTP_USER", "")
    password = os.environ.get("SMTP_PASSWORD", "")

    # Default SMTP server inferred from the sender's domain.
    default_host = "smtp.qq.com"
    if user.endswith("@lynu.edu.cn"):
        default_host = "smtp.exmail.qq.com"
    elif "@" in user and not user.endswith("@qq.com"):
        default_host = "smtp." + user.split("@", 1)[1]
    host = os.environ.get("SMTP_HOST", default_host)
    try:
        port = int(os.environ.get("SMTP_PORT", "465"))
    except ValueError:
        print("ERROR: SMTP_PORT must be an integer")
        sys.exit(2)

    # 收件人优先级: MAIL_TO 环境变量 > config/subscribers.txt
    sub_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "config", "subscribers.txt")
    to_raw = os.environ.get("MAIL_TO")
    if to_raw is None:
        if os.path.exists(sub_file):
            lines = [l.strip() for l in open(sub_file, encoding="utf-8")]
            to_raw = ",".join(l for l in lines if l and not l.startswith("#"))
        else:
            to_raw = "2499116409@qq.com"
    to_addrs = [a.strip() for a in to_raw.replace(";", ",").split(",") if a.strip() and not a.strip().startswith("#")]
    if is_test:
        # 测试模式硬规则：只发 2499，忽略 subscribers.txt 与 MAIL_TO 里的其他人
        to_addrs = [TEST_EMAIL]
    sender = os.environ.get("SMTP_SENDER", user)

    if not user or not password:
        print("ERROR: SMTP_USER or SMTP_PASSWORD is not set")
        sys.exit(3)
    if not to_addrs:
        print("ERROR: no recipient configured")
        sys.exit(4)

    # ---- 同日去重：同一天、同一收件人集合、同一正文摘要，只发一次 ----
    import hashlib, time, datetime
    state_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "state")
    os.makedirs(state_dir, exist_ok=True)
    key = hashlib.sha1((body + "|" + ",".join(sorted(to_addrs))).encode("utf-8")).hexdigest()[:16]
    today = datetime.date.today().isoformat()
    sent_file = os.path.join(state_dir, "sent.log")
    sent_lines = []
    if os.path.exists(sent_file):
        sent_lines = [l.strip() for l in open(sent_file, encoding="utf-8") if l.strip()]
    if not is_test and not force and any(l.startswith(today + "|" + key + "|") for l in sent_lines):
        print("SKIP: 今天已发送过相同内容，如需重发请加 --force")
        sys.exit(0)

    msg = MIMEText(body, "plain", "utf-8")
    msg["Subject"] = Header("每日简报 · GitHub 热点 / AI 竞赛 / 前沿论文", "utf-8")
    msg["From"] = formataddr(("nanoMuse 每日简报", sender))
    msg["To"] = ", ".join(to_addrs)

    context = ssl.create_default_context()
    if port == 465:
        with smtplib.SMTP_SSL(host, port, context=context, timeout=30) as s:
            s.login(user, password)
            s.sendmail(sender, to_addrs, msg.as_string())
    else:
        with smtplib.SMTP(host, port, timeout=30) as s:
            s.starttls(context=context)
            s.login(user, password)
            s.sendmail(sender, to_addrs, msg.as_string())

    # 记录已发，供同日去重使用（测试模式不记录，避免影响正式发送判断）
    if not is_test:
        with open(sent_file, "a", encoding="utf-8") as f:
            f.write(f"{today}|{key}|{len(to_addrs)}|{','.join(to_addrs)}\n")

    print("OK: mail sent to " + ", ".join(to_addrs))


if __name__ == "__main__":
    main()
