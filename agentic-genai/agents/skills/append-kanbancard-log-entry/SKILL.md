---
name: append-kanbancard-log-entry
description: Add prose to the "### Log" of ONE markdown kanban card (company / job-lead note) under a day subheading for a given date, deterministically via PowerShell. Creates the day heading if missing, skips if the exact text is already there, appends if the day exists with different text, repairs missing Log/frontmatter, bumps `modified:`, and reports whether the file changed. Use whenever an agent must append a dated log entry to a card in `Resources/Kanban Tasks`.
argument-hint: <absolute card path> <date yyyy-MM-dd> <addendum prose> [-CreateCardIfMissing]
---

# Append kanban card log entry

Never hand-edit a card's Log heading, ordering, or `modified:` line. Run the script; it does all three and tells you if anything changed. One card per invocation, addressed by absolute path. No MCPs.

## Invocation

```powershell
$r = & 'C:\Users\Bruce\source\repos\_forks\brucificus--dotfiles-local\agentic-genai\agents\skills\append-kanbancard-log-entry\scripts\Add-KanbanCardLogEntry.ps1' `
    -Path 'D:\ObsidianVaults\Journal\Resources\Kanban Tasks\Acme.md' `
    -Date '2026-10-28' `
    -Addendum $prose
```

(Adjust the script path to wherever this skill folder is deployed.)

| Parameter | Required | Meaning |
|---|---|---|
| `-Path` | yes | Absolute path of the card. Relative paths are rejected. |
| `-Date` | yes | The day the entry belongs to. Drives the `#### ...` header and `modified:`. Pass the date explicitly; never rely on "now". |
| `-Addendum` | yes | The prose. Multi-paragraph allowed (blank-line separated). Written verbatim, markdown included. |
| `-CreateCardIfMissing` | no | Only then may a nonexistent card be created. Without it a missing file is a terminating error (guards against stale paths spawning ghost/duplicate cards). Parent folder must already exist. |
| `-DateFormatterScript` | no | Defaults to `...\brucificus--dotfiles\bin\Format-LexicographicalDate.ps1`. |
| `-WhatIf` | no | Dry run: writes and returns nothing. |

Use `-CreateCardIfMissing` only when you have already checked the vault (and the board) and are certain the card is genuinely new. Creating a card does NOT add it to the kanban board; placing it in a column is a separate step.

## Result contract

- **Returns a `FileInfo`** (`Get-Item` of the card) when the file was created or modified.
- **Returns nothing** when the exact addendum text was already present under that date's heading.
- **Throws** on: missing file without `-CreateCardIfMissing`, relative path, missing/unparseable date formatter, missing parent folder.

Branch on it: `if ($r) { changed } else { already present }`. Treat "nothing" as success, not failure.

## What the script does (decision ladder)

1. Header text comes from the date-formatter script (`Y2026 W44 10-28 Wed (D301)`); the abbreviated weekday is expanded to the full name (`Wednesday`) and prefixed with `#### `. Result: `#### Y2026 W44 10-28 Wednesday (D301)`.
2. Find `### Log` (ignoring fenced code blocks). If missing, create it right after the frontmatter with today's section (cards like "Salvation Army Center of Hope" start with `## About` and have no Log).
3. Find the exact day header inside the Log.
   - **Found**: if the addendum text (newline-normalized, trimmed) already appears in that section, stop with no change (happiest path). Otherwise append it as new paragraph(s) at the end of that section.
   - **Not found**: insert header + addendum after the body of the LAST `#### Y... (D###)` day section, which ends at the next heading of level 5 or higher up (so a following `##### Verbatim job description(s)` block stays below it), or at the end of the Log region / file. Chronological, newest last.
4. Frontmatter: set `modified: <yyyy-MM-dd of -Date>`; add the key (after `created:` if present) or the whole frontmatter block if absent. Only done when content changed.
5. Preserves CRLF vs LF and BOM state; writes UTF-8.

## Writing the addendum

- Plain prose paragraphs, blank-line separated; bullets and `> ` callouts are fine. Do not include the day header yourself.
- To be idempotent, re-sending the identical text is a no-op; changing even a character appends a second copy, so reuse the same string when retrying.
- Fenced code (```` ``` ````) inside the addendum is fine, but avoid lines starting with `#` outside fences, since they would be read as headings on later runs.

## Known limits

- Multiple matching headers for the same day: the last one is used.
- The script does not touch the kanban board file; card moves are a separate operation.

## Verifying changes to the script

Run `scripts/Test-AddKanbanCardLogEntry.ps1` (temp files only; prints PASS/FAIL per case, exit code 1 on failure).
