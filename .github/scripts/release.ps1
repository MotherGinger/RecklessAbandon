<#
.SYNOPSIS
Cuts a release: files the Unreleased changelog entries under the new version,
updates the changelog's compare links and the TOC versions, commits
"Bump to v<version>", and tags it.

.DESCRIPTION
Run by the Prepare release workflow (.github/workflows/prepare-release.yml), which
opens the release pull request. Running it locally only makes
the commit and tag, which is handy for checking the result; nothing is pushed.

.EXAMPLE
./.github/scripts/release.ps1 3.2.0

.EXAMPLE
./.github/scripts/release.ps1 3.2.0-beta.1
#>
param(
    [Parameter(Mandatory)]
    [string]$Version
)

$ErrorActionPreference = 'Stop'

function Invoke-Git {
    $output = & git @args
    if ($LASTEXITCODE -ne 0) {
        throw "git $($args -join ' ') failed"
    }
    $output
}

# Rewrites a text file, keeping its line endings and BOM (or lack of one)
function Update-TextFile([string]$Path, [scriptblock]$Transform) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $text = [IO.File]::ReadAllText($Path)
    $newline = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }

    $lines = & $Transform ($text -split "`r?`n")

    [IO.File]::WriteAllText($Path, ($lines -join $newline), [Text.UTF8Encoding]::new($hasBom))
}

$Version = $Version.TrimStart('v')
if ($Version -notmatch '^\d+\.\d+\.\d+(-(alpha|beta)\.\d+)?$') {
    throw "'$Version' is not a version like 3.2.0 or 3.2.0-beta.1"
}
$tag = "v$Version"

$root = Invoke-Git rev-parse --show-toplevel
Push-Location $root
try {
    if (Invoke-Git status --porcelain) {
        throw 'The working tree has uncommitted changes. Commit or stash them first.'
    }

    & git rev-parse --quiet --verify "refs/tags/$tag" *> $null
    if ($LASTEXITCODE -eq 0) {
        throw "Tag $tag already exists."
    }

    # Changelog: "- Unreleased" keeps its place and the entries under it move to "- v<version>".
    # Betas and alphas leave the entries under Unreleased so the full release still carries them.
    $prerelease = $Version -match '-(alpha|beta)\.'
    Update-TextFile (Join-Path $root 'CHANGELOG.txt') {
        param($lines)

        $start = [Array]::FindIndex([string[]]$lines, [Predicate[string]] { $args[0].TrimEnd() -eq '- Unreleased' })
        if ($start -lt 0) {
            throw "CHANGELOG.txt has no '- Unreleased' section."
        }

        $end = $start + 1
        while ($end -lt $lines.Count -and $lines[$end] -notmatch '^- ') {
            $end++
        }

        # PowerShell ranges count down when the end is below the start, so guard the empty case explicitly
        $entries = if ($end -gt $start + 1) { @($lines[($start + 1)..($end - 1)] | Where-Object { $_.Trim() }) } else { @() }
        if ($entries.Count -eq 0) {
            throw "The Unreleased section of CHANGELOG.txt is empty. Add the changes in $tag first."
        }

        if ($prerelease) {
            return $lines
        }

        # Compare links: "[unreleased]" now starts from the new tag, and the new version gets
        # a link from the tag "[unreleased]" started from (the last full release).
        $link = [Array]::FindIndex([string[]]$lines, [Predicate[string]] { $args[0] -match '^\[unreleased\]:' })
        if ($link -lt 0 -or $lines[$link].TrimEnd() -notmatch '^\[unreleased\]:\s*(?<base>\S+/compare/)(?<previous>\S+?)\.\.\.(?<head>\S+)$') {
            throw "CHANGELOG.txt has no '[unreleased]: <repo>/compare/<tag>...<branch>' link."
        }
        $base, $previous, $head = $Matches.base, $Matches.previous, $Matches.head
        $lines[$link] = "[unreleased]: $base$tag...$head"
        $lines = @($lines[0..$link]) + "[$Version]: $base$previous...$tag" + @($lines | Select-Object -Skip ($link + 1))

        @($lines[0..$start]) + '' + "- $tag" + @($lines[($start + 1)..($lines.Count - 1)])
    }

    # TOCs: every "## Version:" line
    $tocs = Get-ChildItem (Join-Path $root 'RecklessAbandon') -Filter '*.toc'
    foreach ($toc in $tocs) {
        Update-TextFile $toc.FullName {
            param($lines)
            $lines | ForEach-Object { if ($_ -match '^## Version:') { "## Version: $Version" } else { $_ } }
        }
    }

    $changed = @('CHANGELOG.txt') + @($tocs | ForEach-Object { $_.FullName })
    Invoke-Git add @changed | Out-Null
    Invoke-Git commit --quiet -m "Bump to $tag" | Out-Null
    Invoke-Git tag $tag | Out-Null
    Write-Host "Committed and tagged $tag."
} finally {
    Pop-Location
}
