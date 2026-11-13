#!/usr/bin/env pwsh

<#
.SYNOPSIS
    Appends prose to the "Log" of one markdown kanban card, under a day subheading for the given date.

.DESCRIPTION
    Operates on exactly one card file, addressed by absolute path. The card is a markdown note
    (Obsidian Kanban task) whose log lives under a "### Log" heading, with one "#### <day header>"
    subsection per day, oldest first.

    Behavior, in order:
      1. If today's subsection already contains the addendum text exactly (line endings and
         leading/trailing whitespace ignored), nothing is changed and nothing is returned.
      2. Otherwise the card is repaired as needed and the addendum is written:
           - missing "### Log" heading  -> created right after the frontmatter (or at the top)
           - missing day subsection     -> added after the last existing day subsection, before any
                                           following non-day heading such as "##### Verbatim ..."
           - day subsection exists      -> addendum appended at the end of that subsection
      3. The frontmatter "modified:" value is set to -Date (added if missing; a minimal frontmatter
         block is created if the card has none). Because the card changed, this always happens.

    The day header text is not computed here. It is obtained from the date-formatter script
    (-DateFormatterScript, default Format-LexicographicalDate.ps1 in the dotfiles bin), and its
    abbreviated weekday ("Wed") is expanded to the full name ("Wednesday") because the cards spell
    weekdays out. The result is prefixed with "#### ".

    Line-ending style (CRLF vs LF) and the presence of a UTF-8 BOM are preserved. Headings inside
    fenced code blocks are ignored. A card that does not exist is an error unless -CreateCardIfMissing is
    given, so that a stale path cannot spawn a ghost card.

.PARAMETER Path
    Absolute path of the card file.

.PARAMETER Date
    The day the log entry belongs to. Drives the day header and the "modified:" frontmatter value.

.PARAMETER Addendum
    The prose to add. May span several paragraphs (blank-line separated). Written verbatim.

.PARAMETER CreateCardIfMissing
    Allows the card file to be created (with created/modified/kind/tags frontmatter) when -Path does
    not exist. The parent directory must already exist.

.PARAMETER DateFormatterScript
    Path of the script that turns a date into the day-header text (default: Format-LexicographicalDate.ps1
    under ~/source/repos/_forks/brucificus--dotfiles/bin). It is invoked as `& <script> <[datetime]>`
    and must emit one line shaped like "Y2026 W44 10-28 Wed (D301)".

.OUTPUTS
    System.IO.FileInfo -- the result of Get-Item on the card, only when the file was changed (or created).
    Nothing is emitted when the file is unchanged (including under -WhatIf).

.EXAMPLE
    $r = ./Add-KanbanCardLogEntry.ps1 -Path 'D:\Vault\Resources\Kanban Tasks\Acme.md' -Date 2026-10-28 `
        -Addendum 'An email inbox scan was performed today (2026-10-28). It surfaced ...'
    if ($r) { "changed: $($r.FullName)" } else { 'unchanged' }

.EXAMPLE
    ./Add-KanbanCardLogEntry.ps1 'D:\Vault\Resources\Kanban Tasks\NewCo.md' (Get-Date) 'First contact.' -CreateCardIfMissing
#>
[CmdletBinding(SupportsShouldProcess = $true)]
[OutputType([System.IO.FileInfo])]
param (
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateScript({ [System.IO.Path]::IsPathRooted($_) }, ErrorMessage = 'Path must be an absolute file path.')]
    [string] $Path,

    [Parameter(Mandatory = $true, Position = 1)]
    [datetime] $Date,

    [Parameter(Mandatory = $true, Position = 2)]
    [ValidateScript({ -not [string]::IsNullOrWhiteSpace($_) }, ErrorMessage = 'Addendum must not be empty.')]
    [string] $Addendum,

    [switch] $CreateCardIfMissing,

    [string] $DateFormatterScript = [System.IO.Path]::Combine($HOME, 'source', 'repos', '_forks', 'brucificus--dotfiles', 'bin', 'Format-LexicographicalDate.ps1')
)

Begin {
    $ErrorActionPreference = 'Stop'
    Set-StrictMode -Version Latest

    $dayHeaderPattern = '^####\s+Y\d{4} W\d{2} \d{2}-\d{2} \w+ \(D\d{3}\)'
    $stamp = $Date.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)

    function Get-DayHeader {
        if (-not (Test-Path -LiteralPath $DateFormatterScript -PathType Leaf)) {
            throw "Date formatter script not found: $DateFormatterScript"
        }
        $out = @(& $DateFormatterScript $Date.Date)
        if ($out.Count -ne 1) { throw "Date formatter script must emit exactly one line; got $($out.Count)." }
        $m = [regex]::Match([string] $out[0], '^(Y\d{4} W\d{2} \d{2}-\d{2}) (\w+) (\(D\d{3}\))$')
        if (-not $m.Success) { throw "Unrecognized date formatter output: '$($out[0])'" }
        $abbr = $Date.ToString('ddd', [System.Globalization.CultureInfo]::InvariantCulture)
        $full = $Date.DayOfWeek.ToString()
        $day = $m.Groups[2].Value
        if ($day -ne $abbr -and $day -ne $full) { throw "Weekday '$day' in formatter output does not match $stamp ($full)." }
        "#### $($m.Groups[1].Value) $full $($m.Groups[3].Value)"
    }

    # One bool per line: true for fence delimiter lines and lines inside a fenced code block.
    function Get-FenceMask ([System.Collections.Generic.List[string]] $Lines) {
        $mask = New-Object 'bool[]' $Lines.Count
        $fence = $null
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            $m = [regex]::Match($Lines[$i], '^\s{0,3}(`{3,}|~{3,})')
            if ($null -eq $fence) {
                if ($m.Success) { $fence = $m.Groups[1].Value; $mask[$i] = $true }
            } else {
                $mask[$i] = $true
                if ($m.Success -and $m.Groups[1].Value[0] -eq $fence[0] -and $m.Groups[1].Length -ge $fence.Length -and $Lines[$i].Trim() -eq $m.Groups[1].Value) {
                    $fence = $null
                }
            }
        }
        , $mask
    }

    # Heading level (1-6) per line, 0 for non-headings and anything inside a fence.
    function Get-HeadingLevels ([System.Collections.Generic.List[string]] $Lines) {
        $mask = Get-FenceMask $Lines
        $levels = New-Object 'int[]' $Lines.Count
        for ($i = 0; $i -lt $Lines.Count; $i++) {
            if ($mask[$i]) { continue }
            $m = [regex]::Match($Lines[$i], '^(#{1,6})\s+\S')
            if ($m.Success) { $levels[$i] = $m.Groups[1].Length }
        }
        , $levels
    }

    # First index in (After, Limit) whose heading level is 1..MaxLevel; Limit when none.
    function Find-NextHeading ([int[]] $Levels, [int] $After, [int] $Limit, [int] $MaxLevel) {
        for ($j = $After + 1; $j -lt $Limit; $j++) {
            if ($Levels[$j] -ge 1 -and $Levels[$j] -le $MaxLevel) { return $j }
        }
        $Limit
    }

    function Find-LastNonBlank ([System.Collections.Generic.List[string]] $Lines, [int] $From, [int] $ToExclusive) {
        for ($j = $ToExclusive - 1; $j -ge $From; $j--) {
            if ($Lines[$j].Trim() -ne '') { return $j }
        }
        $From
    }

    # Inserts Block at Index, adding a blank line before/after when the neighbours are not blank.
    function Add-Block ([System.Collections.Generic.List[string]] $Lines, [int] $Index, [string[]] $Block) {
        $b = [System.Collections.Generic.List[string]]::new([string[]] $Block)
        if ($Index -gt 0 -and $Lines[$Index - 1].Trim() -ne '') { $b.Insert(0, '') }
        if ($Index -lt $Lines.Count -and $Lines[$Index].Trim() -ne '') { $b.Add('') }
        $Lines.InsertRange($Index, $b)
    }

    function Find-FrontmatterEnd ([System.Collections.Generic.List[string]] $Lines) {
        if ($Lines.Count -gt 1 -and $Lines[0].TrimEnd() -eq '---') {
            for ($i = 1; $i -lt $Lines.Count; $i++) {
                if ($Lines[$i].TrimEnd() -eq '---') { return $i }
            }
        }
        -1
    }

    function Set-ModifiedStamp ([System.Collections.Generic.List[string]] $Lines) {
        $fmEnd = Find-FrontmatterEnd $Lines
        if ($fmEnd -lt 0) {
            $Lines.InsertRange(0, [string[]] @('---', "modified: $stamp", '---', ''))
            return
        }
        $createdAt = -1
        for ($i = 1; $i -lt $fmEnd; $i++) {
            if ($Lines[$i] -match '^modified\s*:') { $Lines[$i] = "modified: $stamp"; return }
            if ($createdAt -lt 0 -and $Lines[$i] -match '^created\s*:') { $createdAt = $i }
        }
        $Lines.Insert($(if ($createdAt -ge 0) { $createdAt + 1 } else { 1 }), "modified: $stamp")
    }

    function ConvertTo-Newline ([string] $Text, [string] $Nl) { ($Text -replace "`r`n", "`n" -replace "`r", "`n") -replace "`n", $Nl }
}

Process {
    $header = Get-DayHeader
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $addendumLf = ($Addendum -replace "`r`n", "`n" -replace "`r", "`n").Trim()
    $paragraphs = [string[]] ($addendumLf -split "`n")

    # ---- missing file ----
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        if (-not $CreateCardIfMissing) {
            throw "Card not found: $Path (pass -CreateCardIfMissing to create it)."
        }
        $parent = [System.IO.Path]::GetDirectoryName($Path)
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) { throw "Parent directory does not exist: $parent" }
        $new = @('---', "created: $stamp", "modified: $stamp", 'kind: kanban/jobhunt', 'tags:', '  - opportunities/employment', '---', '', '### Log', '', $header, '') + $paragraphs
        if ($PSCmdlet.ShouldProcess($Path, 'Create card with log entry')) {
            [System.IO.File]::WriteAllText($Path, (($new -join "`n") + "`n"), $utf8)
            Get-Item -LiteralPath $Path
        }
        return
    }

    # ---- existing file ----
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $text = [System.IO.File]::ReadAllText($Path)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [System.Collections.Generic.List[string]]::new([string[]] @($text -split "`r?`n"))
    while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }

    $levels = Get-HeadingLevels $lines
    $logIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($levels[$i] -eq 3 -and $lines[$i] -match '^###\s+Log\s*$') { $logIdx = $i; break }
    }

    if ($logIdx -lt 0) {
        # No log yet: create it (with today's subsection) right after the frontmatter, or at the very top.
        $at = (Find-FrontmatterEnd $lines) + 1
        Add-Block $lines $at ([string[]] (@('### Log', '', $header, '') + $paragraphs))
    } else {
        $regionEnd = Find-NextHeading $levels $logIdx $lines.Count 3
        $today = -1
        for ($i = $logIdx + 1; $i -lt $regionEnd; $i++) {
            if ($levels[$i] -eq 4 -and $lines[$i].TrimEnd() -eq $header) { $today = $i }
        }

        if ($today -ge 0) {
            $end = Find-NextHeading $levels $today $regionEnd 5
            $body = ($lines.GetRange($today + 1, $end - $today - 1) -join "`n") -replace "`r", ''
            if ($body.Contains($addendumLf)) {
                Write-Verbose "Addendum already present under '$header'; no change."
                return
            }
            $at = (Find-LastNonBlank $lines $today $end) + 1
            Add-Block $lines $at $paragraphs
        } else {
            $lastDay = -1
            for ($i = $logIdx + 1; $i -lt $regionEnd; $i++) {
                if ($levels[$i] -eq 4 -and $lines[$i] -match $dayHeaderPattern) { $lastDay = $i }
            }
            $from = if ($lastDay -ge 0) { $lastDay } else { $logIdx }
            $end = Find-NextHeading $levels $from $regionEnd 5
            $at = (Find-LastNonBlank $lines $from $end) + 1
            Add-Block $lines $at ([string[]] (@($header, '') + $paragraphs))
        }
    }

    Set-ModifiedStamp $lines

    $out = ConvertTo-Newline (($lines -join "`n") + "`n") $nl
    if ($PSCmdlet.ShouldProcess($Path, "Add log entry under '$header'")) {
        [System.IO.File]::WriteAllText($Path, $out, [System.Text.UTF8Encoding]::new($hasBom))
        Get-Item -LiteralPath $Path
    }
}
