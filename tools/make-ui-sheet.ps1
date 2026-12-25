<#
.SYNOPSIS
  Draws SamuraiOS's own shape sheet: the frames of the design system as pixel art, at
  the tablet screen's own pixel size (1 sheet pixel = 1 screen pixel).

.DESCRIPTION
  The tablet screen's picture is exactly 512 x 288 pixels: one pixel = 7.5 x 7.5 layout
  units, edges on multiples of 7.5 from the screen's top-left corner (measured
  2026-11-30, docs\ui-overhaul\design-system.md). Lines thinner than a pixel, or between
  pixels, render unevenly; so every frame is drawn here pixel by pixel, and SamuraiOS
  shows it zoomed 7.5x on the pixel grid (SamuraiOSStyle.SheetPart).

  Each frame is two pieces, like the game's own shapes: <name>_bg (the whole inside,
  tinted with the fill colour) and <name>_fg (the outline only, tinted with the line
  colour). Both are white, shaped by alpha.

  Nine-slice: each piece's corners keep their size and the rest stretches. The fixed
  corner regions include one pixel of the inside beyond the line, so the stretched
  middle never blends the line into the fill.

  Writes:
    source\ui\shapes.png                              the sheet, to look at
  and, built into SamuraiOS.archive by tools\build-archive.ps1:
    source\archive\samuraios\ui\shapes.xbm.json       the same pixels as a game texture
    source\archive\samuraios\ui\shapes.inkatlas.json  piece names, places, corner sizes

  Rerun this after changing $Frames, then deploy.

.EXAMPLE
  .\tools\make-ui-sheet.ps1
#>
$ErrorActionPreference = 'Stop'
$RepoDir = Split-Path -Parent $PSScriptRoot
if (-not ('PxCanvas' -as [type])) { Add-Type -ReferencedAssemblies System.Drawing -Path (Join-Path $PSScriptRoot 'pixelart\Px.cs') }
Add-Type -AssemblyName System.Drawing

$TexturePath = 'samuraios\ui\shapes.xbm'
$PngOut   = Join-Path $RepoDir 'source\ui\shapes.png'
$XbmOut   = Join-Path $RepoDir 'source\archive\samuraios\ui\shapes.xbm.json'
$AtlasOut = Join-Path $RepoDir 'source\archive\samuraios\ui\shapes.inkatlas.json'

# The frames, in screen pixels (sizes approved 2026-11-30, docs\ui-overhaul\pixel-*.png).
#   line         outline thickness
#   br/tr/bl/tl  45-degree corner cuts (notches)
#   indL, indA   the left edge stepped in by indL pixels, from indA rows below the top to
#                indA rows above the bottom (the game's tooltip_side)
#   jogR, jogA, jogB  the right edge stepped in by jogR pixels between rows jogA and jogB
#                (the game's notification_bracket)
#   L/T/R/B      the fixed (non-stretching) margins: everything that is not a plain
#                straight edge, plus one pixel of the inside, so stretching never blends
#                the line into the fill. The piece is L + 2 + R wide (2 pixels stretch).
#   kinds        the pieces: bg (whole inside), fg (outline), accent (stripes in the cut
#                corner, the selected state)
$Frames = @(
  # Tile: anything picked from a grid (home apps, contacts, stations, vehicles).
  @{ name = 'tile'; line = 1; br = 16; L = 2; T = 2; R = 18; B = 18; kinds = 'bg', 'fg', 'accent' }
  # Button and Row: every pressable action; also the image well (button_fg, faint).
  @{ name = 'button'; line = 1; br = 4; L = 2; T = 2; R = 6; B = 6 }
  # Primary: the screen's main action. Thicker line, bigger notch.
  @{ name = 'primary'; line = 2; br = 6; L = 3; T = 3; R = 9; B = 9 }
  # Chip: a small tag or count in a plain box.
  @{ name = 'chip'; line = 1; L = 2; T = 2; R = 2; B = 2 }
  # Banner: a notification across the top; a jog in the right edge near the top.
  @{ name = 'banner'; line = 1; jogR = 2; jogA = 5; jogB = 9; L = 2; T = 12; R = 4; B = 2 }
  # Panel: a non-pressable container. Cut top right and bottom right, left edge stepped in.
  @{ name = 'panel'; line = 1; tr = 8; br = 4; indL = 2; indA = 12; L = 4; T = 13; R = 10; B = 13 }
)

$Gap = 2
$pieces = @()
$x = 0; $rowH = 0; $y = 0; $maxW = 0
foreach ($f in $Frames) {
  $w = $f.L + 2 + $f.R; $h = $f.T + 2 + $f.B
  $kinds = if ($f.kinds) { $f.kinds } else { @('bg', 'fg') }
  foreach ($kind in $kinds) {
    if ($x + $w -gt 128) { $x = 0; $y += $rowH + $Gap; $rowH = 0 }
    $pieces += [pscustomobject]@{ frame = $f; kind = $kind; name = "$($f.name)_$kind"; x = $x; y = $y; w = $w; h = $h }
    $x += $w + $Gap; $rowH = [math]::Max($rowH, $h); $maxW = [math]::Max($maxW, $x)
  }
}
$needH = $y + $rowH
function Pow2($n) { $p = 8; while ($p -lt $n) { $p *= 2 }; $p }
$texW = Pow2 $maxW; $texH = Pow2 $needH

# Transparent pixels are white too, so any blending at an edge stays white.
$cv = New-Object PxCanvas($texW, $texH, [System.Drawing.Color]::FromArgb(0, 255, 255, 255))
foreach ($p in $pieces) {
  $s = New-Object PxShape($p.x, $p.y, $p.w, $p.h)
  if ($p.frame.br) { $s.BR = $p.frame.br }
  if ($p.frame.tr) { $s.TR = $p.frame.tr }
  if ($p.frame.bl) { $s.BL = $p.frame.bl }
  if ($p.frame.tl) { $s.TL = $p.frame.tl }
  if ($p.frame.indL) { $s.IndL = $p.frame.indL; $s.IndA = $p.frame.indA; $s.IndB = $p.h - 1 - $p.frame.indA }
  if ($p.frame.jogR) { $s.JogR = $p.frame.jogR; $s.JogA = $p.frame.jogA; $s.JogB = $p.frame.jogB }
  if ($p.kind -eq 'accent') { $cv.CornerStripes($s, [System.Drawing.Color]::FromArgb(255, 255, 255, 255)) }
  else { $cv.Mask($s, $p.frame.line, $p.kind -eq 'fg') }
}

# Check: the two stretching rows and columns of every piece must be identical to their
# neighbours inside the fixed margins (otherwise the margins are too small and the
# stretch would smear a corner detail along the edge).
foreach ($p in $pieces) {
  for ($k = 0; $k -lt 2; $k++) {
    $cx = $p.x + $p.frame.L + $k; $cy = $p.y + $p.frame.T + $k
    for ($j = 0; $j -lt $p.h; $j++) {
      if ($cv.B.GetPixel($cx, $p.y + $j).A -ne $cv.B.GetPixel($p.x + $p.frame.L - 1, $p.y + $j).A) { throw "$($p.name): column $($p.frame.L + $k) differs from the fixed margin at row $j - widen L/R" }
    }
    for ($i = 0; $i -lt $p.w; $i++) {
      if ($cv.B.GetPixel($p.x + $i, $cy).A -ne $cv.B.GetPixel($p.x + $i, $p.y + $p.frame.T - 1).A) { throw "$($p.name): row $($p.frame.T + $k) differs from the fixed margin at column $i - widen T/B" }
    }
  }
}
New-Item -ItemType Directory -Force (Split-Path $PngOut) | Out-Null
$cv.B.Save($PngOut, [System.Drawing.Imaging.ImageFormat]::Png)

# ---- the atlas (WolvenKit JSON), laid out like the game's atlas_shapes_sync.inkatlas
function CName($v) { [ordered]@{ '$type' = 'CName'; '$storage' = 'string'; '$value' = $v } }
function Ref($path) {
  if ($path) { [ordered]@{ DepotPath = [ordered]@{ '$type' = 'ResourcePath'; '$storage' = 'string'; '$value' = $path }; Flags = 'Soft' } }
  else { [ordered]@{ DepotPath = [ordered]@{ '$type' = 'ResourcePath'; '$storage' = 'uint64'; '$value' = '0' }; Flags = 'Soft' } }
}
$parts = @(); $slices = @()
foreach ($p in $pieces) {
  $parts += [ordered]@{
    '$type' = 'inkTextureAtlasMapper'
    clippingRectInPixels = [ordered]@{ '$type' = 'Rect'; bottom = 0; left = 0; right = 0; top = 0 }
    clippingRectInUVCoords = [ordered]@{ '$type' = 'RectF'
      Bottom = ($p.y + $p.h) / $texH; Left = $p.x / $texW; Right = ($p.x + $p.w) / $texW; Top = $p.y / $texH }
    partName = CName $p.name
  }
  $slices += [ordered]@{
    '$type' = 'inkTextureAtlasSlice'
    nineSliceScaleRect = [ordered]@{ '$type' = 'RectF'; Bottom = $p.frame.B; Left = $p.frame.L; Right = $p.frame.R; Top = $p.frame.T }
    partName = CName $p.name
  }
}
# One texture for every screen resolution: the same slot three times (4K, 1080p, 720p).
$slot = [ordered]@{ '$type' = 'inkTextureSlot'; parts = $parts; slices = $slices; texture = (Ref $TexturePath) }
$atlas = [ordered]@{
  Header = [ordered]@{ WolvenKitVersion = '10.0.0-beta.1'; WKitJsonVersion = '0.0.9'; GameVersion = 2500
    ExportedDateTime = '2026-11-30T00:00:00Z'; DataType = 'CR2W'; ArchiveFileName = 'samuraios\ui\shapes.inkatlas' }
  Data = [ordered]@{ Version = 195; BuildVersion = 0
    RootChunk = [ordered]@{
      '$type' = 'inkTextureAtlas'
      activeTexture = 'StaticTexture'
      cookingPlatform = 'PLATFORM_PC'
      dynamicTexture = (Ref $null)
      dynamicTextureSlot = [ordered]@{ '$type' = 'inkDynamicTextureSlot'; parts = @(); texture = (Ref $null) }
      isSingleTextureMode = 1
      parts = $parts
      slices = $slices
      slots = [ordered]@{ Elements = @($slot, $slot, $slot) }
      texture = (Ref $TexturePath)
      textureResolution = 'UltraHD_3840_2160'
    }
    EmbeddedFiles = @()
  }
}
New-Item -ItemType Directory -Force (Split-Path $AtlasOut) | Out-Null
[System.IO.File]::WriteAllText($AtlasOut, ($atlas | ConvertTo-Json -Depth 30), (New-Object System.Text.UTF8Encoding($false)))

# ---- the texture (WolvenKit JSON), written here rather than imported, so its settings are
# exactly the game's own UI sheet's (atlas_shapes_sync.xbm): group TEXG_Generic_UI, gamma,
# one level (no smaller copies), not streamed; and uncompressed 8-bit RGBA, so every pixel
# stays exact. Rows are stored bottom row first, as WolvenKit's own import stores them.
# Transparent pixels are stored as 0 0 0 0, also as WolvenKit stores them.
$bytes = New-Object byte[] ($texW * $texH * 4)
for ($r = 0; $r -lt $texH; $r++) {
  $sy = $texH - 1 - $r
  for ($c = 0; $c -lt $texW; $c++) {
    $px = $cv.B.GetPixel($c, $sy)
    if ($px.A -eq 0) { continue }
    $o = ($r * $texW + $c) * 4
    $bytes[$o] = $px.R; $bytes[$o + 1] = $px.G; $bytes[$o + 2] = $px.B; $bytes[$o + 3] = $px.A
  }
}
$size = $bytes.Length
$texture = [ordered]@{
  Header = [ordered]@{ WolvenKitVersion = '10.0.0-beta.1'; WKitJsonVersion = '0.0.9'; GameVersion = 2500
    ExportedDateTime = '2026-11-30T00:00:00Z'; DataType = 'CR2W'; ArchiveFileName = $TexturePath }
  Data = [ordered]@{ Version = 195; BuildVersion = 0
    RootChunk = [ordered]@{
      '$type' = 'CBitmapTexture'
      cookingPlatform = 'PLATFORM_PC'
      depth = 1
      height = $texH
      histBiasAddCoef = [ordered]@{ '$type' = 'Vector3'; X = 0; Y = 0; Z = 0 }
      histBiasMulCoef = [ordered]@{ '$type' = 'Vector3'; X = 1; Y = 1; Z = 1 }
      renderResourceBlob = $null
      renderTextureResource = [ordered]@{
        '$type' = 'rendRenderTextureResource'
        renderResourceBlobPC = [ordered]@{
          HandleId = '0'
          Data = [ordered]@{
            '$type' = 'rendRenderTextureBlobPC'
            header = [ordered]@{
              '$type' = 'rendRenderTextureBlobHeader'
              flags = 1
              formatOverride = 'TEXFMT_NULL'
              histogramData = @()
              mipMapInfo = @([ordered]@{
                '$type' = 'rendRenderTextureBlobMipMapInfo'
                layout = [ordered]@{ '$type' = 'rendRenderTextureBlobMemoryLayout'; rowPitch = $texW * 4; slicePitch = $size }
                placement = [ordered]@{ '$type' = 'rendRenderTextureBlobPlacement'; offset = 0; size = $size }
              })
              sizeInfo = [ordered]@{ '$type' = 'rendRenderTextureBlobSizeInfo'; depth = 1; height = $texH; width = $texW }
              textureInfo = [ordered]@{ '$type' = 'rendRenderTextureBlobTextureInfo'; dataAlignment = 8; mipCount = 1
                sliceCount = 1; sliceSize = $size; textureDataSize = $size; type = 'TEXTYPE_2D' }
              version = 2
            }
            textureData = [ordered]@{ BufferId = '0'; Flags = 131072; Bytes = [Convert]::ToBase64String($bytes) }
          }
        }
      }
      setup = [ordered]@{
        '$type' = 'STextureGroupSetup'
        allowTextureDowngrade = 0
        alphaToCoverageThreshold = 0
        astcQuality = 'ASTC_None'
        compression = 'TCM_None'
        group = 'TEXG_Generic_UI'
        hasMipchain = 0
        isGamma = 1
        isStreamable = 0
        platformMipBiasConsole = 0
        platformMipBiasPC = 0
        rawFormat = 'TRF_TrueColor'
      }
      width = $texW
    }
    EmbeddedFiles = @()
  }
}
[System.IO.File]::WriteAllText($XbmOut, ($texture | ConvertTo-Json -Depth 30), (New-Object System.Text.UTF8Encoding($false)))

Write-Host ("== shape sheet: {0} x {1} px, {2} piece(s)" -f $texW, $texH, $pieces.Count) -ForegroundColor Green
foreach ($p in $pieces) { Write-Host ("   {0,-12} at {1},{2}  {3} x {4}  fixed L{5} T{6} R{7} B{8}" -f $p.name, $p.x, $p.y, $p.w, $p.h, $p.frame.L, $p.frame.T, $p.frame.R, $p.frame.B) }
