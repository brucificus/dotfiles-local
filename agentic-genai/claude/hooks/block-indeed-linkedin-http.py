#!/usr/bin/env python3
"""PreToolUse hook: deny non-browser requests to Indeed and LinkedIn.

Rule: these sites are reached ONLY through the operator's live, already-authenticated
browser (playwright-cli attached to it). No curl/wget/iwr/scripted HTTP/WebFetch.
"""
import json
import re
import sys
from urllib.parse import urlparse

SITE = re.compile(r"(?:^|[^a-z0-9])(?:[a-z0-9-]+\.)*(?:indeed|linkedin)\.com\b|\blnkd\.in\b", re.I)
FETCHER = re.compile(
    r"\bcurl(?:\.exe)?\b|\bwget\b|\bInvoke-WebRequest\b|\bInvoke-RestMethod\b|\biwr\b|\birm\b"
    # Libraries: match request-making use only. Parsing helpers (urllib.parse) and
    # prose such as "handles requests." in card text must not count.
    r"|\brequests\.(?:get|post|put|patch|delete|head|options|request|session)\b"
    r"|\bimport\s+requests\b|\bfrom\s+requests\s+import\b"
    r"|\burllib\.request\b|\bfrom\s+urllib\s+import\s+[^\n;]*\brequest\b|\burllib[23]\b|\burlopen\b"
    r"|\bhttpx\b|\bhttp\.client\b|\baiohttp\b|Net\.WebClient|HttpClient"
    r"|\bfetch\s*\(|node-fetch|\bhttpie\b|\bhttp\s+(?:get|post)\b|\bxh\b",
    re.I,
)

REASON = (
    "BLOCKED: Indeed and LinkedIn may only be requested through the operator's live, "
    "already-authenticated browser (playwright-cli attached to it). No curl, wget, "
    "Invoke-WebRequest, scripted HTTP, WebFetch, or guest endpoints. Stop and report to the operator."
)


def deny():
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": REASON,
    }}))
    sys.exit(0)


def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        sys.exit(0)
    tool = data.get("tool_name", "")
    ti = data.get("tool_input") or {}

    if tool == "WebFetch":
        host = (urlparse(ti.get("url", "")).hostname or "").lower()
        if re.search(r"(?:^|\.)(?:indeed|linkedin)\.com$", host) or host == "lnkd.in":
            deny()
        sys.exit(0)

    if tool in ("Bash", "PowerShell"):
        cmd = ti.get("command", "") or ""
        if SITE.search(cmd) and FETCHER.search(cmd):
            deny()
    sys.exit(0)


main()
