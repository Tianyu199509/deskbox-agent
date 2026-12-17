# No network access unless the user explicitly asks for an installation.
function Get-DeskBoxInstaller {
    param($Release, [string]$Architecture)
    if ($Architecture -notin 'x64','arm64' -or $Release.draft -or $Release.prerelease -or
        $Release.tag_name -cnotmatch '^v?(\d+\.\d+\.\d+)$') { throw 'unsupported_release' }
    $version = $Matches[1]
    if ([version]$version -lt [version]'1.6.2') { throw 'unsupported_release' }
    $name = "DeskBox_Setup_$($version)_$Architecture.exe"
    $url = "https://github.com/Tianyu199509/DeskBox/releases/download/$($Release.tag_name)/$name"
    $assets = @($Release.assets | Where-Object { $_.name -ceq $name })
    if ($assets.Count -ne 1 -or $assets[0].browser_download_url -cne $url) { throw 'invalid_asset' }
    $sha = $null
    if ($assets[0].digest -match '^sha256:([0-9a-f]{64})$') {
        $sha = $Matches[1]
    } else {
        $checksums = @($Release.assets | Where-Object { $_.name -ceq "$name.sha256" })
        if ($checksums.Count -ne 1 -or $checksums[0].browser_download_url -cne "$url.sha256") {
            throw 'missing_checksum'
        }
    }
    return @{ name=$name; url=$url; sha256=$sha; version=$version }
}

function Assert-DeskBoxPublisher {
    param([string]$File, [version]$Version)
    # Official installers before 1.6.3 shipped without Authenticode.
    if ($Version -lt [version]'1.6.3') { return }
    $signature = Get-AuthenticodeSignature -LiteralPath $File -ErrorAction Stop
    if ($signature.Status -ne 'Valid' -or -not $signature.SignerCertificate -or
        $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -cne 'Tianyu Zhu') {
        throw 'invalid_publisher'
    }
}

function Install-DeskBoxRelease {
    $arch = $env:PROCESSOR_ARCHITEW6432
    if (-not $arch) { $arch = $env:PROCESSOR_ARCHITECTURE }
    $target = switch ($arch) {
        'ARM64' { 'arm64' }
        'AMD64' { 'x64' }
        default { throw 'unsupported_architecture' }
    }
    $headers = @{ 'User-Agent'='DeskBox-Agent-Setup' }
    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/Tianyu199509/DeskBox/releases/latest' -Headers $headers -TimeoutSec 20
    $asset = Get-DeskBoxInstaller $release $target
    if (-not $asset.sha256) {
        $checksum = Invoke-RestMethod -Uri "$($asset.url).sha256" -Headers $headers -TimeoutSec 15
        $pattern = '^([A-Fa-f0-9]{64})(?:[ \t]+\*?' + [regex]::Escape($asset.name) + ')?$'
        if (([string]$checksum).Trim() -notmatch $pattern) { throw 'missing_checksum' }
        $asset.sha256 = $Matches[1]
    }
    $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    $folder = Join-Path $temp ("deskbox-setup-" + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder
    $file = Join-Path $folder $asset.name
    try {
        Invoke-WebRequest -UseBasicParsing -Uri $asset.url -Headers $headers -OutFile $file -TimeoutSec 180
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $asset.sha256) { throw 'invalid_checksum' }
        Assert-DeskBoxPublisher $file $asset.version
        $proc = Start-Process -FilePath $file -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART') -WindowStyle Hidden -PassThru -Wait
        if ($proc.ExitCode -ne 0) { throw 'installer_failed' }
    } finally {
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        if ([IO.Directory]::Exists($folder)) {
            try { [IO.Directory]::Delete($folder, $false) } catch {}
        }
    }
}
