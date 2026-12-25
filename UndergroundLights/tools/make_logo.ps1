# Draws Images/Logo.png (512x512) for the Underground Lights mod with System.Drawing: a cave, a lit tripod and a rover.
# Paradox Mods crops to about the middle half, so everything important sits in y 130-380.
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))

Add-Type -AssemblyName System.Drawing
function C($r, $g, $b, $a = 255) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }
function B($r, $g, $b, $a = 255) { New-Object System.Drawing.SolidBrush (C $r $g $b $a) }
function P($x, $y) { New-Object System.Drawing.Point $x, $y }

$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear((C 16 13 24))

# glow around the lamp
foreach ($r in 250, 215, 180, 145, 110, 75) { $g.FillEllipse((B 255 190 90 34), (345 - $r), (185 - $r), (2 * $r), (2 * $r)) }

# ground and stalactites
$g.FillRectangle((B 84 46 34), 0, 372, 512, 140)
foreach ($s in @(@(0, 90, 120), @(80, 60, 70), @(170, 80, 110), @(420, 92, 95))) {
	$g.FillPolygon((B 48 30 34), [System.Drawing.Point[]]@((P $s[0] 0), (P ($s[0] + $s[1]) 0), (P ([int]($s[0] + $s[1] / 2)) $s[2])))
}

# tripod with lamp
$leg = New-Object System.Drawing.Pen (C 205 210 218), 11
$g.DrawLine($leg, 345, 215, 285, 376); $g.DrawLine($leg, 345, 215, 405, 376); $g.DrawLine($leg, 345, 215, 345, 376)
$g.FillRectangle((B 60 62 72), 290, 142, 110, 78)
$g.FillRectangle((B 255 244 200), 302, 153, 86, 56)

# rover
$g.FillRectangle((B 225 228 232), 40, 282, 180, 54)
$g.FillPolygon((B 240 150 50), [System.Drawing.Point[]]@((P 140 282), (P 158 238), (P 208 238), (P 220 282)))
$arm = New-Object System.Drawing.Pen (C 240 150 50), 12
$g.DrawLine($arm, 70, 282, 100, 212); $g.DrawLine($arm, 100, 212, 160, 200)
foreach ($x in 42, 104, 166) { $g.FillEllipse((B 35 35 42), $x, 322, 54, 54); $g.FillEllipse((B 150 155 165), ($x + 17), 339, 20, 20) }

$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
