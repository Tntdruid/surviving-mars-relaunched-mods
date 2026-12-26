# Draws Images/Logo.png (512x512) with System.Drawing: a paused factory and a full stock.
# Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gg, $b) }
function B($r, $gg, $b) { New-Object System.Drawing.SolidBrush (C $r $gg $b) }
function P($x, $y) { New-Object System.Drawing.Point $x, $y }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 40 28 76), 90), $rect)
# factory with a saw-tooth roof and a chimney
$wall = B 90 130 180
$g.FillRectangle((B 120 160 210), 92, 158, 26, 80)
$g.FillPolygon($wall, [System.Drawing.Point[]]@((P 80 304), (P 80 236), (P 136 200), (P 136 236), (P 192 200), (P 192 236), (P 248 200), (P 248 304)))
# pause sign on the wall
$white = B 255 255 255
$g.FillRectangle($white, 144, 246, 14, 44)
$g.FillRectangle($white, 170, 246, 14, 44)
# full stock
for ($c = 0; $c -lt 2; $c++) { for ($r = 0; $r -lt 4; $r++) { $g.FillRectangle((B 120 210 110), (286 + $c * 76), (270 - $r * 34), 68, 28) } }
$g.DrawLine((New-Object System.Drawing.Pen (C 240 150 60), 5), 274, 160, 442, 160)
$g.DrawLine((New-Object System.Drawing.Pen (C 40 220 160), 5), 64, 306, 448, 306)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$title = New-Object System.Drawing.Font "Segoe UI", 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("SMART FACTORIES", $title, $white, 256, 342, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
