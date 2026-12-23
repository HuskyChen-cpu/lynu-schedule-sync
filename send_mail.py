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


def main():
    if len(sys.argv) < 2:
        print("ERROR: usage: send_mail.py <markdown_file>")
        sys.exit(1)
    with open(sys.argv[1], "r", encoding="utf-8") as f:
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
    sender = os.environ.get("SMTP_SENDER", user)

    if not user or not password:
        print("ERROR: SMTP_USER or SMTP_PASSWORD is not set")
        sys.exit(3)
    if not to_addrs:
        print("ERROR: no recipient configured")
        sys.exit(4)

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

    print("OK: mail sent to " + ", ".join(to_addrs))


if __name__ == "__main__":
    main()
