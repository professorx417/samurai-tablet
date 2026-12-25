<#
.SYNOPSIS
  Development install: check Samurai Tablet (the tablet and SamuraiOS) and link it into the game (modlink).

.DESCRIPTION
  Run this before launching the game after any change.
  1. Refuses to run while Cyberpunk 2077 is open.
  2. Builds SamuraiTablet.archive (tools\build-archive.ps1).
  3. Safety check: lints our redscript with redscript-cli 0.5.32 (the same version
     the game compiles with), together with every script the game compiles, so
     calls into the game, the VR port and the tablet resolve as they will at
     startup. Problems in OTHER mods' files are ignored; any error in OUR files
     stops here and the links are left as they were.
  4. Links the entries of modlink.json into the game: "modlink on samurai-tablet"
     (junctions for folders, hardlinks for single files). Running it again is
     safe; it re-attaches a single file that a rebuild or git replaced.

  Once linked, every saved edit in the linked folders is what the game loads at
  its next start, checked or not; a redscript error disables ALL script mods.
  That is why this check still runs before every launch.

.PARAMETER DryRun
  Build and do the safety check, but do not link.

.EXAMPLE
  .\deploy.ps1 -DryRun
  .\deploy.ps1
#>
param([switch]$DryRun)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'tools\common.ps1')

Assert-GameClosed
foreach ($p in @($GameDir, $LintCli)) {
    if (-not (Test-Path -LiteralPath $p)) { throw "Not found: $p" }
}

# ---------------------------------------------------------------- 0. game assets
Write-Host '== Build SamuraiTablet.archive' -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'tools\build-archive.ps1')

# ---------------------------------------------------------------- 1. safety check
Write-Host '== Safety check (redscript 0.5.32 lint)' -ForegroundColor Cyan
$ownedScriptRoots = $OwnedRoots | Where-Object { $_ -like 'r6\scripts\*' }
$ownedNames = $ownedScriptRoots | ForEach-Object { Split-Path $_ -Leaf }

$lintArgs = @('lint')
# Everything the game compiles from r6\scripts, except our own folders (in the game
# they are junctions to this repository; the repository's copy is linted instead,
# so nothing is seen twice).
Get-ChildItem -LiteralPath (Join-Path $GameDir 'r6\scripts') |
    Where-Object { $ownedNames -notcontains $_.Name -and ($_.PSIsContainer -or $_.Extension -eq '.reds') } |
    ForEach-Object { $lintArgs += @('-s', $_.FullName) }
# Script folders that RED4ext plugins register (Codeware, ArchiveXL...).
$pluginDirs = @()
Get-ChildItem -LiteralPath (Join-Path $GameDir 'red4ext\plugins') -Recurse -Filter *.reds |
    ForEach-Object { $_.DirectoryName } | Sort-Object -Unique |
    ForEach-Object { $d = $_; if (-not ($pluginDirs | Where-Object { $d.StartsWith($_ + '\') })) { $pluginDirs += $d } }
$pluginDirs | ForEach-Object { $lintArgs += @('-s', $_) }
# Our own scripts, from the repository.
$ourPaths = @()
foreach ($root in $ownedScriptRoots) {
    $p = Join-Path $RepoDir $root
    if (Test-Path -LiteralPath $p) { $lintArgs += @('-s', $p); $ourPaths += $p }
}
$lintArgs += @('-b', (Join-Path $GameDir 'r6\cache\final.redscripts'))

# The checker writes its report to stderr; in Windows PowerShell that must not
# be treated as a script error, so relax error handling just for this call.
$ErrorActionPreference = 'Continue'
$lintOut = & $LintCli @lintArgs 2>&1 | ForEach-Object { "$_" }
$lintExit = $LASTEXITCODE
$ErrorActionPreference = 'Stop'

# Split the output into diagnostics; keep only those pointing into our files.
# (The leading comma keeps each diagnostic as its own list of lines; without it
#  PowerShell would flatten them all into one long list.)
$diags = @(); $cur = $null
foreach ($line in $lintOut) {
    if ($line -match '^(ERROR|WARN)\b') { if ($cur) { $diags += ,$cur }; $cur = @($line) }
    elseif ($cur) { $cur += $line }
}
if ($cur) { $diags += ,$cur }
$ours = @($diags | Where-Object {
    $first = $_[0]; ($ourPaths | Where-Object { $first.Contains($_) }).Count -gt 0
})
$ourErrors = @($ours | Where-Object { $_[0] -match '^ERROR' })
$ours | ForEach-Object { $_ -join "`n" | Write-Host -ForegroundColor Yellow; Write-Host '' }
Write-Host ("   {0} diagnostic(s) in other mods' files ignored" -f ($diags.Count - $ours.Count))

if ($ourErrors.Count -gt 0 -or $lintExit -ne 0) {
    if ($lintExit -ne 0 -and $ourErrors.Count -eq 0) {
        Write-Host 'The checker itself failed. Last lines of its output:' -ForegroundColor Red
        $lintOut | Select-Object -Last 20 | ForEach-Object { Write-Host "   $_" }
    }
    throw "Safety check failed ($($ourErrors.Count) error(s) in our files, checker exit code $lintExit). Links not changed - but if the mod is already linked, the game loads these files as they are: fix them before launching."
}
Write-Host '   OK' -ForegroundColor Green

# ---------------------------------------------------------------- 2. link
if ($DryRun) { Write-Host '== Dry run: links not changed.' -ForegroundColor Cyan; return }
Write-Host "== Link (modlink on $ModName)" -ForegroundColor Cyan
Invoke-Modlink 'on'
Write-Host '== Done. Scripts compile at the next game start.' -ForegroundColor Green
