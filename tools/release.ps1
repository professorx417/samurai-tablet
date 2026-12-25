# Builds the release zip: dist\SamuraiTablet-<version>.zip, for Nexus and the GitHub release.
#
#   .\tools\release.ps1 -Version 1.2.0
#
# What goes in: exactly the paths in modlink.json (the same list deploy.ps1 links into the
# game), as COMMITTED in git, plus the freshly built SamuraiTablet.archive, the changelog, the
# licence files and the player's guide (docs\USER-GUIDE.md, as README.md), all in the CET
# folder: Vortex installs only what is under the game's folders, so a
# file at the zip's root would be left out. The zip's root is the game folder, so Vortex and a
# manual unzip both put every file where the game expects it.
#
# It refuses (and writes nothing) when:
#   * -Version differs from VERSION in init.lua (the version the mod logs in its first line) or
#     from the guide's title ("# Samurai Tablet <version>"), or CHANGELOG.md has no entry for it;
#   * a shipped path, source\archive or the guide has uncommitted changes: the zip would not
#     match git;
#   * a shipped script still has Email's TestMode (it must be removed before a release);
#   * a runtime file is tracked under a shipped path (settings.json, car_spots.json, tablet_alignment.json,
#     *.log, db.sqlite3, panel_tune.txt, browser-fit-status.json): those belong to the
#     player's game, never in the zip.
# Files git does not track (the runtime files the game writes into the linked folders) are
# never picked up, since the list comes from git.
#
# After writing the zip it reads it back (2026-12-14, as Immersive VR Healing's release does):
# every entry must match its source byte for byte (SHA-256), nothing may be missing or extra,
# and every entry must be under archive\, bin\, r6\ or red4ext\.

param([Parameter(Mandatory = $true)][string]$Version)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$CetDir = 'bin\x64\plugins\cyber_engine_tweaks\mods\SamuraiTablet'
$InitLua = "$CetDir\init.lua"
$Guide = 'docs\USER-GUIDE.md'
$ArchivePath = 'archive\pc\mod\SamuraiTablet.archive'   # built, not tracked
$Extras = [ordered]@{                                    # repository file -> path in the zip
    'docs\USER-GUIDE.md' = "$CetDir\README.md"
    'CHANGELOG.md' = "$CetDir\CHANGELOG.md"
    'LICENSE' = "$CetDir\LICENSE.txt"
    'LICENSE-CyberpunkVRPort.txt' = "$CetDir\licenses\CyberpunkVRPort-LICENSE.txt"
    # Built into the plugins (red4ext\plugins\SamuraiTablet\*.dll)
    'source\audio-plugin\licenses\MinHook-LICENSE.txt' = "$CetDir\licenses\MinHook-LICENSE.txt"
    'source\audio-plugin\licenses\RED4ext.SDK-LICENSE.md' = "$CetDir\licenses\RED4ext.SDK-LICENSE.md"
}
$Forbidden = '^(settings\.json|car_spots\.json|tablet_alignment\.json|db\.sqlite3|panel_tune\.txt|browser-fit-status\.json|.*\.log)$'

Push-Location $RepoDir
try {
    $tracked = @($OwnedRoots | Where-Object { $_ -ne $ArchivePath })

    Write-Host '== Checks'
    $m = Select-String -LiteralPath $InitLua -Pattern "^local VERSION = '([^']+)'" | Select-Object -First 1
    if (-not $m) { throw "No VERSION line in $InitLua" }
    $modVersion = $m.Matches[0].Groups[1].Value
    if ($modVersion -ne $Version) { throw "-Version $Version differs from init.lua's VERSION '$modVersion'" }
    $title = Get-Content -LiteralPath $Guide -TotalCount 1
    if ($title -ne "# Samurai Tablet $Version") { throw "$Guide's title is '$title', expected '# Samurai Tablet $Version'" }

    $entry = '^## ' + [regex]::Escape($Version) + '( |$)'
    if (-not (Select-String -LiteralPath 'CHANGELOG.md' -Pattern $entry -Quiet)) { throw "CHANGELOG.md has no '## $Version' entry" }

    $dirty = @(git status --porcelain -- @($tracked + 'source\archive' + @($Extras.Keys)))
    if ($dirty.Count) { throw "Uncommitted changes in shipped paths; commit or stash them first:`n$($dirty -join "`n")" }

    $files = @(foreach ($root in $tracked) { git ls-files -- $root })
    if (-not $files.Count) { throw 'git lists no files under the shipped paths' }

    $bad = @($files | Where-Object { (Split-Path -Leaf $_) -match $Forbidden })
    if ($bad.Count) { throw "Runtime files are tracked under shipped paths:`n$($bad -join "`n")" }

    $test = @($files | Where-Object { $_ -like '*.reds' } | Where-Object { Select-String -LiteralPath $_ -Pattern 'TestMode\(' -Quiet })
    if ($test.Count) { throw "TestMode is still in: $($test -join ', ') (remove it before a release)" }
    foreach ($repoFile in $Extras.Keys) { if (-not (git ls-files -- $repoFile)) { throw "Not committed: $repoFile" } }
    Write-Host "   version $Version, $($files.Count) tracked file(s) + $($Extras.Count) extra(s), clean"

    Write-Host '== Archive'
    & (Join-Path $PSScriptRoot 'build-archive.ps1')
    if (-not (Test-Path -LiteralPath $ArchivePath)) { throw "not built: $ArchivePath" }

    # source (repository path) -> entry (path in the zip, "/" as the zip format expects;
    # Compress-Archive in PowerShell 5.1 writes "\")
    $plan = [ordered]@{}
    foreach ($f in $files) { $plan[$f] = $f -replace '\\', '/' }
    $plan[$ArchivePath] = $ArchivePath -replace '\\', '/'
    foreach ($repoFile in $Extras.Keys) { $plan[$repoFile] = $Extras[$repoFile] -replace '\\', '/' }

    Write-Host '== Zip'
    $dist = Join-Path $RepoDir 'dist'
    New-Item -ItemType Directory -Force $dist | Out-Null
    $zipPath = Join-Path $dist "SamuraiTablet-$Version.zip"
    if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

    # Tracked files go in as committed (the working copy equals HEAD: checked above).
    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
    try {
        foreach ($src in $plan.Keys) {
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $RepoDir $src), $plan[$src], 'Optimal') | Out-Null
            Write-Host "   $($plan[$src])"
        }
    } finally { $zip.Dispose() }

    Write-Host '== Verify'
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
        $entries = @{}
        foreach ($e in $zip.Entries) { $entries[$e.FullName] = $e }
        if ($entries.Count -ne $plan.Count) { throw "The zip has $($entries.Count) entries, expected $($plan.Count)" }
        foreach ($src in $plan.Keys) {
            $e = $entries[$plan[$src]]
            if (-not $e) { throw "Missing from the zip: $($plan[$src])" }
            $s = $e.Open()
            try { $inZip = [BitConverter]::ToString($sha.ComputeHash($s)) } finally { $s.Dispose() }
            $onDisk = [BitConverter]::ToString($sha.ComputeHash([System.IO.File]::ReadAllBytes((Join-Path $RepoDir $src))))
            if ($inZip -ne $onDisk) { throw "Differs from its source: $($plan[$src])" }
        }
        $stray = @($entries.Keys | Where-Object { $_ -notmatch '^(archive|bin|r6|red4ext)/' })
        if ($stray.Count) { throw "Entries outside archive/, bin/, r6/ and red4ext/: $($stray -join ', ')" }
    } finally { $zip.Dispose() }

    Write-Host ("== {0}: {1} file(s), {2:N0} bytes, every entry matches its source" -f $zipPath, $plan.Count, (Get-Item $zipPath).Length) -ForegroundColor Green
} finally { Pop-Location }
