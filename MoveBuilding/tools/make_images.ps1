# Draws Images/Move.png (button icon, 2 frames side by side: normal and hover, 64x64 each)
# and Images/Logo.png (512x512) for the Move Building mod with System.Drawing.
param([string]$Dir = (Join-Path $PSScriptRoot "..\Images"))

Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $Dir | Out-Null

function C($a, $r, $g, $b) { [System.Drawing.Color]::FromArgb($a, $r, $g, $b) }

# four-way move arrows centred at (cx, cy) with radius r
function Draw-MoveArrows($g, $cx, $cy, $r, $color) {
	$pen = New-Object System.Drawing.Pen $color, ([single]($r * 0.13))
	$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
	$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
	$g.DrawLine($pen, $cx - $r * 0.8, $cy, $cx + $r * 0.8, $cy)
	$g.DrawLine($pen, $cx, $cy - $r * 0.8, $cx, $cy + $r * 0.8)
	$brush = New-Object System.Drawing.SolidBrush $color
	$h = $r * 0.32
	foreach ($d in @(@(1, 0), @(-1, 0), @(0, 1), @(0, -1))) {
		$tx = $cx + $d[0] * $r; $ty = $cy + $d[1] * $r
		$bx = $cx + $d[0] * ($r - $h * 1.3); $by = $cy + $d[1] * ($r - $h * 1.3)
		$px = -$d[1] * $h; $py = $d[0] * $h
		$pts = [System.Drawing.PointF[]]@(
			(New-Object System.Drawing.PointF ([single]$tx), ([single]$ty)),
			(New-Object System.Drawing.PointF ([single]($bx + $px)), ([single]($by + $py))),
			(New-Object System.Drawing.PointF ([single]($bx - $px)), ([single]($by - $py))))
		$g.FillPolygon($brush, $pts)
	}
}

# icon
$bmp = New-Object System.Drawing.Bitmap 128, 64
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.Clear((C 0 0 0 0))
Draw-MoveArrows $g 32 32 17 (C 255 205 210 215)
Draw-MoveArrows $g 96 32 17 (C 255 255 255 255)
$bmp.Save((Join-Path $Dir "Move.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# logo: Mars gradient, a building silhouette, arrow to a dashed outline
$S = 512
$bmp = New-Object System.Drawing.Bitmap $S, $S
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$rect = New-Object System.Drawing.Rectangle 0, 0, $S, $S
$sky = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 255 58 18 12), (C 255 214 104 58), 90
$g.FillRectangle($sky, $rect)
$g.FillRectangle((New-Object System.Drawing.SolidBrush (C 255 120 48 28)), 0, 330, $S, 182)

# building (left)
$b = New-Object System.Drawing.SolidBrush (C 255 225 225 230)
$g.FillRectangle($b, 70, 240, 110, 90)
$g.FillPie($b, 70, 195, 110, 90, 180, 180)
$g.FillRectangle((New-Object System.Drawing.SolidBrush (C 255 90 160 210)), 105, 285, 40, 45)

# dashed outline (right)
$dash = New-Object System.Drawing.Pen (C 255 255 240 200), 6
$dash.DashStyle = [System.Drawing.Drawing2D.DashStyle]::Dash
$g.DrawLines($dash, [System.Drawing.Point[]]@((New-Object System.Drawing.Point 330, 240), (New-Object System.Drawing.Point 330, 330), (New-Object System.Drawing.Point 440, 330), (New-Object System.Drawing.Point 440, 240)))
$g.DrawArc($dash, 330, 195, 110, 90, 180, 180)

# arrow
$pen = New-Object System.Drawing.Pen (C 255 255 220 120), 14
$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::ArrowAnchor
$g.DrawLine($pen, 200, 270, 310, 270)

$font = New-Object System.Drawing.Font "Segoe UI", 38, ([System.Drawing.FontStyle]::Bold)
$fmt = New-Object System.Drawing.StringFormat
$fmt.Alignment = [System.Drawing.StringAlignment]::Center
$g.DrawString("Move Building", $font, (New-Object System.Drawing.SolidBrush (C 255 255 255 255)), (New-Object System.Drawing.RectangleF 0, 105, $S, 70), $fmt)
$bmp.Save((Join-Path $Dir "Logo.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
