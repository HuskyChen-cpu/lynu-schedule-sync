#!/usr/bin/env python3
"""Check INBOX for replies to the daily brief via IMAP (credentials from env)."""
import imaplib, os, email, re
from email.header import decode_header

def safe_decode(b, enc=None):
    for e in (enc, "utf-8", "gb18030", "latin-1"):
        if not e or e.lower() == "unknown-8bit":
            continue
        try:
            return b.decode(e, "ignore")
        except (LookupError, UnicodeDecodeError):
            continue
    return b.decode("utf-8", "ignore")

def dec(s):
    if not s: return ""
    out = []
    for text, enc in decode_header(s):
        out.append(safe_decode(text, enc) if isinstance(text, bytes) else text)
    return "".join(out)

user = os.environ.get("SMTP_USER", "")
pwd = os.environ.get("SMTP_PASSWORD", "")
if not user or not pwd:
    print("ERROR: SMTP_USER / SMTP_PASSWORD not set")
    raise SystemExit(1)

try:
    m = imaplib.IMAP4_SSL("imap.qq.com", 993, timeout=20)
    m.login(user, pwd)
    m.select("INBOX")
    # 只扫最近 7 天，避免遍历全部收件箱
    import datetime
    since = (datetime.date.today() - datetime.timedelta(days=7)).strftime("%d-%b-%Y")
    status, data = m.search(None, '(SINCE ' + since + ')')
    ids = (data[0] or b"").split()
    replies = []
    for mid in ids:
        st, msg_data = m.fetch(mid, "(BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)])")
        if st != "OK" or not msg_data or not msg_data[0]: continue
        hdr = email.message_from_bytes(msg_data[0][1])
        subj, sender = dec(hdr.get("Subject")), dec(hdr.get("From"))
        # 只保留对「每日简报」的回复（用户常用同一邮箱回复，不能按发件人排除）
        if not re.search(r"回复|Re:", subj, re.I): continue
        if "简报" not in subj: continue
        replies.append((mid, sender, subj))
    print("recent replies:", len(replies))
    for mid, sender, subj in replies[-3:]:
        st, full = m.fetch(mid, "(RFC822)")
        body = ""
        if st == "OK" and full and full[0]:
            msg = email.message_from_bytes(full[0][1])
            if msg.is_multipart():
                for part in msg.walk():
                    if part.get_content_type() == "text/plain":
                        body = safe_decode(part.get_payload(decode=True) or b"", part.get_content_charset())
                        break
            else:
                body = safe_decode(msg.get_payload(decode=True) or b"", msg.get_content_charset())
            # 截取第一段正文，去掉引文
            body = body.split("---原始邮件---")[0].split("-- ")[0].strip()
        print("---")
        print("From:", sender)
        print("Subject:", subj)
        print("Body:", body.strip()[:300])
    m.logout()
except Exception as e:
    print("IMAP ERROR:", type(e).__name__, str(e)[:120])
