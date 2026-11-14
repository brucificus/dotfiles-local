---
name: state-of-colorado-neogov-listing
description: State of Colorado jobs = NEOGOV governmentjobs.com/careers/colorado; keywords ignored, paginate partial HTML with X-Requested-With; CCCS has own board hr.cccs.edu
metadata:
  type: reference
---

- Requesting "https://www.governmentjobs.com/careers/colorado?page=N"` returns server-rendered job cards (href /careers/colorado/jobs/<id>/<slug>); `keywords=` is ignored, so paginate N=1..~44 until no new hrefs, then grep titles. Page order shuffles; total varies 328-346 between passes, so one miss is weak evidence of absence.
- Plain page shows "0 jobs found" (JS-loaded). /jobs?keywords= and /jobs/search 404.
- Colorado Community College System (CCCS) CTE postings appear on LinkedIn as "State of Colorado" but live on hr.cccs.edu/jobs/search/system-office-search-page (server-rendered); OIT roles ("Remote From Anywhere In CO") are on NEOGOV.
- LinkedIn guest API: removed id returns bare HTTP 404 (0 bytes), not a closed banner.
