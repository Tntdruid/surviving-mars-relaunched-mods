# Test: turns every tools\steam_description.bbcode into metadata.lua's description (in a temporary copy) and lets the
# game's own code turn it back into Steam's format: the result must be the Steam text again. Needs lua and the game.
#   .\tools\test_description.ps1
param([string]$GameSource = "C:\Games\Steam\steamapps\common\Project Spark\ModTools\Src")
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot
$temp = Join-Path ([IO.Path]::GetTempPath()) ("smr-description-" + [guid]::NewGuid())
try {
	$mods = @(Get-ChildItem -LiteralPath $root -Directory | Where-Object {
		(Test-Path (Join-Path $_.FullName "metadata.lua")) -and (Test-Path (Join-Path $_.FullName "tools\steam_description.bbcode")) } |
		ForEach-Object { $_.Name })
	$null = New-Item -ItemType Directory (Join-Path $temp "tools")
	Copy-Item (Join-Path $PSScriptRoot "smr-mod.ps1") (Join-Path $temp "tools")
	foreach ($m in $mods) {
		$null = New-Item -ItemType Directory (Join-Path $temp "$m\tools")
		Copy-Item (Join-Path $root "$m\metadata.lua") (Join-Path $temp $m)
		Copy-Item (Join-Path $root "$m\tools\steam_description.bbcode") (Join-Path $temp "$m\tools")
	}
	# what the mods' own texts may not cover: nested and numbered lists, an item over two lines, quotes and backslashes
	$null = New-Item -ItemType Directory (Join-Path $temp "Sample\tools")
	$utf8 = New-Object System.Text.UTF8Encoding $false
	[IO.File]::WriteAllText((Join-Path $temp "Sample\metadata.lua"), "return PlaceObj('ModDef', {`n`t'short_description', ""keep"",`n`t'description', ""old \""text\"""",`n`t'id', ""Sample"",`n})", $utf8)
	[IO.File]::WriteAllText((Join-Path $temp "Sample\tools\steam_description.bbcode"), "[h1]Sample[/h1]`nA ""quote"", a \ and `$1.`nSecond line.`n`n[olist]`n[*]One`n[list]`n[*][b]Inner[/b] a`n[*]Inner b`n[/list]`n[*]Two`n[/olist]`nAfter [url=https://example.com/?id=1]a link[/url].`n", $utf8)
	$mods += "Sample"
	# Mod Editor writes a text with " in it in single quotes
	$null = New-Item -ItemType Directory (Join-Path $temp "Single\tools")
	[IO.File]::WriteAllText((Join-Path $temp "Single\metadata.lua"), "return PlaceObj('ModDef', {`n`t'description', 'It\'s ""old""',`n`t'id', ""Single"",`n})", $utf8)
	[IO.File]::WriteAllText((Join-Path $temp "Single\tools\steam_description.bbcode"), "It's ""old""", $utf8)
	$script = Join-Path $temp "tools\smr-mod.ps1"
	$same = & $script describe Single 6>&1 | Out-String
	if ($same -notmatch "up to date") { throw "the same text in single quotes counts as changed:`n$same" }
	[IO.File]::WriteAllText((Join-Path $temp "Single\tools\steam_description.bbcode"), "It's ""new""", $utf8)
	$mods += "Single"

	& $script describe $mods
	$again = & $script describe $mods 6>&1 | Out-String
	if ($again -match "written") { throw "a second run changed something:`n$again" }
	& lua (Join-Path $PSScriptRoot "test_description.lua") $GameSource $temp $mods
	if ($LASTEXITCODE -ne 0) { throw "test failed" }
} finally {
	if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
