# Draws Images/Logo.png (512x512) with System.Drawing: a plant under a dome, with O2 bubbles.
# Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b, $a = 255) { [System.Drawing.Color]::FromArgb($a, $r, $gg, $b) }
function B($r, $gg, $b, $a = 255) { New-Object System.Drawing.SolidBrush (C $r $gg $b $a) }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 120 52 40), 90), $rect)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$white = B 245 245 250
# the dome
$g.FillPie((B 90 180 240 50), 126, 150, 260, 300, 180, 180)
$g.DrawArc((New-Object System.Drawing.Pen (C 90 180 240), 6), 126, 150, 260, 300, 180, 180)
$g.FillRectangle((B 150 155 170), 112, 298, 288, 12)
# the plant
$g.DrawLine((New-Object System.Drawing.Pen (C 60 170 90), 8), 256, 298, 256, 220)
function Leaf($x, $y, $angle, $len) {
	$path = New-Object System.Drawing.Drawing2D.GraphicsPath
	$path.AddBezier(0, 0, [int]($len * 0.3), -34, [int]($len * 0.8), -24, $len, 0)
	$path.AddBezier($len, 0, [int]($len * 0.8), 24, [int]($len * 0.3), 34, 0, 0)
	$g.TranslateTransform($x, $y); $g.RotateTransform($angle)
	$g.FillPath((B 60 205 110), $path)
	$g.DrawLine((New-Object System.Drawing.Pen (C 30 130 70), 3), 6, 0, [int]($len * 0.85), 0)
	$g.ResetTransform()
}
Leaf 256 286 -25 76
Leaf 256 286 -155 76
Leaf 256 230 -90 62
# bubbles going out of the dome
function Bubble($x, $y, $r, $size) {
	$g.FillEllipse((B 40 140 220), $x - $r, $y - $r, 2 * $r, 2 * $r)
	$g.DrawEllipse((New-Object System.Drawing.Pen (C 190 230 255), 4), $x - $r, $y - $r, 2 * $r, 2 * $r)
	if ($size) {
		$font = New-Object System.Drawing.Font "Segoe UI", $size, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
		$g.DrawString("O$([char]0x2082)", $font, $white, $x, $y, $fmt)
	}
}
Bubble 398 196 32 30
Bubble 446 258 22 20
Bubble 114 196 32 30
Bubble 66 258 22 20
$title = New-Object System.Drawing.Font "Segoe UI", 38, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("PLANT OXYGEN", $title, $white, 256, 342, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
