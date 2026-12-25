# Shared settings and helpers for deploy.ps1, undeploy.ps1 and tools\build-archive.ps1.
# Dot-sourced by them; not meant to be run on its own.
#
# Since 2026-11-30 this repository lives in the modding workspace
# and reaches the game through modlink: junctions
# for folders, hardlinks for single files. Nothing is copied into the game any
# more, so there is no deploy manifest or zip backup either; git is the history.

$RepoDir   = Split-Path -Parent $PSScriptRoot
# Where this PC keeps things, from the workspace's workspace.json (beside this repository):
#   gameDir   the game folder
#   toolsDir  the modding tools (redscript-cli, WolvenKit CLI); if not set,
#             Documents\cyberpunk-modding-tools in the user's own profile
$Workspace = Get-Content -LiteralPath (Join-Path (Split-Path -Parent $RepoDir) 'workspace.json') -Raw | ConvertFrom-Json
$GameDir   = $Workspace.gameDir
$ToolsDir  = if ($Workspace.toolsDir) { $Workspace.toolsDir } else { Join-Path $env:USERPROFILE 'Documents\cyberpunk-modding-tools' }
$LintCli   = Join-Path $ToolsDir 'redscript-cli-0.5.32\redscript-cli.exe'
$WolvenKit = Join-Path $ToolsDir 'WolvenKit.Console-10.0.0-beta.1\WolvenKit.CLI.exe'
$Modlink   = Join-Path (Split-Path -Parent $RepoDir) 'modlink.cmd'   # the workspace's link tool
$ModName   = Split-Path -Leaf $RepoDir                               # 'samurai-tablet', modlink's name for this project

# What goes into the game: the "links" in modlink.json at the repository root,
# relative to both the repository and the game folder. That file is the only list.
# Layout for VR port 0.2.6 and later:
# - the Lua companion is an ordinary CET mod. Its folder must NOT be named CyberpunkVRPort_*:
#   the port moves such folders out of CET's mods folder at startup (0.2.6 INSTALL.txt).
# - the input bindings sit beside the port's own, in the folder the port merges into the
#   game's input configuration (its log: "N bindings from M file(s) merged").
$OwnedRoots = @((Get-Content -LiteralPath (Join-Path $RepoDir 'modlink.json') -Raw | ConvertFrom-Json).links)

function Assert-GameClosed {
    if (Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue) {
        throw 'Cyberpunk 2077 is running. Close the game first.'
    }
}

# Runs the workspace's modlink with the given command for this project; throws if it fails.
function Invoke-Modlink([string]$Command) {
    if (-not (Test-Path -LiteralPath $Modlink)) { throw "Not found: $Modlink (is the repository in the modding workspace?)" }
    & $Modlink $Command $ModName
    if ($LASTEXITCODE -ne 0) { throw "modlink $Command $ModName failed (exit code $LASTEXITCODE)." }
}
