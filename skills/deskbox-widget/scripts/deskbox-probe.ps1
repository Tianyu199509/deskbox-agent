# Shared local transport for setup and release tooling. Windows PowerShell 5.1 and PowerShell 7.
# Only run a resolved DeskBox executable. Never execute text returned by the server.
function Resolve-DeskBoxBinary {
    param([Parameter(Mandatory)][string]$Path)
    if ($Path -notmatch '^[A-Za-z]:[\\/]' -or $Path.Substring(2).Contains(':')) { throw 'invalid_path' }
    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($item.PSIsContainer -or $item.Name -ine 'DeskBox.exe') { throw 'invalid_path' }
    return $item.FullName
}

function Start-DeskBoxChild {
    param([string]$Binary, [string]$Arguments)
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $Binary
    $info.Arguments = $Arguments
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = $utf8
    $info.StandardErrorEncoding = $utf8
    $child = [Diagnostics.Process]::Start($info)
    # Drain stderr concurrently. Never echo host diagnostics, paths, or personal data.
    $null = $child.StandardError.BaseStream.CopyToAsync([IO.Stream]::Null)
    return $child
}

function Close-DeskBoxChild {
    param($Child)
    if (-not $Child) { return }
    try {
        try { $Child.StandardInput.Close() } catch {}
        if (-not $Child.WaitForExit(500)) { $Child.Kill() }
    } catch {} finally { $Child.Dispose() }
}

function Wait-DeskBoxReply {
    param($Task, $Clock, [int]$Budget)
    $left = $Budget - $Clock.ElapsedMilliseconds
    if ($left -le 0 -or -not $Task.Wait([int]$left)) { throw 'timeout' }
    return $Task.GetAwaiter().GetResult()
}

function Invoke-DeskBoxRead {
    param([string]$Binary,
          [ValidateSet('status', 'schema', 'capabilities --full --lang en')][string]$Query,
          [int]$TimeoutMs = 10000)
    $child = Start-DeskBoxChild $Binary "widget $Query"
    try {
        $time = [Diagnostics.Stopwatch]::StartNew()
        $child.StandardInput.Close()
        $output = Wait-DeskBoxReply ($child.StandardOutput.ReadToEndAsync()) $time $TimeoutMs
        if (-not $child.WaitForExit(500)) { throw 'timeout' }
        if ($child.ExitCode -ne 0 -and $Query -ne 'status') { throw 'export_failed' }
        if (-not $output -or $output.Length -gt 4194304) { throw 'invalid_response' }
        return $output
    } finally { Close-DeskBoxChild $child }
}

function Send-DeskBoxFrame {
    param($Child, $Frame, $Clock, [int]$Budget)
    $wire = ($Frame | ConvertTo-Json -Depth 20 -Compress) + [char]10
    $bytes = [Text.Encoding]::UTF8.GetBytes($wire)
    $stream = $Child.StandardInput.BaseStream
    $null = Wait-DeskBoxReply ($stream.WriteAsync($bytes, 0, $bytes.Length)) $Clock $Budget
    $null = Wait-DeskBoxReply ($stream.FlushAsync()) $Clock $Budget
}

function Receive-DeskBoxFrame {
    param($Child, [int]$Id, $Clock, [int]$Budget)
    for ($i = 0; $i -lt 64; $i++) {
        $line = Wait-DeskBoxReply ($Child.StandardOutput.ReadLineAsync()) $Clock $Budget
        if (-not $line -or $line.Length -gt 4194304) { throw 'invalid_response' }
        $reply = ConvertFrom-Json -InputObject $line -ErrorAction Stop
        if ($reply.jsonrpc -cne '2.0') { throw 'invalid_response' }
        if ($null -eq $reply.id -and $reply.method -clike 'notifications/*') { continue }
        if ($reply.id -is [string] -or $reply.id -ne $Id -or $null -ne $reply.error -or
            $null -eq $reply.result) { throw 'rpc_error' }
        return $reply.result
    }
    throw 'invalid_response'
}

function Get-DeskBoxCatalog {
    param([string]$Binary, [int]$TimeoutMs = 10000)
    $binary = Resolve-DeskBoxBinary $Binary
    $child = Start-DeskBoxChild $binary '--mcp'
    try {
        $clock = [Diagnostics.Stopwatch]::StartNew()
        # DeskBox accepts anonymous local probes. Do not replace the last connected client in Settings.
        $init = @{ protocolVersion = '2025-03-26'; capabilities = @{} }
        Send-DeskBoxFrame $child @{jsonrpc='2.0'; id=1; method='initialize'; params=$init} $clock $TimeoutMs
        $hello = Receive-DeskBoxFrame $child 1 $clock $TimeoutMs
        if ($hello.serverInfo.name -cne 'deskbox' -or $hello.serverInfo.version -notmatch '^\d+\.\d+\.\d+[\w.+-]*$' -or
            $hello.protocolVersion -notmatch '^\d{4}-\d{2}-\d{2}$' -or $null -eq $hello.capabilities.tools) {
            throw 'invalid_server'
        }
        Send-DeskBoxFrame $child @{jsonrpc='2.0';method='notifications/initialized'} $clock $TimeoutMs
        $names = New-Object 'System.Collections.Generic.HashSet[string]'
        $seen = New-Object 'System.Collections.Generic.HashSet[string]'
        $tools = New-Object 'System.Collections.Generic.List[object]'
        $params = @{}
        $id = 1
        do {
            if (++$id -gt 65) { throw 'invalid_cursor' }
            Send-DeskBoxFrame $child @{jsonrpc='2.0';id=$id;method='tools/list';params=$params} $clock $TimeoutMs
            $page = Receive-DeskBoxFrame $child $id $clock $TimeoutMs
            if ($page.tools -isnot [array]) { throw 'invalid_catalog' }
            foreach ($tool in $page.tools) {
                if ($tool.name -cnotmatch '^[a-zA-Z0-9_.-]{1,128}$' -or $tool.inputSchema.type -cne 'object' -or
                    -not $names.Add($tool.name) -or $tools.Count -ge 2048) { throw 'invalid_catalog' }
                $tools.Add($tool)
            }
            $cursor = $page.nextCursor
            if ($null -ne $cursor -and ($cursor -isnot [string] -or -not $cursor -or
                $cursor.Length -gt 2048 -or -not $seen.Add($cursor))) { throw 'invalid_cursor' }
            $params = @{cursor=$cursor}
        } while ($null -ne $cursor)
        if ($tools.Count -eq 0) { throw 'empty_catalog' }
        return [pscustomobject][ordered]@{
            serverVersion = $hello.serverInfo.version
            protocolVersion = $hello.protocolVersion
            tools = $tools.ToArray()
        }
    } finally { Close-DeskBoxChild $child }
}
