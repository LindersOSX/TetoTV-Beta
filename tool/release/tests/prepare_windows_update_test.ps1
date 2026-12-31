[CmdletBinding()]
param([Parameter(Mandatory)][string]$WorkDirectory)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot '../windows_update_metadata.ps1')
$script:checks = 0
function Check([bool]$Condition, [string]$Message) {
    $script:checks++
    if (-not $Condition) { throw "Fixture failed: $Message" }
}
function Asset([string]$Name, [string]$Path, [long]$Id) {
    return @{
        name = $Name; id = $Id; state = 'uploaded'; size = [long](Get-Item -LiteralPath $Path).Length;
        digest = 'sha256:' + (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant();
        browser_download_url = "https://github.com/LindersOSX/TetoTV-Beta/releases/download/v1.0.89/$Name"
    }
}
# Every gh command is intercepted in this process. Never authenticate, contact
# GitHub, publish, install, or run an executable as part of these fixtures.
function gh {
    $cliArgs = @($args)
    $global:LASTEXITCODE = 0
    if ($cliArgs[0] -eq 'api') {
        $script:reads++
        if ($script:mode -eq 'changed' -and $script:reads -eq 2) { $script:release.id++ }
        return ($script:release | ConvertTo-Json -Depth 8 -Compress)
    }
    if ($cliArgs[0] -eq 'release' -and $cliArgs[1] -eq 'download') {
        $script:downloads++
        $pattern = $cliArgs[[array]::IndexOf($cliArgs, '--pattern') + 1]
        $target = $cliArgs[[array]::IndexOf($cliArgs, '--dir') + 1]
        $source = if ($pattern.EndsWith('.json')) { $script:manifestFixture } else { $script:installerFixture }
        Copy-Item -LiteralPath $source -Destination (Join-Path $target $pattern)
        if ($script:mode -eq 'corrupt_download' -and $pattern.EndsWith('.exe')) {
            [IO.File]::AppendAllText((Join-Path $target $pattern), 'corrupt')
        }
        return
    }
    if ($cliArgs[0] -eq 'release' -and $cliArgs[1] -eq 'upload') {
        $script:uploads++
        Check (-not ($cliArgs -contains '--clobber')) 'metadata must never overwrite an asset'
        $path = $cliArgs[3]
        Check ([IO.Path]::GetExtension($path) -ceq '.json') 'only JSON may be uploaded'
        $script:release.assets += (Asset ([IO.Path]::GetFileName($path)) $path 201)
        return
    }
    throw 'Unexpected GitHub command; external CLI execution is forbidden in fixtures.'
}
function Get-AuthenticodeSignature {
    param([string]$LiteralPath)
    return [pscustomobject]@{ Status = $(if ($script:mode -eq 'invalid_signature') { 'HashMismatch' } else { 'NotSigned' }) }
}

$fixtureRoot = Join-Path ([IO.Path]::GetFullPath($WorkDirectory)) 'windows-update-fixtures'
if (Test-Path -LiteralPath $fixtureRoot) { throw 'Use a fresh test workspace.' }
New-Item -ItemType Directory -Path $fixtureRoot | Out-Null
$script:installerFixture = Join-Path $fixtureRoot 'TetoTV-v1.0.89-build410089-windows-x64-release-setup.exe'
$script:manifestFixture = Join-Path $fixtureRoot 'TetoTV-v1.0.89-windows-x64-update.json'
$pe = [byte[]]::new(1MB)
$pe[0] = 0x4d; $pe[1] = 0x5a; $pe[0x3c] = 128
$pe[128] = 0x50; $pe[129] = 0x45; $pe[132] = 0x4c; $pe[133] = 1
[IO.File]::WriteAllBytes($script:installerFixture, $pe)
$expected = New-TetoWindowsUpdateMetadata $script:installerFixture '1.0.89' 410089 $false
Check ($expected.size -eq 1MB) 'metadata uses actual installer size'
Check ($expected.sha256 -ceq (Get-FileHash -LiteralPath $script:installerFixture -Algorithm SHA256).Hash.ToLowerInvariant()) 'metadata hashes the installer'
Check ($expected.signed -eq $false) 'unsigned state is not promoted'
foreach ($name in @('evil.exe', 'TetoTV-v1.0.89-build0-windows-x64-release-setup.exe', 'TetoTV-v1.0.89-build0410089-windows-x64-release-setup.exe', 'TetoTV-v1.0.89-build1000000000-windows-x64-release-setup.exe')) {
    Check ($null -eq (Get-TetoWindowsInstallerIdentity $name '1.0.89')) 'noncanonical installer identity is rejected'
}
foreach ($version in @('0.1', '0.2', '1.0', '1.2', '1.10', '1.0.89', '2.0.80')) {
    Check ($null -ne (Get-TetoWindowsInstallerIdentity "TetoTV-v$version-build410089-windows-x64-release-setup.exe" $version)) 'Public and Beta identities are supported'
}

$cases = @(
    'prepare_only', 'upload_new', 'existing', 'conflict', 'extra_field', 'published', 'immutable',
    'no_digest', 'bad_url', 'duplicate', 'corrupt_download', 'changed', 'invalid_signature',
    'bad_pe', 'unready', 'wrong_channel'
)
foreach ($script:mode in $cases) {
    [IO.File]::WriteAllBytes($script:installerFixture, $pe)
    $script:reads = 0; $script:downloads = 0; $script:uploads = 0
    $script:release = @{
        id = 101L; tag_name = 'v1.0.89'; draft = $true; immutable = $false;
        assets = @((Asset ([IO.Path]::GetFileName($script:installerFixture)) $script:installerFixture 100))
    }
    $fixtureMetadata = $expected | ConvertTo-Json -Compress | ConvertFrom-Json -AsHashtable
    if ($script:mode -eq 'conflict') { $fixtureMetadata.build++ }
    if ($script:mode -eq 'extra_field') { $fixtureMetadata['unexpected'] = 'not allowed' }
    [IO.File]::WriteAllText($script:manifestFixture, ($fixtureMetadata | ConvertTo-Json -Compress))
    if ($script:mode -in @('existing', 'conflict', 'extra_field')) {
        $script:release.assets += (Asset ([IO.Path]::GetFileName($script:manifestFixture)) $script:manifestFixture 200)
    }
    switch ($script:mode) {
        'published' { $script:release.draft = $false }
        'immutable' { $script:release.immutable = $true }
        'no_digest' { $script:release.assets[0].digest = $null }
        'bad_url' { $script:release.assets[0].browser_download_url = 'https://example.com/installer.exe' }
        'duplicate' { $script:release.assets += $script:release.assets[0] }
        'unready' { $script:release.assets[0].state = 'starter' }
        'bad_pe' {
            $broken = [byte[]]$pe.Clone(); $broken[0] = 0
            [IO.File]::WriteAllBytes($script:installerFixture, $broken)
            $script:release.assets[0] = Asset ([IO.Path]::GetFileName($script:installerFixture)) $script:installerFixture 100
        }
    }
    $output = Join-Path $fixtureRoot $script:mode
    New-Item -ItemType Directory -Path $output | Out-Null
    $parameters = @{
        Repository = $(if ($script:mode -eq 'wrong_channel') { 'LindersOSX/TetoTV-Public' } else { 'LindersOSX/TetoTV-Beta' });
        ReleaseTag = 'v1.0.89'; OutputDirectory = $output; Upload = ($script:mode -ne 'prepare_only')
    }
    $succeeded = $false
    try { . (Join-Path $PSScriptRoot '../prepare_windows_update.ps1') @parameters | Out-Null; $succeeded = $true }
    catch { if ($script:mode -in @('prepare_only', 'upload_new', 'existing')) { throw } }
    Check ($succeeded -eq ($script:mode -in @('prepare_only', 'upload_new', 'existing'))) "expected outcome for $script:mode"
    Check ($script:uploads -eq $(if ($script:mode -eq 'upload_new') { 1 } else { 0 })) "write count for $script:mode"
    if ($script:mode -in @('published', 'immutable', 'no_digest', 'bad_url', 'duplicate', 'unready', 'wrong_channel')) {
        Check ($script:downloads -eq 0) "invalid drafts/assets cannot download for $script:mode"
    }
    if ($succeeded) {
        $generated = Get-Content -LiteralPath (Join-Path $output ([IO.Path]::GetFileName($script:manifestFixture))) -Raw | ConvertFrom-Json -AsHashtable
        Assert-TetoWindowsUpdateMetadata $generated $expected
        Check $true "legacy schema remains compatible for $script:mode"
    }
}
Write-Output "Passed $script:checks offline Windows metadata checks. No network, installation, or real release mutation occurred."
