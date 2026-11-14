---
name: indeed-status-verification
description: Reading Indeed open/closed flags inside the operator's attached live browser
metadata:
  type: feedback
---


**Determining open/closed on an Indeed viewjob page**: visible page text is NOT reliable — a live listing can render with no visible "Posted X days ago" text and even no visible Apply button in the DOM (sidebar sometimes doesn't render depending on account/session state). Do NOT conclude "closed" just because Apply button/posted-date text is absent from `innerText` or the accessibility snapshot.

The reliable signal is in the page's embedded JSON-LD/state blob in `document.documentElement.outerHTML`: search for `"expired":true` or `"expired":false` (appears near `datePublished`, `normalizedTitle`, employer name). This is Indeed's own structured-data flag and is authoritative. Grep pattern: `/"expired"\s*:\s*(true|false)/i`. `datePublished` next to it is a JS epoch-ms timestamp — convert with `new Date(ms).toISOString()`.

Only trust visible "This job has expired on Indeed" text if it actually appears in `innerText` — the string also exists in Indeed's bundled i18n JSON as an unused template (e.g. `"This job has expired on Indeed":[null,""]`) even on live listings, so a raw HTML substring match on that phrase gives false positives. Match against `innerText`, not `outerHTML`, for the human-visible banner; use the `expired` JSON flag as the primary check regardless.

**cts.indeed.com tracked redirect links (from email digests)** resolve via `playwright-cli goto` inside a session attached to the operator's real, already-authenticated browser (`attach --cdp=http://localhost:9222`, see [[browser-attach-remote-debugging]]); each `goto` cleanly redirects to the canonical `indeed.com/viewjob?jk=...` page. If the attach fails or the page is blocked, STOP and report.

**Why**: burned time assuming absent apply-button/posted-date text meant "closed" when the authoritative `expired` JSON field said otherwise.

**UPDATE (2026-08-30b): `expiredJobMetadataModel:null` is NOT a reliable "live" signal — it can be `null` on a confirmed-expired job.** On jk=c42553ce4a586efc (Komatsu America "Engineer III, Embedded Software Developer") the page had `"isJobExpired":true` in `outerHTML` AND rendered the visible "This job has expired on Indeed" banner at the top of `#main` content, yet `jobInfoWrapperModel...expiredJobMetadataModel` was still `null`. Precedence for a verdict: (1) visible "This job has expired on Indeed" text in `body.innerText` and (2) `"isJobExpired":true` are each authoritative for EXPIRED — either one alone = EXPIRED. `expiredJobMetadataModel` populated also = EXPIRED, but `expiredJobMetadataModel:null` proves nothing on its own. Note also: on an expired job the full JD body still renders (Komatsu one had a complete multi-section description, ~6300-char body) and there is NO apply button/`applystart` link at all — so "description renders" is not a live signal either.

**How to apply**: for any Indeed status-check task, go straight to the `"expired":`/`"isJobExpired":` flag via `eval` on `document.documentElement.outerHTML` (works from a `#jobDescriptionText` or general script-tag grep too — `[...document.querySelectorAll('script')].find(s=>s.textContent.includes('"expired"'))`). For cts.indeed.com links from email digests, attach to the operator's live browser first and `goto` the link directly — don't preemptively hand back to the user.




**UPDATE (2026-08-30): newer Indeed viewjob page state blob may have NO `"expired":`/`isJobExpired` key at all.** On jk=4255a5a72a835662 (GigXR Unity Engineer) attached to operator's real browser, `outerHTML` contained no `isJobExpired` or `"expired":` flag; the only `xpired` hits were unrelated A/B allocation names (`g4j_expired_vj_recommended_jobs_tst`, `isExpiredVjRecommendedJobsActive`). The authoritative liveness signal in this layout: `jobInfoWrapperModel.jobInfoModel.expiredJobMetadataModel` — `null` = LIVE, populated = expired. Sibling `appliedStateBannerModel` is also `null` on a clean live job. Grep `expiredJobMetadataModel` and read the value. Corroborate with: full JD renders under "Full job description" (note: `#jobDescriptionText` selector no longer present — text is in a different container), a real `<a>` to `indeed.com/applystart?jk=...` exists, and no "expired/no longer available" phrase in `innerText`.
