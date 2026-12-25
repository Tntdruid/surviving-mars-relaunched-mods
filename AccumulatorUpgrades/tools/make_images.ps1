# Draws Images/Logo.png (512x512) for the Accumulator Upgrades mod with System.Drawing:
# a charged battery with a lightning bolt, sending power wirelessly to both sides over a Mars sky.
param([string]$Dir = (Join-Path $PSScriptRoot "..\Images"))

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $Dir | Out-Null

function C($a, $r, $g, $b) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }
function Brush($color) { New-Object System.Drawing.SolidBrush $color }
function RoundRect([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
	$p = New-Object System.Drawing.Drawing2D.GraphicsPath
	$d = 2 * $r
	$p.AddArc($x, $y, $d, $d, 180, 90)
	$p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
	$p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
	$p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
	$p.CloseFigure()
	return , $p
}

$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

# sky and ground; the gradient starts outside the image, or its first line repeats at the edge
$rect = New-Object System.Drawing.Rectangle -1, -1, 514, 514
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 255 24 22 52), (C 255 150 62 34), 90
$g.FillRectangle($bg, 0, 0, 512, 512)
$g.FillRectangle((Brush (C 255 90 40 25)), 0, 412, 512, 100)

# wireless arcs to both sides, fading outwards
foreach ($i in 0..2) {
	$r = 136 + $i * 46
	$pen = New-Object System.Drawing.Pen (C (255 - $i * 65) 90 215 255), 20
	$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
	$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
	$g.DrawArc($pen, 256 - $r, 262 - $r, 2 * $r, 2 * $r, -32, 64)
	$g.DrawArc($pen, 256 - $r, 262 - $r, 2 * $r, 2 * $r, 148, 64)
}

# battery: terminal, casing, charge
$white = Brush (C 255 240 240 240)
$g.FillPath($white, (RoundRect 222 84 68 44 12))
$g.FillPath($white, (RoundRect 166 112 180 318 30))
$g.FillPath((Brush (C 255 34 32 60)), (RoundRect 184 130 144 282 18))
$g.FillPath((Brush (C 255 74 190 96)), (RoundRect 194 192 124 210 12))

# lightning bolt
$bolt = [System.Drawing.PointF[]]@(
	(New-Object System.Drawing.PointF 276, 158), (New-Object System.Drawing.PointF 206, 286),
	(New-Object System.Drawing.PointF 250, 286), (New-Object System.Drawing.PointF 234, 384),
	(New-Object System.Drawing.PointF 306, 252), (New-Object System.Drawing.PointF 262, 252))
$outline = New-Object System.Drawing.Pen (C 255 34 32 60), 14
$outline.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
$g.DrawPolygon($outline, $bolt)
$g.FillPolygon((Brush (C 255 255 212 64)), $bolt)

$bmp.Save((Join-Path $Dir "Logo.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
