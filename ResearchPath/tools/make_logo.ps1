# Draws Images/Logo.png (512x512) with System.Drawing. Paradox Mods crops to about the middle half (y 150-370).
param([string]$Out = (Join-Path $PSScriptRoot "..\Images\Logo.png"))
Add-Type -AssemblyName System.Drawing
$bmp = New-Object System.Drawing.Bitmap 512, 512
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "AntiAliasGridFit"
function C($r, $gg, $b) { [System.Drawing.Color]::FromArgb(255, $r, $gg, $b) }
$rect = New-Object System.Drawing.Rectangle 0, 0, 512, 512
$g.FillRectangle((New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, (C 6 12 38), (C 40 28 76), 90), $rect)
$green = C 40 220 160
$nodes = @(@(70, 300, 26), @(150, 210, 26), @(240, 300, 26), @(325, 210, 26), @(430, 250, 50))
$pen = New-Object System.Drawing.Pen $green, 6
for ($i = 1; $i -lt $nodes.Count; $i++) {
	$g.DrawLine($pen, [int]$nodes[$i - 1][0], [int]$nodes[$i - 1][1], [int]$nodes[$i][0], [int]$nodes[$i][1])
}
$font = New-Object System.Drawing.Font "Segoe UI", 28, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment = "Center"; $fmt.LineAlignment = "Center"
$white = New-Object System.Drawing.SolidBrush (C 255 255 255)
$n = 0
foreach ($node in $nodes) {
	$n++
	$pts = [System.Drawing.PointF[]](0..5 | ForEach-Object {
		$a = $_ * [Math]::PI / 3 + [Math]::PI / 6
		New-Object System.Drawing.PointF ([single]($node[0] + $node[2] * [Math]::Cos($a))), ([single]($node[1] + $node[2] * [Math]::Sin($a)))
	})
	$g.FillPolygon((New-Object System.Drawing.SolidBrush (C 14 50 66)), $pts)
	$g.DrawPolygon($pen, $pts)
	$g.DrawString("$n", $font, $white, [single]$node[0], [single]$node[1], $fmt)
}
$title = New-Object System.Drawing.Font "Segoe UI", 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("RESEARCH PATH", $title, $white, 256, 350, $fmt)
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
