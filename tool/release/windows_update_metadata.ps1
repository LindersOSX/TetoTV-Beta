# Shared metadata/PE checks only. Importing this file never contacts GitHub,
# executes an installer, writes files, or authorizes a release.
function Get-TetoWindowsInstallerIdentity {
    param([string]$Name, [string]$Version)
    if ($Version -cnotmatch '^\d+\.\d+(?:\.\d+)?$' -or $Name.Length -gt 180) { return $null }
    $match = [regex]::Match($Name, '^TetoTV-v' + [regex]::Escape($Version) + '-build(?<build>[1-9][0-9]{0,8})-windows-x64-[a-z0-9-]{1,48}-setup\.exe$')
    if (-not $match.Success) { return $null }
    return [pscustomobject]@{ Name = $Name; Version = $Version; Build = [long]$match.Groups['build'].Value }
}

function Assert-TetoWindowsInstallerFile {
    param([Parameter(Mandatory)][string]$InstallerPath)
    $file = Get-Item -LiteralPath $InstallerPath
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or
        $file.Length -lt 1MB -or $file.Length -gt 300MB) {
        throw 'Windows installer has an invalid file type or size.'
    }
    $stream = [IO.File]::OpenRead($file.FullName)
    $reader = [IO.BinaryReader]::new($stream)
    try {
        if ($reader.ReadUInt16() -ne 0x5a4d) { throw 'Windows installer has no MZ header.' }
        $stream.Position = 0x3c
        $offset = $reader.ReadUInt32()
        if ($offset -lt 64 -or $offset -gt $stream.Length - 6) { throw 'Invalid Windows installer PE offset.' }
        $stream.Position = $offset
        # NSIS legitimately uses an x86 setup stub for the separately checked
        # x64 payload. This is a structural check, not code-signing approval.
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -notin @(0x14c, 0x8664)) {
            throw 'Invalid Windows installer PE architecture.'
        }
    } finally { $reader.Dispose(); $stream.Dispose() }
}

function New-TetoWindowsUpdateMetadata {
    param(
        [Parameter(Mandatory)][string]$InstallerPath,
        [Parameter(Mandatory)][string]$Version,
        [Parameter(Mandatory)][long]$BuildNumber,
        [Parameter(Mandatory)][bool]$Signed
    )
    $identity = Get-TetoWindowsInstallerIdentity ([IO.Path]::GetFileName($InstallerPath)) $Version
    if ($null -eq $identity -or $identity.Build -ne $BuildNumber) { throw 'Windows installer name does not match its version/build.' }
    Assert-TetoWindowsInstallerFile $InstallerPath
    return [ordered]@{
        schema = 1; product = 'TetoTV'; platform = 'windows'; architecture = 'x64';
        version = $Version; build = $BuildNumber; installer = $identity.Name;
        size = (Get-Item -LiteralPath $InstallerPath).Length;
        sha256 = (Get-FileHash -LiteralPath $InstallerPath -Algorithm SHA256).Hash.ToLowerInvariant(); signed = $Signed
    }
}

function Assert-TetoWindowsUpdateMetadata {
    param([Parameter(Mandatory)]$Actual, [Parameter(Mandatory)][Collections.IDictionary]$Expected)
    if ($Actual -isnot [Collections.IDictionary] -or $Actual.Count -ne $Expected.Count) {
        throw 'Windows update metadata has missing or unexpected fields.'
    }
    foreach ($key in $Expected.Keys) {
        if (-not ($Actual.Keys -ccontains $key) -or $Actual[$key] -cne $Expected[$key]) {
            throw "Windows update metadata differs at $key."
        }
    }
    foreach ($key in @('schema', 'build', 'size')) {
        if ($Actual[$key] -isnot [int] -and $Actual[$key] -isnot [long]) { throw "Windows metadata $key must be an integer." }
    }
    if ($Actual.signed -isnot [bool]) { throw 'Windows metadata signed must be a boolean.' }
}
