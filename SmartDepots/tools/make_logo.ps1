# Draws Images/Logo.png (512x512) with System.Drawing. Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gg, $b) }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 40 28 76), 90), $rect)
$pen = New-Object System.Drawing.Pen (C 40 220 160), 5
$dim = New-Object System.Drawing.Pen (C 60 90 120), 3
$colors = @((C 240 150 60), (C 90 180 240), (C 120 210 110))
$counts = @(4, 2, 3)
for ($c = 0; $c -lt 3; $c++) {
	$x = 128 + $c * 90
	for ($r = 0; $r -lt 4; $r++) {
		$y = 268 - $r * 34
		if ($r -lt $counts[$c]) { $g.FillRectangle((New-Object System.Drawing.SolidBrush $colors[$c]), $x, $y, 76, 28) }
		else { $g.DrawRectangle($dim, $x, $y, 76, 28) }
	}
}
$g.DrawLine($pen, 104, 304, 408, 304)
$white = New-Object System.Drawing.SolidBrush (C 255 255 255)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$big = New-Object System.Drawing.Font "Segoe UI", 64, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("-", $big, $white, 66, 228, $fmt)
$g.DrawString("+", $big, $white, 446, 228, $fmt)
$title = New-Object System.Drawing.Font "Segoe UI", 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("SMART DEPOTS", $title, $white, 256, 342, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
