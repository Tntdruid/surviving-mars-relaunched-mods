# Draws Images/Logo.png (512x512) for the Smarter Drones mod with System.Drawing.
# Paradox Mods crops the image to a wide banner (about the middle half), so drone and title sit in y 150-370.
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))

Add-Type -AssemblyName System.Drawing
$S = 512
$bmp = New-Object System.Drawing.Bitmap $S, $S
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

function C($a, $r, $gg, $b) { [System.Drawing.Color]::FromArgb($a, $r, $gg, $b) }

# sky: dusty Mars gradient
$rect = New-Object System.Drawing.Rectangle 0, 0, $S, $S
$sky = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 255 58 18 12), (C 255 214 104 58), 90
$g.FillRectangle($sky, $rect)

# sun glow
$glow = New-Object System.Drawing.Drawing2D.GraphicsPath
$glow.AddEllipse(300, 40, 180, 180)
$pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush $glow
$pgb.CenterColor = C 200 255 228 180
$pgb.SurroundColors = @((C 0 255 200 150))
$g.FillPath($pgb, $glow)
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 255 255 236 205)), 372, 112, 36, 36)

# ground and craters
$ground = New-Object System.Drawing.Drawing2D.GraphicsPath
$ground.AddBezier(0, 360, 140, 320, 360, 330, 512, 370)
$ground.AddLine(512, 370, 512, 512)
$ground.AddLine(512, 512, 0, 512)
$ground.CloseFigure()
$gb = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Rectangle 0, 320, $S, 192), (C 255 150 58 32), (C 255 82 28 18), 90
$g.FillPath($gb, $ground)
$crater = New-Object System.Drawing.SolidBrush (C 120 60 18 10)
$g.FillEllipse($crater, 60, 400, 90, 22)
$g.FillEllipse($crater, 380, 420, 70, 18)

# dotted optimal route between two depots
$pen = New-Object System.Drawing.Pen (C 255 120 230 255), 5
$pen.DashStyle = [System.Drawing.Drawing2D.DashStyle]::Dot
$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawBezier($pen, 92, 362, 150, 300, 330, 300, 420, 368)
$depot = New-Object System.Drawing.SolidBrush (C 255 230 230 235)
$g.FillRectangle($depot, 72, 348, 40, 24)
$g.FillRectangle($depot, 400, 356, 40, 24)
$cyan = New-Object System.Drawing.SolidBrush (C 255 120 230 255)
$g.FillRectangle($cyan, 72, 344, 40, 6)
$g.FillRectangle($cyan, 400, 352, 40, 6)

# the drone is drawn at its original coordinates, scaled to 0.7 and moved to the left half
$state = $g.Save()
$g.TranslateTransform(-46, 76)
$g.ScaleTransform(0.7, 0.7)

# drone shadow
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 90 40 10 5)), 196, 352, 120, 20)

# drone: body
$cx = 256; $cy = 230
$arm = New-Object System.Drawing.Pen (C 255 70 74 82), 10
$arm.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$arm.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($arm, $cx - 70, $cy - 10, $cx - 120, $cy - 40)
$g.DrawLine($arm, $cx + 70, $cy - 10, $cx + 120, $cy - 40)
$g.DrawLine($arm, $cx - 50, $cy + 40, $cx - 80, $cy + 90)
$g.DrawLine($arm, $cx + 50, $cy + 40, $cx + 80, $cy + 90)
# rotors
$rotor = New-Object System.Drawing.SolidBrush (C 150 220 230 240)
foreach ($p in @(@(($cx - 120), ($cy - 40)), @(($cx + 120), ($cy - 40)))) {
	$g.FillEllipse($rotor, $p[0] - 46, $p[1] - 10, 92, 20)
	$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 255 70 74 82)), $p[0] - 8, $p[1] - 8, 16, 16)
}
# feet
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 255 70 74 82)), $cx - 92, $cy + 84, 24, 12)
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 255 70 74 82)), $cx + 68, $cy + 84, 24, 12)

$body = New-Object System.Drawing.Drawing2D.GraphicsPath
$body.AddEllipse($cx - 80, $cy - 55, 160, 110)
$bb = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Rectangle ($cx - 80), ($cy - 55), 160, 110), (C 255 250 250 252), (C 255 160 166 176), 90
$g.FillPath($bb, $body)
$g.DrawPath((New-Object System.Drawing.Pen (C 255 60 64 72), 4), $body)
# yellow stripe
$g.FillRectangle((New-Object System.Drawing.SolidBrush (C 255 245 190 40)), $cx - 74, $cy + 14, 148, 12)
# visor with glowing eye
$g.FillEllipse((New-Object System.Drawing.SolidBrush (C 255 28 34 44)), $cx - 46, $cy - 34, 92, 44)
$eye = New-Object System.Drawing.Drawing2D.GraphicsPath
$eye.AddEllipse($cx - 30, $cy - 26, 60, 28)
$eb = New-Object System.Drawing.Drawing2D.PathGradientBrush $eye
$eb.CenterColor = C 255 220 255 255
$eb.SurroundColors = @((C 255 40 190 240))
$g.FillPath($eb, $eye)

# "smart" spark above the drone
$spark = New-Object System.Drawing.Pen (C 255 120 230 255), 6
$spark.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$spark.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$g.DrawLine($spark, $cx, $cy - 70, $cx, $cy - 100)
$g.DrawLine($spark, $cx - 34, $cy - 62, $cx - 50, $cy - 86)
$g.DrawLine($spark, $cx + 34, $cy - 62, $cx + 50, $cy - 86)

$g.Restore($state)

# title: two lines on the right, sized to fit
$fmt = New-Object System.Drawing.StringFormat
$fmt.Alignment = [System.Drawing.StringAlignment]::Center
$shadow = New-Object System.Drawing.SolidBrush (C 160 30 8 4)
$white = New-Object System.Drawing.SolidBrush (C 255 255 248 240)
$boxX = 262; $boxW = 236
$size = 64
do {
	$font = New-Object System.Drawing.Font "Segoe UI Black", $size, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
	$w = [Math]::Max($g.MeasureString("SMARTER", $font).Width, $g.MeasureString("DRONES", $font).Width)
	$size -= 2
} while ($w -gt $boxW -and $size -gt 20)
$lineH = $font.Height * 0.92
$top = 252 - $lineH
foreach ($i in 0, 1) {
	$word = @("SMARTER", "DRONES")[$i]
	$y = $top + $i * $lineH
	$h = $lineH + 10
	$sx = $boxX + 3; $sy = $y + 3
	$g.DrawString($word, $font, $shadow, (New-Object System.Drawing.RectangleF $sx, $sy, $boxW, $h), $fmt)
	$g.DrawString($word, $font, $white, (New-Object System.Drawing.RectangleF $boxX, $y, $boxW, $h), $fmt)
}

$dir = Split-Path $Out
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Write-Output "saved $Out"
