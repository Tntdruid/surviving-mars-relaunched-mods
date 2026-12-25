# Draws Images/Logo.png (512x512) for the Minimap mod with System.Drawing.
# Paradox Mods crops the image to a wide banner (about the middle half), so map and title sit in y 150-370.
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))

Add-Type -AssemblyName System.Drawing
$S = 512
$bmp = New-Object System.Drawing.Bitmap $S, $S
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

function C($a, $r, $gg, $b) { [System.Drawing.Color]::FromArgb($a, $r, $gg, $b) }
function Brush($c) { New-Object System.Drawing.SolidBrush $c }

# background: dusty Mars gradient
$rect = New-Object System.Drawing.Rectangle 0, 0, $S, $S
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 255 40 14 12), (C 255 170 72 40), 90
$g.FillRectangle($bg, $rect)

# the map panel, as in the game
$mx = 60; $my = 150; $mw = 220; $mh = 220
$g.FillRectangle((Brush (C 220 12 14 22)), $mx, $my, $mw, $mh)
$g.FillRectangle((Brush (C 255 70 40 30)), $mx + 10, $my + 10, $mw - 20, $mh - 20)
$g.FillEllipse((Brush (C 255 110 190 255)), $mx + 50, $my + 60, 56, 56)
$g.FillEllipse((Brush (C 255 110 190 255)), $mx + 120, $my + 110, 40, 40)
$white = Brush (C 255 225 225 225)
foreach ($p in @(@(40, 140), @(60, 150), @(115, 70), @(170, 80), @(175, 160), @(95, 170))) {
	$g.FillRectangle($white, $mx + $p[0], $my + $p[1], 9, 9)
}
$orange = Brush (C 255 255 150 50)
foreach ($p in @(@(35, 40), @(150, 50), @(185, 120), @(70, 185), @(130, 180), @(30, 95))) {
	$g.FillRectangle($orange, $mx + $p[0], $my + $p[1], 5, 5)
}
$g.FillRectangle((Brush (C 255 255 230 60)), $mx + 160, $my + 30, 9, 9)
$g.FillRectangle((Brush (C 255 90 200 110)), $mx + 30, $my + 175, 8, 8)
$cam = New-Object System.Drawing.Pen (C 255 255 255 255), 3
$g.DrawPolygon($cam, [System.Drawing.Point[]]@(
	(New-Object System.Drawing.Point ($mx + 95), ($my + 120)), (New-Object System.Drawing.Point ($mx + 145), ($my + 120)),
	(New-Object System.Drawing.Point ($mx + 175), ($my + 60)), (New-Object System.Drawing.Point ($mx + 65), ($my + 60))))
$g.DrawRectangle((New-Object System.Drawing.Pen (C 255 120 230 255), 3), $mx, $my, $mw, $mh)

# title
$font = New-Object System.Drawing.Font "Segoe UI", 44, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$small = New-Object System.Drawing.Font "Segoe UI", 20, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("MINI", $font, (Brush (C 255 120 230 255)), 300, 200)
$g.DrawString("MAP", $font, (Brush (C 255 255 255 255)), 300, 250)
$g.DrawString("click to fly", $small, (Brush (C 255 255 255 255)), 303, 310)

New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
