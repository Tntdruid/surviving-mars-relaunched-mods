# Draws Images/Logo.png (512x512) for the Mod Options Button mod with System.Drawing.
# Paradox Mods crops the image to a wide banner (about the middle half), so gear and title sit in y 150-370.
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))

Add-Type -AssemblyName System.Drawing
$S = 512
$bmp = New-Object System.Drawing.Bitmap $S, $S
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

function C($a, $r, $gg, $b) { [System.Drawing.Color]::FromArgb($a, $r, $gg, $b) }

# background: dusty Mars gradient
$rect = New-Object System.Drawing.Rectangle 0, 0, $S, $S
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 255 40 14 12), (C 255 170 72 40), 90
$g.FillRectangle($bg, $rect)

# menu panel
$panel = New-Object System.Drawing.SolidBrush (C 210 18 22 30)
$g.FillRectangle($panel, 60, 150, 392, 220)
$line = New-Object System.Drawing.Pen (C 255 120 230 255), 3
$g.DrawRectangle($line, 60, 150, 392, 220)

# gear
$cx = 150; $cy = 260; $r = 62
$gear = New-Object System.Drawing.SolidBrush (C 255 235 235 240)
for ($i = 0; $i -lt 8; $i++) {
	$a = $i * [Math]::PI / 4
	$state = $g.Save()
	$g.TranslateTransform($cx, $cy)
	$g.RotateTransform([single]($a * 180 / [Math]::PI))
	$g.FillRectangle($gear, -13, -($r + 16), 26, 30)
	$g.Restore($state)
}
$g.FillEllipse($gear, $cx - $r, $cy - $r, 2 * $r, 2 * $r)
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 255 18 22 30)), $cx - 24, $cy - 24, 48, 48)

# text
$font = New-Object System.Drawing.Font "Segoe UI", 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$white = New-Object System.Drawing.SolidBrush (C 255 255 255 255)
$cyan = New-Object System.Drawing.SolidBrush (C 255 120 230 255)
$g.DrawString("MOD", $font, $cyan, 240, 200)
$g.DrawString("OPTIONS", $font, $white, 240, 245)
$small = New-Object System.Drawing.Font "Segoe UI", 20, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("one click away", $small, $white, 243, 295)

New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
