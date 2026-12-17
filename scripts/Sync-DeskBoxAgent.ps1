#requires -Version 7.2
<#
.SYNOPSIS
Export the DeskBox contract locally. No network access, git changes, registration or personal requests.
.DESCRIPTION
Use -Check for byte-for-byte drift detection, -Watch for local builds. A trusted
1.6.2 path can be supplied separately to reproduce the frozen compatibility fixture.
#>
[CmdletBinding(DefaultParameterSetName='Export')]
param(
    [Parameter(Mandatory)][string]$DeskBoxPath,
    [string]$BaselineExe,
    [string]$ExpectedVersion,
    [Parameter(ParameterSetName='Check')][switch]$Check,
    [Parameter(ParameterSetName='Watch')][switch]$Watch,
    [Parameter(ParameterSetName='Watch')][ValidateRange(1,600)][int]$IntervalSeconds = 5
)
$ErrorActionPreference = 'Stop'
$skill = Join-Path (Split-Path -Parent $PSScriptRoot) 'skills/deskbox-widget'
$refs = Join-Path $skill 'references'
. "$skill/scripts/deskbox-probe.ps1"

function ConvertTo-ReferenceText {
    param([string]$Text)
    # The Windows CLI may emit CRCRLF for text already containing CRLF.
    $value = ($Text -replace '\r+\n?', [char]10) -replace '(?m)[ \t]+$', ''
    if ($value -match '(?im)(?:[a-z]:[\\/](?:users|project|windows|program files)[\\/]|^Widgets Workspace Root:|^Active DeskBox UI Locale:|^Desktop host:|^.*-----BEGIN [A-Z ]*PRIVATE KEY-----)') {
        throw 'Refusing machine-specific or private output.'
    }
    return $value.TrimEnd() + [char]10
}

function Get-OrderedCatalog {
    param([string]$Binary)
    $catalog = Get-DeskBoxCatalog $Binary 20000
    $catalog.tools = @($catalog.tools | Sort-Object -CaseSensitive -Culture en-US -Property name)
    return $catalog
}

function Assert-BackwardCompatible {
    param($Baseline, $Catalog)
    if ($Baseline.serverVersion -ne '1.6.2' -or $Baseline.tools.Count -eq 0) {
        throw 'The baseline must be the offline DeskBox 1.6.2 contract.'
    }
    foreach ($old in $Baseline.tools) {
        $name = $old.name
        $tool = $Catalog.tools | Where-Object name -CEQ $name
        if (-not $tool) { throw "Removed baseline tool $name" }
        foreach ($key in @($old.inputSchema.properties.PSObject.Properties.Name)) {
            $field = $old.inputSchema.properties.$key
            $current = $tool.inputSchema.properties.$key
            if ($key -cnotin $tool.inputSchema.properties.PSObject.Properties.Name -or (Compare-Object -CaseSensitive -ReferenceObject @($field.type) -DifferenceObject @($current.type))) {
                throw "Missing or changed baseline argument $name.$key"
            }
            if ($null -ne $current.enum) {
                if ($null -eq $field.enum) { throw "Restricted baseline argument $name.$key" }
                foreach ($option in $field.enum) {
                    if ($option -cnotin $current.enum) { throw "Missing baseline value $name.$key = $option" }
                }
            }
        }
        foreach ($required in $tool.inputSchema.required) {
            if ($required -cnotin $old.inputSchema.required) { throw "New mandatory argument $name.$required" }
        }
        foreach ($hint in 'readOnlyHint','destructiveHint','idempotentHint','openWorldHint') {
            if ($old.annotations.$hint -ne $tool.annotations.$hint) { throw "Review changed safety annotation $name.$hint" }
        }
    }
}

function New-ToolIndex {
    param($Catalog, $Baseline)
    $lines = @(
        '# DeskBox MCP tools'
        ''
        "Generated from DeskBox $($Catalog.serverVersion) by scripts/Sync-DeskBoxAgent.ps1. This local snapshot contains $($Catalog.tools.Count) tools."
        'Check the connected server with tools/list. A local build may be newer than the installed release.'
        'Use [tools.json](tools.json) for full schemas and annotations and [the baseline](baseline-1.6.2.json) for 1.6.2.'
        ''
        '| Tool | In 1.6.2 | Read-only hint | Purpose |'
        '| --- | --- | --- | --- |'
    )
    foreach ($tool in $Catalog.tools) {
        $present = if ($tool.name -cin $Baseline.tools.name) { 'Yes' } else { 'No' }
        $read = if ($null -eq $tool.annotations.readOnlyHint) { 'Unknown' } elseif ($tool.annotations.readOnlyHint) { 'Yes' } else { 'No' }
        $summary = (($tool.description -replace '\s+', ' ') -split '(?<=\.) ', 2)[0]
        if ($summary.Length -gt 240) { $summary = $summary.Substring(0, 237).TrimEnd() + '...' }
        $lines += '| ' + $tool.name + ' | ' + $present + ' | ' + $read + ' | ' + $summary.Replace('|','\|') + ' |'
    }
    return $lines -join [char]10
}

function Get-BuildStamp {
    param([string]$Binary)
    $files = @($Binary, [IO.Path]::ChangeExtension($Binary, 'dll'))
    if ($BaselineExe) { $files += $BaselineExe; $files += [IO.Path]::ChangeExtension($BaselineExe, 'dll') }
    return (@(foreach ($file in $files) {
        if (Test-Path -LiteralPath $file -PathType Leaf) {
            $item = Get-Item -LiteralPath $file
            "$($item.Length)-$($item.LastWriteTimeUtc.Ticks)"
        } else { 'absent' }
    }) -join ',')
}

function Sync-DeskBoxReferences {
    param([string]$Binary, [string]$Stamp)
    $baselineFile = 'baseline-1.6.2.json'
    $baselinePath = Join-Path $refs $baselineFile
    $baseline = if ($BaselineExe) { Get-OrderedCatalog $BaselineExe }
        else { Get-Content -LiteralPath $baselinePath -Raw -Encoding utf8 | ConvertFrom-Json }
    $catalog = Get-OrderedCatalog $Binary
    if ($ExpectedVersion -and $ExpectedVersion -cne $catalog.serverVersion) {
        throw "Expected $ExpectedVersion but got $($catalog.serverVersion)."
    }
    Assert-BackwardCompatible $baseline $catalog
    $schema = Invoke-DeskBoxRead $Binary 'schema' 20000
    $manifest = ConvertFrom-Json -InputObject $schema
    if (-not $manifest.properties.elements -or -not $manifest.properties.root -or -not $manifest.properties.schemaVersion) {
        throw 'Invalid manifest schema.'
    }
    $api = Invoke-DeskBoxRead $Binary 'capabilities --full --lang en' 20000
    if ($api -notmatch '^# DeskBox ' -or $api -notmatch '(?m)^## ') { throw 'Invalid capability reference.' }
    $outputs = [ordered]@{}
    if ($BaselineExe) { $outputs[$baselineFile] = $baseline | ConvertTo-Json -Depth 90 -WarningAction Stop }
    $outputs['tools.json'] = $catalog | ConvertTo-Json -Depth 90 -WarningAction Stop
    $outputs['TOOLS.md'] = New-ToolIndex $catalog $baseline
    $outputs['manifest.schema.json'] = $schema
    $outputs['API_REFERENCE.md'] = $api

    # Only export from validated sources. Keep hand-written guides and the Skill untouched.
    $changes = [ordered]@{}
    foreach ($entry in $outputs.GetEnumerator()) {
        $path = Join-Path $refs $entry.Key
        $text = ConvertTo-ReferenceText $entry.Value
        if (-not [IO.File]::Exists($path) -or ([IO.File]::ReadAllText($path).Replace(([string][char]13),'')) -cne $text) {
            $changes[$path] = $text
        }
    }
    if ((Get-BuildStamp $Binary) -cne $Stamp) { throw 'Build changed during export. Retry with a finished build.' }
    if ($Check -and $changes.Count) { throw ('Outdated DeskBox references: ' + ($changes.Keys -join ', ')) }
    foreach ($entry in $changes.GetEnumerator()) {
        $temp = $entry.Key + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
        try {
            [IO.File]::WriteAllText($temp, $entry.Value, [Text.UTF8Encoding]::new($false))
            [IO.File]::Move($temp, $entry.Key, $true)
        } finally {
            if ([IO.File]::Exists($temp)) { Remove-Item -LiteralPath $temp }
        }
    }
    [pscustomobject]@{ version=$catalog.serverVersion; tools=$catalog.tools.Count; baseline=$baseline.tools.Count;
        changed=@($changes.Keys | ForEach-Object { Split-Path -Leaf $_ }); checked=[bool]$Check } | ConvertTo-Json -Compress
}

if ($MyInvocation.InvocationName -ne '.') {
    $last = $null
    do {
        try {
            $stamp = Get-BuildStamp $DeskBoxPath
            if ($last -cne $stamp) {
                if ($Watch) { Start-Sleep -Milliseconds 600 }
                if ($stamp -ceq (Get-BuildStamp $DeskBoxPath)) {
                    Sync-DeskBoxReferences (Resolve-DeskBoxBinary $DeskBoxPath) $stamp
                    $last = $stamp
                } elseif (-not $Watch) { throw 'Build is still changing.' }
            }
        } catch {
            if (-not $Watch) { throw }
            Write-Warning $_.Exception.Message
        }
        if ($Watch) { Start-Sleep -Seconds $IntervalSeconds }
    } while ($Watch)
}
