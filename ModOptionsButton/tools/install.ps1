# Copies the mod to %AppData%\Surviving Mars Relaunched\Mods\ModOptionsButton (run from the Terminal panel).
$src = Split-Path $PSScriptRoot
$dst = Join-Path $env:APPDATA "Surviving Mars Relaunched\Mods\ModOptionsButton"
New-Item -ItemType Directory -Force (Join-Path $dst "Code"), (Join-Path $dst "Images") | Out-Null
foreach ($f in "metadata.lua", "items.lua", "Code\ModOptionsButton.lua", "Images\Logo.png") {
	Copy-Item (Join-Path $src $f) (Join-Path $dst $f) -Force
}
Get-ChildItem $dst -Recurse -File | ForEach-Object { "{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm MD5).Hash, $_.FullName }
