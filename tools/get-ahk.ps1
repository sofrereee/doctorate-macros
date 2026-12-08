# Puts AutoHotkey64.exe (v2) into vendor\ so the installer can bundle it. Run once: npm run ahk
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $root 'vendor'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$exe = Join-Path $dest 'AutoHotkey64.exe'
if (Test-Path $exe) { Write-Host 'vendor\AutoHotkey64.exe is already there.'; exit 0 }

# 1) Copy from an existing AutoHotkey v2 install if there is one.
$local = @("$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe", "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($local) {
  Copy-Item $local $exe
  $lic = Join-Path (Split-Path $local) 'license.txt'
  if (Test-Path $lic) { Copy-Item $lic (Join-Path $dest 'LICENSE.txt') }
  Write-Host "Copied $local"
} else {
  # 2) Otherwise download the official zip.
  $ver = '2.0.19'
  $zip = Join-Path $env:TEMP "ahk-$ver.zip"
  Invoke-WebRequest "https://github.com/AutoHotkey/AutoHotkey/releases/download/v$ver/AutoHotkey_$ver.zip" -OutFile $zip
  $tmp = Join-Path $env:TEMP "ahk-$ver"
  Expand-Archive $zip $tmp -Force
  Copy-Item (Get-ChildItem $tmp -Recurse -Filter 'AutoHotkey64.exe' | Select-Object -First 1).FullName $exe
  $lic = Get-ChildItem $tmp -Recurse -Filter 'license.txt' | Select-Object -First 1
  if ($lic) { Copy-Item $lic.FullName (Join-Path $dest 'LICENSE.txt') }
  Write-Host "Downloaded AutoHotkey $ver"
}
if (-not (Test-Path (Join-Path $dest 'LICENSE.txt'))) { Set-Content (Join-Path $dest 'LICENSE.txt') 'AutoHotkey is GPLv2: https://www.autohotkey.com/' }
Write-Host 'Done. Now run: npm run dist'
