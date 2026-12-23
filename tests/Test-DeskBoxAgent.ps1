#requires -Version 7.2
[CmdletBinding()]
param([Parameter(Mandatory)][string]$DeskBoxPath, [Parameter(Mandatory)][string]$BaselineExe)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$primary = $DeskBoxPath
$legacy = $BaselineExe
$probe = Join-Path $repo 'skills/deskbox-widget/scripts/ensure-deskbox.ps1'
$sync = Join-Path $repo 'scripts/Sync-DeskBoxAgent.ps1'
$example = Join-Path $repo 'scripts/Get-DeskBoxExample.ps1'
. $probe
. $sync -DeskBoxPath $primary
$script:passed = 0

function Assert-True {
    param([bool]$Condition, [string]$Label)
    if (-not $Condition) { throw "Failed: $Label" }
    $script:passed++
}

function Assert-Rejected {
    param([scriptblock]$Block,[string]$Reason)
    try { $null = & $Block }
    catch {
        if ($_.Exception.Message -notlike "*$Reason*") { throw }
        $script:passed++
        return
    }
    throw "Expected rejection: $Reason"
}

function Test-Wire {
    # Replay only the server side. The real client still writes, parses and checks every frame.
    $wire = [IO.MemoryStream]::new()
    function Start-DeskBoxChild {
        param($Binary,$Arguments)
        $wire.SetLength(0)
        $bytes = [Text.Encoding]::UTF8.GetBytes($scriptedReplies.Trim() + [char]10)
        return [pscustomobject]@{ StandardInput=[IO.StreamWriter]::new($wire)
            StandardOutput=[IO.StreamReader]::new([IO.MemoryStream]::new($bytes)) }
    }
    function Close-DeskBoxChild { param($Child) $Child.StandardOutput.Dispose() }
    $intro = '{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"deskbox","version":"9.1.0"},"protocolVersion":"2025-03-26","capabilities":{"tools":{}}}}'
    $first = '{"jsonrpc":"2.0","id":2,"result":{"tools":[{"name":"new_one","inputSchema":{"type":"object"}}],"nextCursor":"more"}}'
    $next = '{"jsonrpc":"2.0","id":3,"result":{"tools":[{"name":"new_two","inputSchema":{"type":"object"}}]}}'
    $notice = '{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}'
    $scriptedReplies = ($intro,$notice,$first,$next) -join [char]10
    $actual = Get-DeskBoxCatalog $primary
    $sent = @([Text.Encoding]::UTF8.GetString($wire.ToArray()).Trim().Split([char]10) | ForEach-Object { $_ | ConvertFrom-Json })
    Assert-True (($actual.tools.name -join ',') -ceq 'new_one,new_two') 'paged discovery of unfamiliar tools'
    Assert-True (($sent.method -join ',') -ceq 'initialize,notifications/initialized,tools/list,tools/list') 'setup requests only'
    Assert-True ($sent[3].params.cursor -ceq 'more') 'cursor forwarding'
    $scriptedReplies = ($intro,$first,$next.Replace('new_two','new_one')) -join [char]10
    Assert-Rejected { Get-DeskBoxCatalog $primary } 'invalid_catalog'
    $scriptedReplies = ($intro,$first,$first.Replace('"id":2','"id":3').Replace('new_one','new_two')) -join [char]10
    Assert-Rejected { Get-DeskBoxCatalog $primary } 'invalid_cursor'
    $scriptedReplies = $intro.Replace('deskbox','other')
    Assert-Rejected { Get-DeskBoxCatalog $primary } 'invalid_server'
    $scriptedReplies = ($intro,$first.Replace('"id":2','"id":7')) -join [char]10
    Assert-Rejected { Get-DeskBoxCatalog $primary } 'rpc_error'
    $scriptedReplies = ($intro,'{"jsonrpc":"2.0","id":2,"result":{"tools":[]}}') -join [char]10
    Assert-Rejected { Get-DeskBoxCatalog $primary } 'empty_catalog'
    $pending = [Threading.Tasks.TaskCompletionSource[string]]::new()
    Assert-Rejected { Wait-DeskBoxReply $pending.Task ([Diagnostics.Stopwatch]::StartNew()) 50 } 'timeout'
}

function Test-SetupRules {
    $mock = @{serverVersion='4.0.0';tools=@('one','two')}
    Assert-True ((Get-ConnectionState $mock @{state='online';version='4.0.0';toolCount=2}) -eq 'ready') 'matching host'
    Assert-True ((Get-ConnectionState $mock @{state='online';version='4.0.0';toolCount=1}) -eq 'host_mismatch') 'different counts'
    Assert-True ((Get-ConnectionState $mock @{state='online';version='4.0.1';toolCount=2}) -eq 'host_mismatch') 'different version'
    Assert-True ((Get-ConnectionState $mock @{state='online';version='4.0.0'}) -eq 'host_unknown') 'missing count'
    Assert-True ((Get-ConnectionState $mock @{state='offline'}) -eq 'host_offline') 'offline'
    Assert-True ((Get-ConnectionState $mock @{state='start_failed'}) -eq 'host_start_failed') 'failed start state'
    Assert-Rejected { Resolve-DeskBoxBinary '\\share\folder\DeskBox.exe' } 'invalid_path'
    Assert-Rejected { Resolve-DeskBoxBinary 'DeskBox.exe' } 'invalid_path'
    Assert-DeskBoxPublisher $probe '1.6.2'
    Assert-Rejected { Assert-DeskBoxPublisher $probe '1.6.3' } 'invalid_publisher'
    $asset = @{name='DeskBox_Setup_1.6.2_arm64.exe';digest=('sha256:'+'A'*64)}
    $asset.browser_download_url = "https://github.com/Tianyu199509/DeskBox/releases/download/v1.6.2/$($asset.name)"
    $release = @{tag_name='v1.6.2';assets=@($asset)}
    Assert-True ((Get-DeskBoxInstaller $release arm64).sha256 -eq 'A'*64) 'release digest'
    Assert-Rejected { Get-DeskBoxInstaller $release x64 } 'invalid_asset'
    $release.prerelease = $true
    Assert-Rejected { Get-DeskBoxInstaller $release arm64 } 'unsupported_release'
    $release.prerelease = $false
    $asset.digest = $null
    Assert-Rejected { Get-DeskBoxInstaller $release arm64 } 'missing_checksum'
    $release.assets += @{name="$($asset.name).sha256";browser_download_url="$($asset.browser_download_url).sha256"}
    Assert-True ($null -eq (Get-DeskBoxInstaller $release arm64).sha256) 'official checksum sidecar'
    $asset.browser_download_url = 'https://example.invalid/untrusted'
    Assert-Rejected { Get-DeskBoxInstaller $release arm64 } 'invalid_asset'

    function Find-DeskBoxInstallation { return $mockInstall }
    function Install-DeskBoxRelease { $attempts.Add('install'); throw 'unexpected_install' }
    function Start-Process { $attempts.Add('start'); throw 'unexpected_launch' }
    function Get-DeskBoxCatalog { throw 'timeout' }
    $attempts = [Collections.Generic.List[string]]::new()
    $DeskBoxPath = $null
    $Install = $false
    $mockInstall = @{channel='none';issue='not_installed'}
    Assert-True ((Get-DeskBoxSetup).status -eq 'not_installed') 'no automatic install'
    $Install = $true
    foreach ($issue in 'store_alias_disabled','choose_installation') {
        $mockInstall = @{channel='store';issue=$issue}
        Assert-True ((Get-DeskBoxSetup).status -eq $issue) 'ambiguous installation is preserved'
    }
    $mockInstall = @{channel='direct';path=$primary}
    $failure = Get-DeskBoxSetup
    Assert-True ($failure.status -eq 'probe_failed' -and $failure.reason -eq 'timeout' -and -not $failure.config) 'timeout is not an upgrade request'
    Assert-True ($attempts.Count -eq 0) 'no start or install during negative tests'
}

function Test-Examples {
    param($Exe, $Discover)
    $ids = & $example -DeskBoxPath $Exe | ConvertFrom-Json
    Assert-True ($ids.Count -gt 0) 'installed template catalog'
    Assert-Rejected { & $example -DeskBoxPath $Exe -Name '..' } 'Unknown template'
    if ('deskbox_validate_manifest' -cnotin $Discover.tools.name) { throw 'Missing validation tool' }
    $child = Start-DeskBoxChild $Exe '--mcp'
    $clock = [Diagnostics.Stopwatch]::StartNew()
    try {
        $init = @{jsonrpc='2.0';id=1;method='initialize';params=@{protocolVersion='2025-03-26';capabilities=@{}}}
        Send-DeskBoxFrame $child $init $clock 90000
        $null = Receive-DeskBoxFrame $child 1 $clock 90000
        Send-DeskBoxFrame $child @{jsonrpc='2.0';method='notifications/initialized'} $clock 90000
        $id = 1
        foreach ($sample in Get-ChildItem "$repo/examples/widgets" -Filter '*.manifest.json') {
            $name = $sample.Name -replace '\.manifest\.json$',''
            $payload = & $example -DeskBoxPath $Exe -Name $name | ConvertFrom-Json -AsHashtable
            if ($Discover.serverVersion -eq '1.6.2') {
                $original = Get-Content -LiteralPath $sample.FullName -Raw | ConvertFrom-Json -AsHashtable
                $installed = $payload.manifestJson | ConvertFrom-Json -AsHashtable
                Assert-True (($original | ConvertTo-Json -Depth 90 -Compress) -ceq ($installed | ConvertTo-Json -Depth 90 -Compress)) "legacy example $name"
            }
            $id++
            $params = @{name='deskbox_validate_manifest';arguments=$payload}
            Send-DeskBoxFrame $child @{jsonrpc='2.0';id=$id;method='tools/call';params=$params} $clock 90000
            $reply = Receive-DeskBoxFrame $child $id $clock 90000
            $report = $reply.content[0].text | ConvertFrom-Json
            Assert-True (-not $reply.isError -and $report.isValid -eq $true) "validate $name on $($Discover.serverVersion)"
        }
    } finally { Close-DeskBoxChild $child }
}

function Test-Compatibility {
    param($Old,$New)
    Assert-BackwardCompatible $Old $New
    Assert-True ($Old.tools.Count -eq 8) 'complete 1.6.2 baseline'
    if ($New.serverVersion -in '1.6.3', '1.6.4', '1.6.5') {
        Assert-True ($New.tools.Count -eq 27) "$($New.serverVersion) catalog"
        $test = $New.tools | Where-Object name -CEQ 'deskbox_test_widget'
        $fields = $test.inputSchema.properties.steps.items.properties
        foreach ($key in 'shapeId','event','x','y') {
            Assert-True ($fields.PSObject.Properties.Name -ccontains $key) "interaction argument $key"
        }
    }
    $changed = $New | ConvertTo-Json -Depth 90 | ConvertFrom-Json
    $first = $changed.tools | Where-Object name -CEQ $Old.tools[0].name
    $first.inputSchema | Add-Member -Force -NotePropertyName required -NotePropertyValue @('newRequired')
    Assert-Rejected { Assert-BackwardCompatible $Old $changed } 'New mandatory'
    $changed.tools = @($changed.tools | Where-Object name -CNE $Old.tools[0].name)
    Assert-Rejected { Assert-BackwardCompatible $Old $changed } 'Removed baseline'
}

$previous = $env:DESKBOX_DEV_DATA_ROOT
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('DeskBox-Agent-' + [guid]::NewGuid().ToString('N'))
$env:DESKBOX_DEV_DATA_ROOT = $testRoot
try {
    Test-Wire
    Test-SetupRules
    $old = Get-DeskBoxCatalog $legacy
    $new = Get-DeskBoxCatalog $primary
    Test-Compatibility $old $new
    foreach ($exe in $legacy, $primary) {
        $catalog = if ($exe -eq $legacy) { $old } else { $new }
        foreach ($shell in 'powershell.exe','pwsh.exe') {
            $raw = & $shell -NoProfile -NonInteractive -File $probe -DeskBoxPath $exe
            if ($LASTEXITCODE) { throw "Setup script failed in $shell" }
            $result = ($raw -join [char]10) | ConvertFrom-Json
            Assert-True ($result.mcpSupported -and $result.version -ceq $catalog.serverVersion) "$shell server version"
            Assert-True (($result.tools -join ',') -ceq ($catalog.tools.name -join ',')) "$shell tool discovery"
            $entry = $result.config.mcpServers.deskbox
            Assert-True ($entry.command -eq (Get-Item -LiteralPath $exe).FullName -and $entry.args.Count -eq 1 -and $entry.args[0] -ceq '--mcp') 'stdio registration values'
            Assert-True ($result.status -in 'ready','host_mismatch','host_offline','host_unknown') 'host status'
            Write-Host "$shell $($result.version) $($result.toolCount) tools $($result.status)"
        }
        Test-Examples $exe $catalog
    }
    $null = & $sync -DeskBoxPath $primary -BaselineExe $legacy -Check
    Assert-Rejected { & $sync -DeskBoxPath $primary -ExpectedVersion '0.0.0' -Check } 'Expected 0.0.0'
    Write-Output "PASS: $script:passed assertions and reference drift check"
} finally {
    $env:DESKBOX_DEV_DATA_ROOT = $previous
    if ((Test-Path -LiteralPath $testRoot) -and
        [IO.Path]::GetFullPath($testRoot) -eq (Resolve-Path -LiteralPath $testRoot).Path -and
        [IO.Path]::GetFileName($testRoot) -match '^DeskBox-Agent-[a-f0-9]{32}$' -and
        [IO.Path]::GetDirectoryName($testRoot) -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath())) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}
