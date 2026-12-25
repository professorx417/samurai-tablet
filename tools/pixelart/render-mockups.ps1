<#
  Renders the design mockups in docs\ui-overhaul (pixel-home-compare.png and
  pixel-components.png) at the tablet screen's real 512 x 288 pixels.
  .\tools\pixelart\render-mockups.ps1 -OutDir docs\ui-overhaul
#>
param([string]$OutDir)
$ErrorActionPreference = 'Stop'
if (-not ('PxCanvas' -as [type])) { Add-Type -ReferencedAssemblies System.Drawing -Path (Join-Path $PSScriptRoot 'Px.cs') }
Add-Type -AssemblyName System.Drawing

function C($r, $g, $b) { [System.Drawing.Color]::FromArgb(255, [int]($r * 255), [int]($g * 255), [int]($b * 255)) }
$none = [System.Drawing.Color]::FromArgb(0, 0, 0, 0)
$cyan = C 0.37 0.96 1.0
$red = C 1.0 0.38 0.33
$yellow = C 0.96 0.90 0.20
$green = C 0.30 0.86 0.46
$bgc = C 0.02 0.03 0.05
$barc = C 0.03 0.10 0.12
$tilec = C 0.06 0.20 0.23
$hoverc = C 0.09 0.36 0.41
$pressc = C 0.30 0.75 0.82
$dimc = C (0.37 * 0.45) (0.96 * 0.45) (1.0 * 0.45)
$faintc = C (0.37 * 0.30) (0.96 * 0.30) (1.0 * 0.30)
function Dark($c) { [System.Drawing.Color]::FromArgb(255, [int]($c.R * 0.25), [int]($c.G * 0.25), [int]($c.B * 0.25)) }
function Shp($x, $y, $w, $h) { New-Object PxShape($x, $y, $w, $h) }

$apps = 'PHONE', 'MESSAGES', 'RADIO', 'VEHICLES', 'TV', 'EMAIL'

# ---------------------------------------------------------------- home screens
function Bar($cv, $t) {
  $cv.Rect(0, 0, 512, 32, $barc)
  $cv.Rect(0, 32 - $t, 512, $t, $red)
  $cv.Text('SAMURAI-OS', 0, 0, 512, 30, 17, $red, 1, $false)
  $cv.Text('01:24', 400, 0, 104, 30, 15, $cyan, 2, $false)
}
function TileText($cv, $x, $y, $s, $name) {
  # icons are left out of the mock; the name sits where it does in game
  $cv.Text($name, $x, $y + [int]($s * 0.62), $s, [int]($s * 0.25), 11, $cyan, 1, $false)
}

# today, simulated in layout units: item 2x = a ~4-unit line, ~130-unit notch
$today = New-Object PxCanvas(512, 288, $bgc)
$today.SimShape(0, 0, 3840, 240, 0, 0, $barc, $barc)
$today.SimShape(0, 234, 3840, 6, 0, 99, $red, $red)
$today.Text('SAMURAI-OS', 0, 0, 512, 30, 17, $red, 1, $false)
$today.Text('01:24', 400, 0, 104, 30, 15, $cyan, 2, $false)
$tu = 740.75; $gu = 120.0; $gxu = 258.5; $gyu = 240 + 159.25
for ($i = 0; $i -lt 6; $i++) {
  $cx = $gxu + ($i % 4) * ($tu + $gu); $cy = $gyu + [math]::Floor($i / 4) * ($tu + $gu)
  $today.SimShape($cx, $cy, $tu, $tu, 130, 4, $cyan, $tilec)
  TileText $today ($cx / 7.5) ($cy / 7.5) ($tu / 7.5) $apps[$i]
}

function NewHome($t) {
  $cv = New-Object PxCanvas(512, 288, $bgc)
  Bar $cv $t
  for ($i = 0; $i -lt 6; $i++) {
    $x = 34 + ($i % 4) * 115; $y = 53 + [math]::Floor($i / 4) * 115
    $s = Shp $x $y 99 99; $s.BR = 16
    $cv.Shape($s, $t, $cyan, $tilec)
    TileText $cv $x $y 99 $apps[$i]
  }
  return $cv
}
$new1 = NewHome 1
$new2 = NewHome 2

$k = 2
$homeSheet = [PxCanvas]::Stack(@(
  $today.Scaled($k, 40, 'TODAY (simulated): game shapes, ~0.5 px lines, placed anywhere', $red),
  $new1.Scaled($k, 40, 'NEW: 1 px lines, every edge on the pixel grid', $red),
  $new2.Scaled($k, 40, 'NEW: 2 px lines, every edge on the pixel grid', $red)))
$homeSheet.Save((Join-Path $OutDir 'pixel-home-compare.png'), [System.Drawing.Imaging.ImageFormat]::Png)

# ---------------------------------------------------------------- components
$cv = New-Object PxCanvas(520, 296, $bgc)

# Row A: tiles 99 x 99
$y = 12
$names = 'normal: 1 px, notch 16', 'notch 12', '2 px line', 'selected', 'live'
for ($i = 0; $i -lt 5; $i++) {
  $x = 4 + $i * 103
  $s = Shp $x $y 99 99; $s.BR = 16; $t = 1; $line = $cyan
  if ($i -eq 1) { $s.BR = 12 }
  if ($i -eq 2) { $t = 2 }
  if ($i -eq 3) { $line = $yellow }
  $cv.Shape($s, $t, $line, $tilec)
  if ($i -eq 3) { $cv.CornerStripes($s, $yellow) }
  if ($i -eq 4) {
    $chip = Shp ($x + 6) ($y + 6) 26 12
    $cv.Shape($chip, 1, $yellow, $none)
    $cv.Text('LIVE', $x + 6, $y + 6, 26, 12, 10, $yellow, 1, $false)
    $cv.Rect($x + 8, $y + 99 - 7, 54, 2, $yellow)
  }
  $cv.Text('CH 05', $x, $y + 4, 93, 12, 10, $red, 2, $false)
  $cv.Text('RADIO', $x, $y + 60, 99, 24, 11, $cyan, 1, $false)
  $cv.Label($x, $y - 10, "TILE $($names[$i])")
}

# Row B: buttons, 1 px, notch 4
$y = 128
$bn = 'normal', 'hover', 'pressed', 'disabled'
for ($i = 0; $i -lt 4; $i++) {
  $x = 4 + $i * 92
  $s = Shp $x $y 84 20; $s.BR = 4
  $fill = $tilec; $text = $cyan
  if ($i -eq 1) { $fill = $hoverc }
  if ($i -eq 2) { $fill = $pressc; $text = $bgc }
  $cv.Shape($s, 1, $cyan, $fill)
  $cv.Text('MESSAGES', $x, $y, 84, 20, 12, $text, 1, $false)
  if ($i -eq 3) { $cv.Fade($x, $y, 84, 20, 0.35) }
  $cv.Label($x, $y - 10, "BUTTON $($bn[$i])")
}

# Row C: primary buttons, 2 px, notch 6
$y = 166
$pn = @(@('CALL', $cyan), @('ANSWER', $green), @('REJECT', $red), @('CALL', $cyan))
for ($i = 0; $i -lt 4; $i++) {
  $x = 4 + $i * 92
  $c = $pn[$i][1]
  $s = Shp $x $y 84 26; $s.BR = 6
  $cv.Shape($s, 2, $c, (Dark $c))
  $cv.Text($pn[$i][0], $x, $y, 84, 26, 16, $c, 1, $false)
  if ($i -eq 3) { $cv.Fade($x, $y, 84, 26, 0.35) }
  $cv.Label($x, $y - 10, $(if ($i -eq 3) { 'PRIMARY disabled' } else { 'PRIMARY: 2 px, notch 6' }))
}

# Row D: list row (cell + yellow edge strip) and chips
$y = 210
$s = Shp 4 $y 176 28; $s.BR = 4
$cv.Shape($s, 1, $cyan, $tilec)
$cv.Rect(4, $y, 2, 28 - 4, $yellow)
$w = Shp 9 ($y + 3) 22 22; $w.BR = 3
$cv.Shape($w, 1, $faintc, $none)
$cv.Text('JA', 9, $y + 3, 22, 22, 11, $cyan, 1, $false)
$cv.Text('Judy Alvarez  !', 36, $y + 1, 120, 14, 12, $cyan, 0, $false)
$cv.Text("Meet me at Lizzie's...", 36, $y + 14, 130, 12, 10, $dimc, 0, $false)
$cv.Text('2', 150, $y, 24, 28, 12, $red, 1, $false)
$cv.Label(4, $y - 10, 'ROW (with WELL), selected strip')

$cx = 190
foreach ($chip in @(@('2', $red, 12), @('! QUEST', $yellow, 38), @('CH 05', $red, 32), @('LIVE', $yellow, 26))) {
  $s = Shp $cx ($y + 2) $chip[2] 12
  $cv.Shape($s, 1, $chip[1], $none)
  $cv.Text($chip[0], $cx, $y + 2, $chip[2], 12, 10, $chip[1], 1, $false)
  $cx += $chip[2] + 6
}
$cv.Label(190, $y - 10, 'CHIPS: 1 px box')

# Row E: banner (notification bracket: a jog in the right edge)
$y = 258
$s = Shp 4 $y 360 22; $s.JogR = 2; $s.JogA = 5; $s.JogB = 9
$cv.Shape($s, 1, $yellow, $barc)
$cv.Text('RETURN TO CALL', 4, $y, 360, 22, 14, $yellow, 1, $false)
$cv.Label(4, $y - 10, 'BANNER: 1 px, jog on the right edge')

# Panel (tooltip_side) on the right, holding the other components
$px = 378; $py = 128
$s = Shp $px $py 138 164; $s.TR = 8; $s.BR = 4; $s.IndL = 2; $s.IndA = 24; $s.IndB = 164 - 26
$cv.Shape($s, 1, $red, $barc)
$cv.Text('SELECTED', $px, $py + 3, 138, 12, 10, $red, 1, $false)
$w = Shp ($px + 49) ($py + 18) 40 40; $w.BR = 4
$cv.Shape($w, 1, $faintc, $none)
$cv.Text('JA', $px + 49, $py + 18, 40, 40, 18, $cyan, 1, $false)
$cv.Text('Judy Alvarez', $px, $py + 62, 138, 16, 14, $cyan, 1, $false)
$cv.Text('! QUEST   2 UNREAD', $px, $py + 78, 138, 12, 10, $yellow, 1, $false)
$b = Shp ($px + 12) ($py + 98) 114 26; $b.BR = 6
$cv.Shape($b, 2, $cyan, (Dark $cyan))
$cv.Text('CALL', $px + 12, $py + 98, 114, 26, 16, $cyan, 1, $false)
$b = Shp ($px + 12) ($py + 132) 114 20; $b.BR = 4
$cv.Shape($b, 1, $cyan, $tilec)
$cv.Text('MESSAGES', $px + 12, $py + 132, 114, 20, 12, $cyan, 1, $false)
$cv.Label($px, $py - 10, 'PANEL: 1 px, notch 8')

$out = $cv.Scaled(3, 40, 'SAMURAIOS COMPONENTS at the tablet''s real 512 x 288 pixels (each block = 1 pixel)', $red)
$out.Save((Join-Path $OutDir 'pixel-components.png'), [System.Drawing.Imaging.ImageFormat]::Png)
'done'
