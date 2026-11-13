#!/usr/bin/env pwsh

<#
.SYNOPSIS
    Smoke test for Add-KanbanCardLogEntry.ps1. Uses temp files only; exits non-zero on any failure.
#>
[CmdletBinding()]
param (
    [string] $DateFormatterScript = [System.IO.Path]::Combine($HOME, 'source', 'repos', '_forks', 'brucificus--dotfiles', 'bin', 'Format-LexicographicalDate.ps1')
)

$ErrorActionPreference = 'Stop'
$sut = Join-Path $PSScriptRoot 'Add-KanbanCardLogEntry.ps1'
$dir = Join-Path ([System.IO.Path]::GetTempPath()) "kcle-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $dir | Out-Null
$failures = 0
$date = [datetime] '2026-10-28'
$hdr = '#### Y2026 W44 10-28 Wednesday (D301)'

function Invoke-Sut ([string] $File, [string] $Text, [switch] $Create) {
    & $sut -Path $File -Date $date -Addendum $Text -CreateCardIfMissing:([bool] $Create) -DateFormatterScript $DateFormatterScript
}
function New-Card ([string] $Name, [string] $Content) {
    $p = Join-Path $dir $Name
    [System.IO.File]::WriteAllText($p, $Content, [System.Text.UTF8Encoding]::new($false))
    $p
}
function Assert ([string] $Label, [bool] $Ok) {
    if ($Ok) { Write-Host "PASS  $Label" } else { Write-Host "FAIL  $Label" -ForegroundColor Red; $script:failures++ }
}
function Read-Raw ([string] $p) { [System.IO.File]::ReadAllText($p) }

try {
    # 1. missing file, no switch -> error, nothing created
    $p = Join-Path $dir 'ghost.md'
    $threw = $false; try { Invoke-Sut $p 'x' | Out-Null } catch { $threw = $true }
    Assert 'missing file without -CreateCardIfMissing throws and creates nothing' ($threw -and -not (Test-Path $p))

    # 2. missing file with switch -> created
    $r = Invoke-Sut $p 'First contact.' -Create
    $t = Read-Raw $p
    Assert 'missing file with -CreateCardIfMissing is created and returned' ($r -is [System.IO.FileInfo] -and $t -match '(?m)^### Log' -and $t.Contains("$hdr`n`nFirst contact.") -and $t -match 'modified: 2026-10-28')

    # 3. idempotent: same text again -> nothing returned, bytes identical
    $before = Read-Raw $p
    $r = Invoke-Sut $p 'First contact.'
    Assert 'exact text already present -> no output, file unchanged' ($null -eq $r -and (Read-Raw $p) -eq $before)

    # 4. section exists, different text -> appended in that section
    $r = Invoke-Sut $p 'Second paragraph.'
    $t = Read-Raw $p
    Assert 'differing text appends to existing day section' ($r -and $t.Contains("First contact.`n`nSecond paragraph.`n") -and ([regex]::Matches($t, [regex]::Escape($hdr))).Count -eq 1)

    # 5. new day appended after last day entry and before trailing Verbatim heading
    $c = "---`nmodified: 2026-10-01`n---`n`n### Log`n`n#### Y2026 W40 10-01 Thursday (D274)`n`nOld.`n`n##### Verbatim job description (collected 2026-10-16)`n`n````text`n## Not a heading`n#### Y2026 W99 01-01 Mon (D001)`n````n"
    $p = New-Card 'verbatim.md' $c
    $r = Invoke-Sut $p 'New entry.'
    $t = Read-Raw $p
    Assert 'new day lands before trailing Verbatim section, fenced pseudo-headings ignored' ($t.IndexOf($hdr) -gt $t.IndexOf('Old.') -and $t.IndexOf($hdr) -lt $t.IndexOf('##### Verbatim') -and $t -match 'modified: 2026-10-28')

    # 6. later day entry after verbatim block (TaskVerse shape): new day goes after the LAST day entry
    $c = "---`nmodified: 2026-10-01`n---`n`n### Log`n`n#### Y2026 W40 10-01 Thursday (D274)`n`nA.`n`n##### Verbatim job description (collected 2026-10-16)`n`nJD text`n`n#### Y2026 W43 10-21 Wednesday (D294)`n`nLater.`n"
    $p = New-Card 'taskverse.md' $c
    Invoke-Sut $p 'Newest.' | Out-Null
    $t = Read-Raw $p
    Assert 'new day goes after the last day entry even when a verbatim block precedes it' ($t.IndexOf($hdr) -gt $t.IndexOf('Later.') -and $t.EndsWith("Newest.`n"))

    # 7. CRLF preserved
    $p = New-Card 'crlf.md' ("---`r`nmodified: 2026-10-01`r`n---`r`n`r`n### Log`r`n`r`n#### Y2026 W40 10-01 Thursday (D274)`r`n`r`nA.`r`n")
    Invoke-Sut $p 'B.' | Out-Null
    $t = Read-Raw $p
    Assert 'CRLF file stays CRLF' ($t -notmatch '(?<!\r)\n' -and $t.Contains("$hdr`r`n`r`nB."))

    # 8. no ### Log, no created/kind -> Log inserted after frontmatter, modified bumped
    $p = New-Card 'nolog.md' "---`nmodified: 2026-01-01`n---`n`n## About`n`nText.`n"
    Invoke-Sut $p 'Hello.' | Out-Null
    $t = Read-Raw $p
    Assert 'missing ### Log is created after frontmatter, body preserved' ($t.IndexOf('### Log') -lt $t.IndexOf('## About') -and $t.Contains($hdr) -and $t -match 'modified: 2026-10-28' -and $t.Contains("Text."))

    # 9. no frontmatter at all / no modified key
    $p = New-Card 'nofm.md' "### Log`n`n#### Y2026 W40 10-01 Thursday (D274)`n`nA.`n"
    Invoke-Sut $p 'B.' | Out-Null
    $t = Read-Raw $p
    Assert 'missing frontmatter is created with modified' ($t.StartsWith("---`nmodified: 2026-10-28`n---`n"))
    $p = New-Card 'nomod.md' "---`ncreated: 2026-01-01`nkind: kanban/jobhunt`n---`n`n### Log`n"
    Invoke-Sut $p 'B.' | Out-Null
    $t = Read-Raw $p
    Assert 'missing modified key is added after created' ($t -match "(?m)^created: 2026-01-01\nmodified: 2026-10-28\n" -and $t.Contains($hdr))

    # 10. multi-paragraph addendum, then idempotent
    $p = New-Card 'multi.md' "---`nmodified: 2026-01-01`n---`n`n### Log`n"
    Invoke-Sut $p "P1.`n`nP2." | Out-Null
    $r = Invoke-Sut $p "P1.`n`nP2."
    Assert 'multi-paragraph addendum is idempotent' ($null -eq $r)

    # 11. -WhatIf writes nothing and returns nothing
    $p = New-Card 'whatif.md' "---`nmodified: 2026-01-01`n---`n`n### Log`n"
    $before = Read-Raw $p
    $r = & $sut -Path $p -Date $date -Addendum 'W.' -DateFormatterScript $DateFormatterScript -WhatIf
    Assert '-WhatIf leaves file untouched' ($null -eq $r -and (Read-Raw $p) -eq $before)

    # 12. relative path rejected
    $threw = $false; try { & $sut -Path 'rel.md' -Date $date -Addendum 'x' | Out-Null } catch { $threw = $true }
    Assert 'relative path rejected' $threw
}
finally {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures) { Write-Host "$failures failure(s)" -ForegroundColor Red; exit 1 }
Write-Host 'All passed'
