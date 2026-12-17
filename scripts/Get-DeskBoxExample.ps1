#requires -Version 7.2
<#
.SYNOPSIS
List bundled template IDs or output a complete set of validation arguments.
Only read from a trusted installation. Never read a user workspace or execute template code.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$DeskBoxPath, [string]$Name)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../skills/deskbox-widget/scripts/deskbox-probe.ps1"
$binary = Resolve-DeskBoxBinary $DeskBoxPath
function Get-TemplateEntry {
    param([string]$Parent, [string]$Leaf)
    $item = Get-Item -LiteralPath (Join-Path $Parent $Leaf)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked entries are unsupported.' }
    return $item.FullName
}
$root = Split-Path -Parent $binary
foreach ($part in 'Assets','CustomWidgets','Templates') {
    $root = Get-TemplateEntry $root $part
}
$ids = @(Get-ChildItem -LiteralPath $root -Directory | Where-Object {
    $_.Name -match '^[a-z0-9][a-z0-9_.-]*$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
    (Test-Path -LiteralPath (Join-Path $_.FullName 'manifest.json') -PathType Leaf)
} | Sort-Object Name | ForEach-Object Name)
if (-not $Name) {
    ConvertTo-Json -InputObject $ids -Compress
    return
}
if ($Name -cnotin $ids) { throw 'Unknown template. Omit -Name to list available IDs.' }
$base = Get-TemplateEntry $root $Name
$manifest = Get-Content -LiteralPath (Get-TemplateEntry $base 'manifest.json') -Raw -Encoding utf8
$null = ConvertFrom-Json -InputObject $manifest
$payload = [ordered]@{manifestJson=$manifest}
if (Test-Path -LiteralPath (Join-Path $base 'logic.js') -PathType Leaf) {
    $payload.logicJs = Get-Content -LiteralPath (Get-TemplateEntry $base 'logic.js') -Raw -Encoding utf8
}
if (Test-Path -LiteralPath (Join-Path $base 'locales') -PathType Container) {
    $folder = Get-TemplateEntry $base 'locales'
    $payload.locales = [ordered]@{}
    foreach ($file in Get-ChildItem -LiteralPath $folder -File -Filter '*.json' | Sort-Object Name) {
        $json = Get-Content -LiteralPath (Get-TemplateEntry $folder $file.Name) -Raw -Encoding utf8
        $payload.locales[$file.BaseName] = ConvertFrom-Json -InputObject $json -AsHashtable
    }
}
$payload | ConvertTo-Json -Depth 90 -WarningAction Stop -Compress
