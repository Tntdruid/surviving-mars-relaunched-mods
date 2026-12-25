# Draws Images/Logo.png (512x512) for the Smart Heaters mod with System.Drawing:
# heat waves rising from the ground over a dark red Mars sky, with a small power symbol.
param([string]$Dir = (Join-Path $PSScriptRoot "..\Images"))

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $Dir | Out-Null

function C($a, $r, $g, $b) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }

$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 255 40 20 40), (C 255 150 60 30), 90
$g.FillRectangle($bg, $rect)
$g.FillRectangle((New-Object System.Drawing.SolidBrush (C 255 90 40 25)), 0, 400, 512, 112)

# three wavy heat lines
foreach ($i in 0..2) {
	$x0 = 156 + $i * 100
	$pts = @()
	for ($y = 380; $y -ge 90; $y -= 6) {
		$x = $x0 + 22 * [math]::Sin(($y + $i * 40) / 34.0)
		$pts += New-Object System.Drawing.PointF ([single]$x), ([single]$y)
	}
	$pen = New-Object System.Drawing.Pen (C 255 255 (150 + $i * 30) 60), 26
	$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
	$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
	$g.DrawCurve($pen, [System.Drawing.PointF[]]$pts)
}

# power symbol, bottom right
$pen = New-Object System.Drawing.Pen (C 255 240 240 240), 14
$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawArc($pen, 392, 392, 80, 80, -60, 300)
$g.DrawLine($pen, 432, 380, 432, 430)

$bmp.Save((Join-Path $Dir "Logo.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
