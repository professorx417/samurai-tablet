<#
.SYNOPSIS
  Take Samurai Tablet out of the game: remove its links ("modlink off samurai-tablet").

.DESCRIPTION
  Removes the junctions and hardlinks that deploy.ps1 made. Only the links go;
  the files in this repository are never touched. A single file that something
  else rewrote in the game folder is left in place with a warning (modlink's own
  rule; use -Force to remove it anyway).

.PARAMETER Force
  Also remove single files that no longer match what was linked.

.EXAMPLE
  .\undeploy.ps1
#>
param([switch]$Force)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'tools\common.ps1')

if ($Force) {
    & $Modlink off $ModName -Force
    if ($LASTEXITCODE -ne 0) { throw "modlink off $ModName -Force failed (exit code $LASTEXITCODE)." }
} else {
    Invoke-Modlink 'off'
}
Write-Host 'Scripts recompile without Samurai Tablet at the next game start.' -ForegroundColor Green
