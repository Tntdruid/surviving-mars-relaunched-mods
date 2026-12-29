# Draws Images/Logo.png (512x512) with System.Drawing. Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gg, $b) }
function P($x, $y) { New-Object System.Drawing.PointF ([single]$x), ([single]$y) }
function Hex($x, $y, $r) { [System.Drawing.PointF[]]@(0..5 | ForEach-Object { $a = [Math]::PI / 3 * $_; P ($x + $r * [Math]::Cos($a)) ($y + $r * [Math]::Sin($a)) }) }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 40 28 76), 90), $rect)
$green = C 40 220 160
$white = New-Object System.Drawing.SolidBrush (C 245 245 250)
# a row of buildings in hexes, the middle one found
foreach ($x in 126, 386) {
	$g.FillPolygon((New-Object System.Drawing.SolidBrush (C 14 34 66)), (Hex $x 226 58))
	$g.DrawPolygon((New-Object System.Drawing.Pen (C 60 100 150), 4), (Hex $x 226 58))
}
$dim = New-Object System.Drawing.SolidBrush (C 90 130 180)
$g.FillRectangle($dim, 108, 200, 16, 54); $g.FillRectangle($dim, 130, 218, 16, 36)
$g.FillPie($dim, 356, 214, 60, 60, 180, 180)
$g.FillPolygon((New-Object System.Drawing.SolidBrush (C 14 50 86)), (Hex 248 226 66))
$g.DrawPolygon((New-Object System.Drawing.Pen $green, 6), (Hex 248 226 66))
# a magnifying glass over it
$handle = New-Object System.Drawing.Pen (C 240 150 60), 16
$handle.StartCap = "Round"; $handle.EndCap = "Round"
$g.DrawLine($handle, 276, 254, 312, 290)
$g.DrawEllipse((New-Object System.Drawing.Pen (C 245 245 250), 9), 212, 190, 68, 68)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$title = New-Object System.Drawing.Font "Segoe UI", 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("BUILD MENU SEARCH", $title, $white, 256, 340, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
