# Surviving Mars: Relaunched - install and sync the mods in this folder.
#
#   .\tools\smr-mod.ps1 status                 overview of all mods (project, installed, Paradox copy, changelog)
#   .\tools\smr-mod.ps1 install MoveBuilding   copy the mod to %AppData%\Surviving Mars Relaunched\Mods\<folder>
#   .\tools\smr-mod.ps1 sync MoveBuilding      after an upload: copy metadata.lua/items.lua/Data back and date the changelog
#   .\tools\smr-mod.ps1 links                  update the "More mods by me" links in every tools\steam_description.bbcode
#   .\tools\smr-mod.ps1 describe MoveBuilding  write 'description' in metadata.lua from tools\steam_description.bbcode
#                                              (install does this too, so an upload sends the formatted text)
#
# -DryRun shows what would happen without changing anything. -Force installs even if the installed copy is newer.
# A mod is a subfolder with metadata.lua. Run it from the Terminal panel: the Claude app can't write to %AppData% itself.
# The script is ASCII on purpose: Windows PowerShell 5.1 reads scripts without BOM as ANSI.
param(
	[Parameter(Position = 0)][ValidateSet("status", "install", "sync", "links", "describe")][string]$Command = "status",
	[Parameter(Position = 1)][string[]]$Mod,
	[switch]$DryRun,
	[switch]$Force
)

$ErrorActionPreference = "Stop"
$Root = Split-Path $PSScriptRoot
$GameData = Join-Path $env:APPDATA "Surviving Mars Relaunched"
$ModsDir = Join-Path $GameData "Mods"
$PdxDir = Join-Path $GameData "PdxMods"
$Utf8 = New-Object System.Text.UTF8Encoding $false
$Dash = [string][char]0x2013
$NextHeading = "## Next (unreleased)"
$Excluded = @("tools", "CHANGELOG.md", "README.md")

function Read-Text($path) { [IO.File]::ReadAllText($path, $Utf8) }
function Write-Text($path, $text) { [IO.File]::WriteAllText($path, $text, $Utf8) }

function Read-Meta($dir) {
	$file = Join-Path $dir "metadata.lua"
	if (-not (Test-Path -LiteralPath $file)) { return $null }
	$t = Read-Text $file
	function M($pattern) { $m = [regex]::Match($t, $pattern); if ($m.Success) { $m.Groups[1].Value } else { $null } }
	$version = M "'version',\s*(\d+)"
	$major = M "'version_major',\s*(\d+)"
	$minor = M "'version_minor',\s*(\d+)"
	# Mod Editor writes a text with " in it in single quotes
	$changes = M "'last_changes',\s*(?:""((?:[^""\\]|\\.)*)""|'(?<1>(?:[^'\\]|\\.)*)')"
	[pscustomobject]@{
		Dir         = $dir
		Id          = M "'id',\s*""([^""]*)"""
		Title       = M "'title',\s*""([^""]*)"""
		Version     = if ($version) { [int]$version } else { 0 }
		Major       = if ($major) { [int]$major } else { 0 }
		Minor       = if ($minor) { [int]$minor } else { 0 }
		PdxId       = M "'pdx_id',\s*(\d+)"
		PdxVersion  = M "'pdx_version',\s*""([^""]*)"""
		LastChanges = if ($changes) { $changes -replace '\\n', ' ' -replace '\\(["''])', '$1' } else { "" }
	}
}

function Get-ProjectMods {
	Get-ChildItem -LiteralPath $Root -Directory | Where-Object { Test-Path (Join-Path $_.FullName "metadata.lua") } |
		ForEach-Object { $_.Name }
}

# installed folders with the same mod id, plus broken folders named after the title (no metadata.lua)
function Get-InstalledCopies($meta) {
	if (-not (Test-Path -LiteralPath $ModsDir)) { return @() }
	Get-ChildItem -LiteralPath $ModsDir -Directory | ForEach-Object {
		$m = Read-Meta $_.FullName
		if ($m -and $m.Id -eq $meta.Id) {
			$m
		} elseif (-not $m -and (($meta.Title -and $_.Name -like "$($meta.Title)*") -or $_.Name -eq (Split-Path $meta.Dir -Leaf))) {
			# e.g. left behind by Mod Manager's delete, which keeps empty Code/Images folders
			[pscustomobject]@{ Dir = $_.FullName; Id = $null; Version = 0; Broken = $true }
		}
	}
}

function Get-PdxCopies($meta) {
	if (-not $meta.PdxId -or -not (Test-Path -LiteralPath $PdxDir)) { return @() }
	Get-ChildItem -LiteralPath $PdxDir -Directory -Filter "pdx_$($meta.PdxId)_*"
}

# the game's own version string (Mod Manager shows "v1.00-003")
function Get-VersionName($meta) { "{0}.{1:00}-{2:000}" -f $meta.Major, $meta.Minor, $meta.Version }
# Mod Editor saves the mod (version + 1) right after an upload to store pdx_id/pdx_version, so the uploaded
# package is one version below the metadata that the upload leaves behind
function Get-UploadedName($meta) { "{0}.{1:00}-{2:000}" -f $meta.Major, $meta.Minor, [Math]::Max(0, $meta.Version - 1) }

function Get-ChangelogTop($dir) {
	$file = Join-Path $dir "CHANGELOG.md"
	if (-not (Test-Path -LiteralPath $file)) { return $null }
	$lines = (Read-Text $file) -split "`r?`n"
	$start = [array]::FindIndex($lines, [Predicate[string]] { param($l) $l -like "## *" })
	if ($start -lt 0) { return $null }
	$body = @()
	for ($i = $start + 1; $i -lt $lines.Count -and $lines[$i] -notlike "## *"; $i++) { $body += $lines[$i] }
	[pscustomobject]@{ Heading = $lines[$start]; Body = ($body -join " ") }
}

# rough comparison: the changelog's newest entry should contain the words of last_changes
function Test-ChangesMatch($meta, $top) {
	if (-not $top -or -not $meta.LastChanges) { return $true }
	$norm = { param($s) (($s -replace '[*`\-]', ' ' -replace '[^\w%]+', ' ').Trim().ToLower() -split ' +') }
	$body = & $norm $top.Body
	$missing = (& $norm $meta.LastChanges) | Where-Object { $body -notcontains $_ }
	return (@($missing).Count -le 2)
}

function Get-CodeHash($dir) {
	$code = Join-Path $dir "Code"
	if (-not (Test-Path -LiteralPath $code)) { return "" }
	(Get-ChildItem -LiteralPath $code -Recurse -File | Sort-Object Name | ForEach-Object {
		$_.Name + ":" + (Get-FileHash -LiteralPath $_.FullName -Algorithm MD5).Hash }) -join ";"
}

function Write-Warn($text) { Write-Host "  ! $text" -ForegroundColor Yellow }
function Write-Ok($text) { Write-Host "  $text" -ForegroundColor Green }

# The game loads saved mod options only for the ids in metadata.lua's 'default_options' (ModDef:LoadOptions; Mod Editor
# writes the list when it saves the mod). Without it every option is back at its default after a restart.
function Get-DefaultOptionsProblems($dir) {
	$items = Join-Path $dir "items.lua"
	$metaFile = Join-Path $dir "metadata.lua"
	if (-not (Test-Path -LiteralPath $items) -or -not (Test-Path -LiteralPath $metaFile)) { return @() }
	$options = [ordered]@{}
	$text = Read-Text $items
	foreach ($block in [regex]::Matches($text, "PlaceObj\('ModItemOption\w*',\s*\{(.*?)\n\t\}\)", "Singleline")) {
		$body = $block.Groups[1].Value
		$name = [regex]::Match($body, "'name',\s*""([^""]+)""").Groups[1].Value
		$value = [regex]::Match($body, "'DefaultValue',\s*([^,\r\n]+),").Groups[1].Value.Trim()
		if ($name) { $options[$name] = $value }
	}
	if ($options.Count -eq 0) { return @() }
	$meta = Read-Text $metaFile
	$list = [regex]::Match($meta, "'default_options',\s*\{(.*?)\}", "Singleline")
	if (-not $list.Success) { return @("metadata.lua has no 'default_options': saved mod options are not loaded after a restart") }
	$saved = @{}
	foreach ($m in [regex]::Matches($list.Groups[1].Value, "(\w+)\s*=\s*([^,\r\n]+),")) { $saved[$m.Groups[1].Value] = $m.Groups[2].Value.Trim() }
	$problems = @()
	foreach ($name in $options.Keys) {
		if (-not $saved.ContainsKey($name)) { $problems += "option $name is missing in metadata.lua's 'default_options': its saved value is not loaded" }
		elseif ($options[$name] -and $saved[$name] -ne $options[$name]) { $problems += "option $name defaults to $($options[$name]) in items.lua but $($saved[$name]) in 'default_options'" }
	}
	foreach ($name in $saved.Keys) { if (-not $options.Contains($name)) { $problems += "'default_options' has $name, which is not an option in items.lua" } }
	return $problems
}

# An upload from Mod Editor sends metadata.lua's 'description' to Steam and Paradox. It is written in the game's XText
# format, which the game turns into BBCode/HTML (CommonLua\Modding\ModDescription.lua). So the Steam text is the source.
# Test: .\tools\test_description.ps1
function ConvertTo-XText($bbcode) {
	$t = $bbcode -replace "`r`n", "`n"
	if ($t -match '</?[^\s=>][^>]*>') { throw "'$($Matches[0])' would be read as a tag by the game" }
	$t = $t -replace '\s*\[(/?o?list)\]\s*', "`n[`$1]`n" -replace '\s*\[\*\]\s*', "`n[*]"
	$t = $t -replace '\[/?hr\]', "`n`n" # no such thing in XText
	$out = New-Object System.Collections.Generic.List[string]
	$lists = New-Object System.Collections.Stack
	foreach ($line in $t -split "`n") {
		if ($line -match '^\[(o?list)\]$') {
			if ($lists.Count -eq 0) { $out.Add("") }
			$lists.Push(@{ Numbered = $Matches[1] -eq "olist"; Count = 0 })
		} elseif ($line -match '^\[/o?list\]$') {
			if ($lists.Count -eq 0) { throw "a list is closed but never opened" }
			$null = $lists.Pop()
			if ($lists.Count -eq 0) { $out.Add("") }
		} elseif ($lists.Count -eq 0) {
			$out.Add($line.Trim())
		} elseif ($line.StartsWith("[*]")) {
			$list = $lists.Peek()
			$list.Count++
			$marker = if ($list.Numbered) { "$($list.Count). " } else { "- " }
			$out.Add("  " * ($lists.Count - 1) + $marker + $line.Substring(3).Trim())
		} elseif ($line.Trim()) {
			$out[$out.Count - 1] += " " + $line.Trim() # an item over several lines
		}
	}
	if ($lists.Count -gt 0) { throw "a list is never closed" }
	$t = $out -join "`n"
	$t = $t -replace '\[h([1-4])\]', '<style ModManagerHeading$1>' -replace '\[b\]', '<style ModManagerDetailsBold>'
	$t = $t -replace '\[i\]', '<style ModManagerDetailsItalic>' -replace '\[/(h[1-4]|b|i)\]', '</style>'
	$t = $t -replace '\[url=([^\]\s]+)\]', '<h OpenUrl $1>' -replace '\[/url\]', '</h>'
	if ($t -match '\[/?(\*|[a-z][a-z0-9]*)(=[^\]]*)?\]') { throw "$($Matches[0]) has no counterpart in the game's format" }
	return ($t -replace "`n{3,}", "`n`n").Trim()
}

# returns whether metadata.lua's description differs from the Steam text; -Write also changes it
function Update-Description($name, [switch]$Write) {
	$dir = Join-Path $Root $name
	$source = Join-Path $dir "tools\steam_description.bbcode"
	if (-not (Test-Path -LiteralPath $source)) { Write-Warn "no tools\steam_description.bbcode: description left as it is"; return $false }
	try { $xtext = ConvertTo-XText (Read-Text $source) } catch { throw "$name\tools\steam_description.bbcode: $_" }
	if ($xtext.Length -gt 8000) { throw "$name\tools\steam_description.bbcode: $($xtext.Length) characters in the game's format, the limit is 8000" }
	$file = Join-Path $dir "metadata.lua"
	$text = Read-Text $file
	# Mod Editor writes a text with " in it in single quotes
	$old = [regex]::Match($text, "(?<='description',\s*)(?:""((?:[^""\\]|\\.)*)""|'(?<1>(?:[^'\\]|\\.)*)')")
	if (-not $old.Success) { throw "$name\metadata.lua has no 'description'" }
	$oldText = $old.Groups[1].Value
	if ($old.Value[0] -eq "'") { $oldText = $oldText.Replace("\'", "'").Replace('"', '\"') }
	$new = $xtext.Replace('\', '\\').Replace('"', '\"').Replace("`n", '\n')
	if ($new -ceq $oldText) { return $false }
	if ($Write) { Write-Text $file $text.Remove($old.Index, $old.Length).Insert($old.Index, """$new""") }
	return $true
}

function Invoke-Describe($name) {
	if (-not (Update-Description $name -Write:(-not $DryRun))) { Write-Host "  ${name}: description is up to date" }
	else { Write-Ok "${name}: description written from the Steam text$(if ($DryRun) { ' (dry run: not written)' })" }
}

function Resolve-Mods {
	if ($Mod) { return $Mod }
	if ($Command -eq "status") { return Get-ProjectMods }
	throw "Name the mod folder, e.g.: .\tools\smr-mod.ps1 $Command MoveBuilding"
}

function Show-Status($name) {
	$meta = Read-Meta (Join-Path $Root $name)
	if (-not $meta) { Write-Warn "$name has no metadata.lua"; return }
	$uploaded = if ($meta.PdxVersion) { ", last upload v$(Get-UploadedName $meta)" } else { ", not uploaded" }
	Write-Host "$name ($($meta.Id)), metadata version $(Get-VersionName $meta)$uploaded" -ForegroundColor Cyan
	$copies = @(Get-InstalledCopies $meta)
	if ($copies.Count -eq 0) { Write-Host "  not installed locally" }
	foreach ($c in $copies) {
		if ($c.Broken) { Write-Warn "broken folder without metadata.lua: $($c.Dir)"; continue }
		$state = if ($c.Version -gt $meta.Version) { "NEWER than project (uploaded? run sync)" }
			elseif ($c.Version -lt $meta.Version) { "older than project" }
			elseif ((Get-CodeHash $c.Dir) -ne (Get-CodeHash $meta.Dir)) { "same version, code differs (run install)" }
			else { "same as project" }
		Write-Host ("  installed {0}: version {1}, {2}" -f (Split-Path $c.Dir -Leaf), (Get-VersionName $c), $state)
	}
	if ($copies.Count -gt 1) { Write-Warn "several installed copies: keep only one" }
	foreach ($p in Get-PdxCopies $meta) {
		$pv = ($p.Name -split "_")[-1]
		if ($meta.PdxVersion -and $pv -ne $meta.PdxVersion) {
			Write-Warn "Paradox copy $($p.Name) is Paradox version $pv, the last upload is $($meta.PdxVersion): not downloaded yet (update or resubscribe in Mod Manager)"
		} else {
			Write-Host "  Paradox copy: $($p.Name) (disable or delete it in Mod Manager before testing or uploading)"
		}
	}
	$top = Get-ChangelogTop $meta.Dir
	if (-not $top) { Write-Host "  no CHANGELOG.md (sync creates one)" }
	else {
		Write-Host "  changelog: $($top.Heading)"
		if ($top.Heading -eq $NextHeading -and -not (Test-ChangesMatch $meta $top)) { Write-Warn "last_changes does not match the Next entry" }
	}
	foreach ($p in Get-DefaultOptionsProblems $meta.Dir) { Write-Warn $p }
	if (Update-Description $name) { Write-Host "  description differs from the Steam text: install updates it, the next upload sends it" }
}

function Invoke-Install($name) {
	$src = Join-Path $Root $name
	$meta = Read-Meta $src
	if (-not $meta) { throw "$name has no metadata.lua" }
	$copies = @(Get-InstalledCopies $meta)
	# the game may have made its own folder (named after the title, at an upload): keep using a single existing copy
	$dst = Join-Path $ModsDir $name
	$valid = @($copies | Where-Object { -not $_.Broken })
	if ($valid.Count -eq 1) { $dst = $valid[0].Dir }
	Write-Host "install $name -> $dst" -ForegroundColor Cyan

	$installed = $copies | Where-Object { $_.Dir -eq $dst }
	if ($installed -and $installed.Version -gt $meta.Version -and -not $Force) {
		throw "The installed copy is version $(Get-VersionName $installed), the project $(Get-VersionName $meta): it was uploaded. Run sync first (or -Force)."
	}
	foreach ($c in $copies | Where-Object { $_.Dir -ne $dst }) {
		if ($c.Broken) { Write-Warn "broken folder without metadata.lua: $($c.Dir)" }
		else { Write-Warn "other installed copy with the same id: $($c.Dir) (version $(Get-VersionName $c)); delete it" }
	}
	foreach ($p in Get-PdxCopies $meta) { Write-Warn "Paradox copy $($p.Name) exists: disable it in Mod Manager, or the game may load it instead" }

	$top = Get-ChangelogTop $src
	if ($top -and $top.Heading -eq $NextHeading -and -not (Test-ChangesMatch $meta $top)) {
		Write-Warn "last_changes does not match the Next entry in CHANGELOG.md"
		Write-Host "    last_changes: $($meta.LastChanges)"
	}
	foreach ($p in Get-DefaultOptionsProblems $src) { Write-Warn $p }
	Invoke-Describe $name

	if ($DryRun) { Write-Host "  (dry run: nothing copied)"; return }
	$null = robocopy $src $dst /E /XD $Excluded /XF $Excluded /NJH /NJS /NP /NFL /NDL
	if ($LASTEXITCODE -ge 8) { throw "robocopy failed with code $LASTEXITCODE" }
	if ((Get-CodeHash $src) -ne (Get-CodeHash $dst)) { throw "Code in $dst differs from the project after copying" }
	Write-Ok "installed; code md5 checked"

	$running = Get-Process -Name "Mars", "MarsDebug" -ErrorAction SilentlyContinue
	if ($running) { Write-Warn "the game is running: close and start it again to load the new Lua (loading a savegame is not enough)" }
	else { Write-Host "  start the game to test it" }
}

function Invoke-Sync($name) {
	$dst = Join-Path $Root $name
	$meta = Read-Meta $dst
	if (-not $meta) { throw "$name has no metadata.lua" }
	Write-Host "sync $name" -ForegroundColor Cyan

	$copies = @(Get-InstalledCopies $meta | Where-Object { -not $_.Broken } | Sort-Object Version -Descending)
	if ($copies.Count -eq 0) { throw "No installed copy of $($meta.Id) in $ModsDir" }
	$newest = $copies[0]
	if ($copies.Count -gt 1) { Write-Warn "several installed copies; using the newest: $($newest.Dir)" }
	if ($newest.Version -le $meta.Version -and $newest.PdxVersion -eq $meta.PdxVersion) {
		Write-Ok "nothing new: installed version $(Get-VersionName $newest) is the project's"
		return
	}
	if ((Get-CodeHash $newest.Dir) -ne (Get-CodeHash $dst)) {
		Write-Warn "the uploaded code differs from the project's Code folder: check which one is right"
	}

	$version = Get-UploadedName $newest
	Write-Host "  uploaded version $version (Paradox $($newest.PdxVersion)) from $($newest.Dir)"
	$changelog = Join-Path $dst "CHANGELOG.md"
	$date = Get-Date -Format "yyyy-MM-dd"
	$heading = "## $version $Dash $date"
	if (Test-Path -LiteralPath $changelog) {
		$text = Read-Text $changelog
		if ($text.Contains($NextHeading)) {
			$text = $text.Replace($NextHeading, $heading)
		} else {
			Write-Warn "no '$NextHeading' entry; adding one from last_changes"
			$entry = "$heading`n- $($newest.LastChanges)`n`n"
			$m = [regex]::Match($text, "(?m)^## ")
			$text = if ($m.Success) { $text.Insert($m.Index, $entry) } else { $text.TrimEnd() + "`n`n" + $entry }
		}
	} else {
		$title = if ($newest.Title) { $newest.Title } else { $name }
		$text = "# Changelog $Dash $title`n`nThe newest entry is copied to ``last_changes`` in ``metadata.lua`` before upload; Mod Editor raises ``version`` itself.`n`n$heading`n- $($newest.LastChanges)`n"
	}

	if ($DryRun) { Write-Host "  (dry run) would copy metadata.lua, items.lua, Data and set the changelog heading to: $heading"; return }
	foreach ($f in "metadata.lua", "items.lua") {
		$from = Join-Path $newest.Dir $f
		if (Test-Path -LiteralPath $from) { Copy-Item -LiteralPath $from -Destination (Join-Path $dst $f) -Force }
	}
	# Mod Editor may move items (e.g. techs) from items.lua to Data\<class>.lua and leave only references
	$data = Join-Path $newest.Dir "Data"
	if (Test-Path -LiteralPath $data) {
		$null = robocopy $data (Join-Path $dst "Data") /MIR /NJH /NJS /NP /NFL /NDL
		if ($LASTEXITCODE -ge 8) { throw "robocopy failed with code $LASTEXITCODE" }
	}
	Write-Text $changelog $text
	Write-Ok "copied metadata.lua, items.lua and Data (if any); CHANGELOG.md: $heading"
	Write-Host "  next change: add '$NextHeading' at the top of CHANGELOG.md and set last_changes"
}

# The Steam text of every mod links to the author's other mods. Only mods with a steam_id (uploaded) are linked; the line
# after the link is the first sentence of that mod's own Steam text.
function Invoke-Links {
	$heading = "[h3]More mods by me[/h3]"
	$texts = @(Get-ProjectMods | ForEach-Object {
		$dir = Join-Path $Root $_
		$file = Join-Path $dir "tools\steam_description.bbcode"
		if (-not (Test-Path -LiteralPath $file)) { Write-Warn "$_ has no tools\steam_description.bbcode"; return }
		$text = (Read-Text $file) -replace "`r`n", "`n"
		$intro = ($text -replace '^\s*\[h1\].*?\[/h1\]\s*', '' -split "`n")[0] -replace '\[[^\]]*\]', ''
		[pscustomobject]@{
			Name = $_; File = $file; Text = $text
			Title = (Read-Meta $dir).Title
			SteamId = [regex]::Match((Read-Text (Join-Path $dir "metadata.lua")), "'steam_id',\s*""(\d+)""").Groups[1].Value
			Intro = [regex]::Match($intro, '^.*?[.!?](?=\s|$)|^.*$').Value
		}
	})
	foreach ($t in $texts) {
		$links = @($texts | Where-Object { $_.SteamId -and $_.Name -ne $t.Name } | Sort-Object Title | ForEach-Object {
			"[*][url=https://steamcommunity.com/sharedfiles/filedetails/?id=$($_.SteamId)]$($_.Title)[/url]: $($_.Intro)" })
		$section = "$heading`n[list]`n" + ($links -join "`n") + "`n[/list]"
		# replace the section that is there, else add it before the closing line about feedback, else at the end
		$old = [regex]::Match($t.Text, [regex]::Escape($heading) + '\s*\[list\].*?\[/list\]', "Singleline")
		$closing = [regex]::Match($t.Text, '(?m)^.*Feedback and bug reports.*\s*\z')
		$new = if ($old.Success) { $t.Text.Remove($old.Index, $old.Length).Insert($old.Index, $section) }
			elseif ($closing.Success) { $t.Text.Insert($closing.Index, "$section`n`n") }
			else { $t.Text.TrimEnd() + "`n`n$section`n" }
		if ($new -ceq $t.Text) { Write-Host "  $($t.Name): links are up to date"; continue }
		if (-not $DryRun) { Write-Text $t.File $new }
		Write-Ok "$($t.Name): $($links.Count) links$(if ($DryRun) { ' (dry run: not written)' }); the next install + upload sends it (or paste it on Steam)"
	}
}

if ($Command -eq "links") { Invoke-Links; return }
foreach ($name in Resolve-Mods) {
	switch ($Command) {
		"status" { Show-Status $name }
		"install" { Invoke-Install $name }
		"sync" { Invoke-Sync $name }
		"describe" { Invoke-Describe $name }
	}
}
# a first upload gives the mod its steam_id: link to it from the other mods' Steam texts
if ($Command -eq "sync") { Write-Host "links in the Steam texts" -ForegroundColor Cyan; Invoke-Links }
