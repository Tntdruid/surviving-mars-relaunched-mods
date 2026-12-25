# Draws Images/Logo.png (512x512) with System.Drawing. Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gg, $b) }
function B($c) { New-Object System.Drawing.SolidBrush $c }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 40 28 76), 90), $rect)
$white = B (C 245 245 250)
# three sliders: cost, deterioration, refund
$rows = @(@(190, 0.33, (C 90 180 240)), @(232, 0.12, (C 240 150 60)), @(274, 0.9, (C 40 220 160)))
foreach ($r in $rows) {
	$y = $r[0]; $x = 236 + 200 * $r[1]
	$back = New-Object System.Drawing.Pen (C 60 66 110), 10; $back.StartCap = "Round"; $back.EndCap = "Round"
	$g.DrawLine($back, 236, $y, 436, $y)
	$pen = New-Object System.Drawing.Pen $r[2], 10; $pen.StartCap = "Round"; $pen.EndCap = "Round"
	$g.DrawLine($pen, [single]236, [single]$y, [single]$x, [single]$y)
	$g.FillEllipse($white, [single]($x - 13), [single]($y - 13), 26, 26)
}
# a gear
$g.TranslateTransform(136, 232)
$blue = B (C 90 180 240)
for ($i = 0; $i -lt 8; $i++) { $g.FillRectangle($blue, -11, -62, 22, 30); $g.RotateTransform(45) }
$g.FillEllipse($blue, -46, -46, 92, 92)
$g.FillEllipse((B (C 18 18 54)), -21, -21, 42, 42)
$g.ResetTransform()
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$title = New-Object System.Drawing.Font "Segoe UI", 29, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("MAINTENANCE & SALVAGE", $title, $white, 256, 338, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
