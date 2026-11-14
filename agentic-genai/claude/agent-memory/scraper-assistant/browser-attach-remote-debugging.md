---
name: browser-attach-remote-debugging
description: Attach playwright-cli to the operator's live browser via CDP on port 9222 (`attach --cdp=http://localhost:9222`); channel-name shortcuts fail unless remote debugging is enabled, and a clean 404 on :9222 needs a full browser restart. Also holds LinkedIn/Gmail extraction tips for the attached session.
metadata:
  type: feedback
---

The operator's live, already-authenticated browser exposes no CDP debugging port by default. A channel-name attach such as `playwright-cli attach --cdp=<channel-name>` fails with "DevToolsActivePort file not found ... Make sure the browser is running with remote debugging enabled."

**Why:** The flag has to be on inside the running browser instance before attach works. It cannot be enabled retroactively from outside the process.

**How to apply:**
- Go straight to `playwright-cli attach --cdp=http://localhost:9222`. This is the confirmed working path (2026-06-30); it exposes all of the operator's open tabs. Skip the channel-name shortcut, which kept failing even after remote debugging was on.
- If it fails, ask the operator (do NOT drive their desktop blindly) to either (1) enable "Allow remote debugging for this browser instance" in the browser's remote-debugging settings page and retry, or (2) fully close the browser and relaunch it with `--remote-debugging-port=9222` (the operator has a personal launcher script for this).
- `attach --extension=...` is NOT a fallback; it looked for the extension under the wrong profile path and failed.
- Never work around a failed attach by opening a fresh `playwright-cli open --persistent` profile. That is an unauthenticated, separate browser, which defeats the purpose and is forbidden for Indeed and LinkedIn.
- **Spurious 404s (2026-08-05):** if :9222 answers with clean `404 Not Found` on `/json/version`, `/json`, `/json/list` and `/` (rather than connection-refused), confirm the owning process with `netstat -ano | findstr :9222` plus `Get-CimInstance Win32_Process`. A different process may carry the debugging flag on its command line without holding the port. Toggling the debugging checkbox did NOT fix it; a full quit and relaunch of the browser did. Ask for a restart rather than guessing more URLs or ports.
- Use `tab-new <url>` to open targets in a fresh tab so the operator's other tabs are undisturbed.

**LinkedIn job-view pages:** a single `document.querySelector('main').innerText` eval after load captured the whole rendered page (description, qualifications, salary, company About, AI insight panels) without clicking any "more" buttons. Try it before hunting for `#JobDetails_AboutTheJob_<id>` (see [[linkedin-jobview-extraction]]). Check "no longer accepting applications" with a targeted `document.body.innerText.includes(...)` eval.

**Gmail:** bruce.markham@gmail.com is Google account slot `u/1` in the operator's profile (`u/0` is an unrelated account). Use `https://mail.google.com/mail/u/1/#...`. Deep links by message id (`#inbox/<hex-id>`, `#all/<hex-id>`) often silently fall back to the inbox. Reliable workaround: navigate to `#search/<distinctive keywords>`, find the `<tr>` whose `innerText` matches, and `.click()` it via `playwright-cli eval`.

**Indeed job-alert emails** wrap the listing link in a `cts.indeed.com/v3/...` redirect (link text "View job"). Find it by filtering `<a>` tags via eval on `innerText`/`href`, then open it with `tab-new` in the attached session; it resolves to a normal `indeed.com/viewjob?jk=...` page. See [[indeed-scrape-extraction]].

See also [[scraper-assistant-session-start]] for the startup checklist.
