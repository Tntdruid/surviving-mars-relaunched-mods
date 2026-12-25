# Draws Images/Logo.png (512x512) for the Call Commander mod with System.Drawing: a rover, radio waves and rubble.
# Paradox Mods crops to about the middle half, so everything important sits in y 130-380.
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))

Add-Type -AssemblyName System.Drawing
function C($r, $g, $b) { [System.Drawing.Color]::FromArgb(255, $r, $g, $b) }
function B($r, $g, $b) { New-Object System.Drawing.SolidBrush (C $r $g $b) }

$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 28 20 38), (C 110 52 34), 90), $rect)
$g.FillRectangle((B 70 36 28), 0, 372, 512, 140)

# rover
$g.FillRectangle((B 225 228 232), 60, 270, 190, 62)
$g.FillPolygon((B 240 150 50), [System.Drawing.Point[]]@((New-Object System.Drawing.Point 160, 270), (New-Object System.Drawing.Point 180, 225), (New-Object System.Drawing.Point 236, 225), (New-Object System.Drawing.Point 250, 270)))
foreach ($x in 62, 130, 198) { $g.FillEllipse((B 35 35 42), $x, 318, 56, 56); $g.FillEllipse((B 150 155 165), ($x + 18), 336, 20, 20) }

# antenna and radio waves
$pen = New-Object System.Drawing.Pen (C 225 228 232), 8
$g.DrawLine($pen, 95, 270, 95, 190)
$g.FillEllipse((B 240 150 50), 83, 172, 24, 24)
foreach ($r in 40, 68, 96) { $g.DrawArc((New-Object System.Drawing.Pen (C 90 200 240), 9), (95 - $r), (184 - $r), (2 * $r), (2 * $r), -55, 80) }

# rubble
foreach ($s in @(@(300, 290, 95, 84), @(385, 270, 110, 104), @(345, 215, 90, 82), @(415, 180, 90, 95), @(330, 335, 60, 40))) {
	$x, $y, $w, $h = $s
	$p = [System.Drawing.Point[]]@((New-Object System.Drawing.Point ([int]($x + $w * 0.2)), $y), (New-Object System.Drawing.Point ([int]($x + $w * 0.75)), ([int]($y + $h * 0.08))),
		(New-Object System.Drawing.Point ($x + $w), ([int]($y + $h * 0.55))), (New-Object System.Drawing.Point ([int]($x + $w * 0.8)), ($y + $h)),
		(New-Object System.Drawing.Point ([int]($x + $w * 0.1)), ($y + $h)), (New-Object System.Drawing.Point $x, ([int]($y + $h * 0.45))))
	$g.FillPolygon((B 146 98 78), $p)
	$g.DrawPolygon((New-Object System.Drawing.Pen (C 80 48 40), 6), $p)
}
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
