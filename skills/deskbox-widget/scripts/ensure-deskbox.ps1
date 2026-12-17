<#
.SYNOPSIS
Find DeskBox and discover the local MCP catalog without reading user records.
.DESCRIPTION
Default: local discovery only. Pass -DeskBoxPath for a trusted portable or test build.
Use -StartHost when the user wants to open DeskBox. -Install downloads and installs
a verified official release only if no existing installation was found.
#>
[CmdletBinding()]
param(
    [string]$DeskBoxPath,
    [switch]$StartHost,
    [switch]$Install,
    [switch]$OpenReleasePage,
    [ValidateRange(1000,60000)][int]$TimeoutMs = 10000
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
. "$PSScriptRoot/deskbox-probe.ps1"
. "$PSScriptRoot/deskbox-install.ps1"

function Find-DeskBoxInstallation {
    param([string]$ExplicitPath)
    $aliasFile = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\deskbox.exe'
    if ($ExplicitPath) {
        $path = Resolve-DeskBoxBinary $ExplicitPath
        if ($path -ieq $aliasFile) { return @{channel='store'; path=$path} }
        if ($path -match '\\WindowsApps\\') { return @{channel='store'; issue='store_alias_disabled'} }
        return @{channel='direct'; path=$path}
    }
    $registered = @{}
    $id = '{5E052824-3456-427E-9759-3BCAE078A1D3}_is1'
    foreach ($base in 'HKCU:\Software','HKLM:\Software','HKLM:\Software\WOW6432Node') {
        $uninstall = "$base\Microsoft\Windows\CurrentVersion\Uninstall\$id"
        $dir = (Get-ItemProperty -LiteralPath $uninstall -ErrorAction SilentlyContinue).InstallLocation
        if ($dir -and $dir -match '^[A-Za-z]:\\') {
            $file = Join-Path $dir 'DeskBox.exe'
            if (Test-Path -LiteralPath $file -PathType Leaf) { $registered[$file] = 'direct' }
        }
    }
    foreach ($dir in "$env:LOCALAPPDATA\Programs", $env:ProgramFiles, $env:ProgramW6432) {
        if (-not $dir) { continue }
        $file = Join-Path $dir 'DeskBox\DeskBox.exe'
        if ((Test-Path -LiteralPath $file -PathType Leaf) -and
            (Get-Item -LiteralPath $file).VersionInfo.ProductName -eq 'DeskBox') {
            $registered[$file] = 'direct'
        }
    }
    $store = $false
    if (Get-Command Get-AppxPackage -ErrorAction SilentlyContinue) {
        try { $store = [bool](Get-AppxPackage -Name 'D1FC332A.DeskBoxWidgets' -ErrorAction Stop) } catch {}
    }
    $hasAlias = Test-Path -LiteralPath $aliasFile -PathType Leaf
    if ($hasAlias) { $registered[$aliasFile] = 'store' }
    # An arbitrary process called DeskBox.exe is not authority to execute that binary.
    $portable = @()
    foreach ($proc in Get-Process -Name DeskBox -ErrorAction SilentlyContinue) {
        if (-not $proc.Path -or $registered.ContainsKey($proc.Path)) { continue }
        if ($proc.Path -like '*\WindowsApps\D1FC332A.DeskBoxWidgets_*\*') { $store = $true }
        else { $portable += $proc.Path }
    }
    if ($registered.Count -eq 0 -and $store) { return @{channel='store';issue='store_alias_disabled'} }
    if ($registered.Count -eq 0 -and $portable.Count -eq 0) { return @{channel='none';issue='not_installed'} }
    if ($registered.Count -ne 1 -or $portable.Count -gt 0) {
        return @{channel='unknown';issue='choose_installation';candidates=@(@($registered.Keys) + $portable | Sort-Object -Unique)}
    }
    $file = @($registered.Keys)[0]
    return @{channel=$registered[$file];path=(Resolve-DeskBoxBinary $file)}
}

function Get-DeskBoxHost {
    param([string]$Binary)
    try {
        $status = ConvertFrom-Json -InputObject (Invoke-DeskBoxRead $Binary status $TimeoutMs)
        if ($status.ok -eq $true -and $status.result.status -ceq 'online') {
            return @{state='online'; version=$status.result.appVersion; toolCount=$status.result.toolsCount;
                     contract=$status.result.mcpContractVersion; pid=$status.result.pid}
        }
        if ($status.ok -eq $false -and $status.error -match 'offline') { return @{state='offline'} }
    } catch {}
    return @{state='unknown'}
}

function Get-ConnectionState {
    param($Catalog, $Desktop)
    if ($Desktop.state -eq 'start_failed') { return 'host_start_failed' }
    if ($Desktop.state -eq 'offline') { return 'host_offline' }
    if ($Desktop.state -ne 'online' -or -not $Desktop.version -or $null -eq $Desktop.toolCount) { return 'host_unknown' }
    if ($Catalog.serverVersion -cne $Desktop.version -or $Catalog.tools.Length -ne $Desktop.toolCount) {
        return 'host_mismatch'
    }
    return 'ready'
}

function Get-DeskBoxSetup {
    $actions = @{
        not_installed='Ask before installing DeskBox. Use -Install -StartHost after approval or install from Microsoft Store.'
        choose_installation='Select the intended trusted local DeskBox.exe and repeat with -DeskBoxPath. Do not guess or replace an existing installation.'
        store_alias_disabled='Enable the DeskBox app execution alias in Windows Settings, then retry. Do not install a second copy.'
        invalid_path='Provide the absolute local path to an existing trusted DeskBox.exe.'
        install_failed='Installation did not complete. Check the official release or install from Microsoft Store. Do not bypass verification.'
        probe_failed='Could not verify the MCP server. Check the path and retry. A failed probe is not proof that an upgrade is needed.'
        host_offline='MCP discovery succeeded. Open DeskBox or use -StartHost, then check again before desktop operations.'
        host_start_failed='MCP discovery succeeded but Windows could not start DeskBox. Open the app manually and retry.'
        host_unknown='MCP discovery succeeded but desktop status is unknown. Check the desktop app and retry.'
        host_mismatch='The desktop app and MCP server differ. Save open work, select matching builds and reconnect before desktop operations.'
        ready='Reuse or register the stdio server with this command and args. Verify tools/list from the client before reporting success.'
    }
    $result = [ordered]@{
        status='not_installed'; installed=$false; channel='none'; version=$null; exePath=$null
        mcpSupported=$false; mcpCommand=$null; mcpArgs=@('--mcp'); mcpCommandLine=$null
        hostRunning=$false; pipeOnline=$false; hostPid=$null; hostVersion=$null; hostToolCount=$null
        hostContract=$null; protocolVersion=$null; toolCount=0; tools=@(); config=$null
        releasesUrl='https://github.com/Tianyu199509/DeskBox/releases/latest'; nextAction=$null
    }
    if ($OpenReleasePage) { Start-Process -FilePath $result.releasesUrl | Out-Null }
    try { $info = Find-DeskBoxInstallation $DeskBoxPath }
    catch { $info = @{channel='unknown';issue='invalid_path'} }
    if ($Install -and $info.issue -eq 'not_installed' -and -not $DeskBoxPath) {
        try {
            Install-DeskBoxRelease
            $info = Find-DeskBoxInstallation
            if ($info.issue -eq 'not_installed') { throw 'installation_not_found' }
        } catch { $info = @{channel='none';issue='install_failed'} }
    }
    $result.channel = $info.channel
    $result.installed = [bool]$info.path -or $info.channel -eq 'store' -or $info.issue -eq 'choose_installation'
    $result.exePath = $info.path
    if ($info.issue) {
        $result.status = $info.issue
        if ($info.candidates) { $result['candidates'] = $info.candidates }
    } else {
        $catalog = $null
        try { $catalog = Get-DeskBoxCatalog $info.path $TimeoutMs }
        catch {
            $result.status = 'probe_failed'
            $reason = $_.Exception.Message
            if ($reason -in 'timeout','invalid_response','invalid_server','rpc_error','invalid_cursor','invalid_catalog','empty_catalog') {
                $result['reason'] = $reason
            }
        }
        if ($catalog) {
            $result.version = $catalog.serverVersion
            $result.protocolVersion = $catalog.protocolVersion
            $result.tools = @($catalog.tools | ForEach-Object { $_.name })
            $result.toolCount = $result.tools.Count
            $result.mcpSupported = $true
            $result.mcpCommand = $info.path
            $result.mcpCommandLine = '"' + $info.path + '" --mcp'
            $result.config = @{mcpServers=@{deskbox=@{command=$info.path;args=$result.mcpArgs}}}
            $desktop = Get-DeskBoxHost $info.path
            if ($StartHost -and $desktop.state -eq 'offline') {
                # Opening the interactive app is explicit. Never stop or replace another process.
                try {
                    Start-Process -FilePath $info.path | Out-Null
                    $timer = [Diagnostics.Stopwatch]::StartNew()
                    do {
                        Start-Sleep -Milliseconds 500
                        $desktop = Get-DeskBoxHost $info.path
                    } while ($desktop.state -eq 'offline' -and $timer.ElapsedMilliseconds -lt $TimeoutMs)
                } catch { $desktop = @{state='start_failed'} }
            }
            $result.pipeOnline = $desktop.state -eq 'online'
            $result.hostRunning = $result.pipeOnline
            $result.hostPid = $desktop.pid
            $result.hostVersion = $desktop.version
            $result.hostToolCount = $desktop.toolCount
            $result.hostContract = $desktop.contract
            $result.status = Get-ConnectionState $catalog $desktop
        }
    }
    $result.nextAction = $actions[$result.status]
    return $result
}

if ($MyInvocation.InvocationName -ne '.') {
    Get-DeskBoxSetup | ConvertTo-Json -Depth 10
}
