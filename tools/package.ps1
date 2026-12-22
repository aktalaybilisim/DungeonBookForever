# Builds the CurseForge / GitHub upload: .release\<Addon>-<version>.zip with the addon folder at its root (the
# layout WoW wants in Interface\AddOns). Run from anywhere: powershell -NoProfile -File tools\package.ps1
# The addon folder is the one folder next to tools\ that holds <folder>\<folder>.toc (or pass -Addon <name>).
param([string]$Addon = "")
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Addon) {
	$found = Get-ChildItem $root -Directory | Where-Object { Test-Path (Join-Path $_.FullName ($_.Name + '.toc')) }
	if (@($found).Count -ne 1) { throw 'Pass -Addon <folder>: found ' + @($found).Count + ' addon folders' }
	$Addon = @($found)[0].Name
}
$addonDir = Join-Path $root $Addon
$toc = Get-Content -Encoding UTF8 (Join-Path $addonDir "$Addon.toc")
$version = ($toc | Where-Object { $_ -match '^## Version:\s*(\S+)' } | ForEach-Object { $Matches[1] }) | Select-Object -First 1
if (-not $version) { throw "No ## Version in $Addon.toc" }

$out = Join-Path $root '.release'
New-Item -ItemType Directory -Force $out | Out-Null
$zip = Join-Path $out "$Addon-$version.zip"
if (Test-Path $zip) { Remove-Item $zip }

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
try {
	Get-ChildItem $addonDir -Recurse -File | ForEach-Object {
		# forward slashes inside the zip: some unzip tools mishandle backslashes
		$entry = "$Addon/" + $_.FullName.Substring($addonDir.Length + 1).Replace('\', '/')
		[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $_.FullName, $entry, 'Optimal') | Out-Null
	}
} finally {
	$archive.Dispose()
}
Write-Output "$zip ($([math]::Round((Get-Item $zip).Length / 1KB)) KB)"
