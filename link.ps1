# Points Umbrella's deadlock_scripts at a checkout, so the loader runs that worktree.
# Run it from the worktree you want loaded:  .\link.ps1
# Or name one:                               .\link.ps1 C:\path\to\worktree
param([string]$Target = $PSScriptRoot)
$ErrorActionPreference = 'Stop'

# Umbrella's folder in AppData is named differently on every machine: find it by its deadlock_scripts
# (Get-Item, not Test-Path: it also sees a link whose target is gone)
$found = @(Get-ChildItem -LiteralPath $env:APPDATA -Directory -Force |
  ForEach-Object { Get-Item -LiteralPath "$($_.FullName)\deadlock_scripts" -Force -ErrorAction Ignore })
if ($found.Count -ne 1) { throw "expected one deadlock_scripts folder under $env:APPDATA, found $($found.Count): $($found.FullName -join ', ')" }
$link = $found[0].FullName
$Target = (Resolve-Path -LiteralPath $Target).Path
if (-not (Test-Path -LiteralPath "$Target\spelldrawer.lua")) { throw "no spelldrawer.lua in $Target" }

# non-recursive: removes a link (even a dangling one), but throws on a real folder with files in it
try { [IO.Directory]::Delete($link) } catch [IO.DirectoryNotFoundException] {}
# a junction, not a symlink: needs no admin rights
New-Item -ItemType Junction -Path $link -Target $Target | Out-Null
"deadlock_scripts -> $Target"
