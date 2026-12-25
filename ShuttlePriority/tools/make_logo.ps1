# Draws Images/Logo.png (512x512) with System.Drawing. Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gg, $b) }
function P($x, $y) { New-Object System.Drawing.PointF ([single]$x), ([single]$y) }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 40 28 76), 90), $rect)
$green = C 40 220 160
# a processor chip
$pen = New-Object System.Drawing.Pen (C 90 180 240), 5
for ($i = 0; $i -lt 4; $i++) {
	$p = 206 + $i * 22
	$g.DrawLine($pen, 86, $p, 214, $p)
	$x = 117 + $i * 22
	$g.DrawLine($pen, $x, 175, $x, 303)
}
$g.FillRectangle((New-Object System.Drawing.SolidBrush (C 14 50 86)), 102, 191, 96, 96)
$g.DrawRectangle($pen, 102, 191, 96, 96)
$green_pen = New-Object System.Drawing.Pen $green, 6
$g.DrawRectangle($green_pen, 130, 219, 40, 40)
# an arrow to a shuttle
$arrow = New-Object System.Drawing.Pen $green, 9
$arrow.EndCap = "ArrowAnchor"
$arrow.CustomEndCap = New-Object System.Drawing.Drawing2D.AdjustableArrowCap 3, 3
$g.DrawLine($arrow, 226, 239, 286, 239)
$white = New-Object System.Drawing.SolidBrush (C 245 245 250)
$orange = New-Object System.Drawing.SolidBrush (C 240 150 60)
$g.FillPolygon($orange, [System.Drawing.PointF[]]@((P 338 262), (P 326 290), (P 352 270)))
$g.FillPolygon($white, [System.Drawing.PointF[]]@((P 428 180), (P 408 236), (P 424 280), (P 384 262), (P 356 278), (P 336 258), (P 352 230), (P 312 212), (P 358 208)))
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 90 180 240)), 388, 202, 18, 18)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$title = New-Object System.Drawing.Font "Segoe UI", 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("SHUTTLE PRIORITY", $title, $white, 256, 342, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
