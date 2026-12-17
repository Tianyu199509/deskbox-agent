#requires -Version 7.2
<#
.SYNOPSIS
Prepare and verify a versioned Skill archive from the signed Windows release.
This command does not commit, upload or publish anything.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$DeskBoxPath,
    [Parameter(Mandatory)][string]$BaselineExe,
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$skill = Join-Path $root 'skills/deskbox-widget'
. "$skill/scripts/deskbox-install.ps1"
Assert-DeskBoxPublisher $DeskBoxPath $Version
$hash = (Get-FileHash -LiteralPath $DeskBoxPath).Hash
$sync = @{DeskBoxPath=$DeskBoxPath; ExpectedVersion=$Version}
# The reference baseline is frozen. Compare the old binary without rewriting it.
& "$PSScriptRoot/Sync-DeskBoxAgent.ps1" @sync
& "$PSScriptRoot/Sync-DeskBoxAgent.ps1" @sync -BaselineExe $BaselineExe -Check
& "$root/tests/Test-DeskBoxAgent.ps1" -DeskBoxPath $DeskBoxPath -BaselineExe $BaselineExe
if ((Get-FileHash -LiteralPath $DeskBoxPath).Hash -ne $hash) { throw 'Release binary changed during verification.' }
$dir = [IO.Directory]::CreateDirectory($OutputDirectory).FullName
$archive = Join-Path $dir "deskbox-widget-$Version.zip"
if (Test-Path -LiteralPath $archive) { throw 'Choose a fresh output directory.' }
$required = @('SKILL.md','scripts/ensure-deskbox.ps1','scripts/deskbox-probe.ps1','scripts/deskbox-install.ps1',
    'references/tools.json','references/TOOLS.md','references/baseline-1.6.2.json',
    'references/API_REFERENCE.md','references/manifest.schema.json')
$zip = [IO.Compression.ZipFile]::Open($archive, 'Create')
try {
    foreach ($name in $required) {
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $skill $name), "deskbox-widget/$name")
    }
} finally { $zip.Dispose() }
(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() |
    Set-Content -LiteralPath "$archive.sha256" -Encoding ascii -NoNewline
Write-Output $archive
