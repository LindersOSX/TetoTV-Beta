[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('LindersOSX/TetoTV-Beta', 'LindersOSX/TetoTV-Public')][string]$Repository,
    [Parameter(Mandatory)][ValidatePattern('^v(?:0\.[1-9][0-9]*|[12]\.\d+(?:\.\d+)?)$')][string]$ReleaseTag,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [switch]$Upload
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'windows_update_metadata.ps1')
if (($Repository -ceq 'LindersOSX/TetoTV-Beta' -and $ReleaseTag -cnotmatch '^v[12]\.\d+\.\d+$') -or
    ($Repository -ceq 'LindersOSX/TetoTV-Public' -and $ReleaseTag -cnotmatch '^v(?:0\.[1-9][0-9]*|1\.(0|[1-9][0-9]*))$')) {
    throw 'The draft tag does not belong to this update channel.'
}
$output = [IO.Path]::GetFullPath($OutputDirectory)
$directory = Get-Item -LiteralPath $output
if (-not $directory.PSIsContainer -or ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
    throw 'Use an existing, non-redirected output directory.'
}

function Invoke-TetoGh {
    param([string[]]$Arguments)
    $result = & gh @Arguments
    if ($LASTEXITCODE -ne 0) { throw 'GitHub CLI operation failed. No release was published or overwritten.' }
    return $result
}
function Read-Draft {
    $json = Invoke-TetoGh @('api', "repos/$Repository/releases/tags/$ReleaseTag", '-H', 'Accept: application/vnd.github+json', '-H', 'X-GitHub-Api-Version: 2022-11-28')
    $draft = ($json -join "`n") | ConvertFrom-Json -AsHashtable
    if ($draft.draft -ne $true -or $draft.tag_name -cne $ReleaseTag -or
        ($draft.ContainsKey('immutable') -and $draft.immutable -eq $true) -or
        $draft.id -isnot [long] -or $draft.id -lt 1 -or
        $draft.assets -isnot [array] -or $draft.assets.Count -gt 80) {
        throw 'Only an existing mutable draft release may receive compatibility metadata.'
    }
    return $draft
}
function Assert-Asset {
    param($Asset, [string]$Name, [long]$Minimum, [long]$Maximum)
    $expectedUrl = "https://github.com/$Repository/releases/download/$ReleaseTag/$Name"
    if ($Asset.state -cne 'uploaded' -or $Asset.name -cne $Name -or
        $Asset.id -isnot [long] -or $Asset.id -lt 1 -or
        $Asset.size -isnot [long] -or $Asset.size -lt $Minimum -or $Asset.size -gt $Maximum -or
        $Asset.digest -cnotmatch '^sha256:[a-f0-9]{64}$' -or $Asset.browser_download_url -cne $expectedUrl) {
        throw 'The draft asset has no trustworthy identity, size or GitHub digest.'
    }
}
function Assert-DownloadedAsset {
    param([string]$Path, $Asset)
    if ((Get-Item -LiteralPath $Path).Length -ne $Asset.size -or
        'sha256:' + (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() -cne $Asset.digest) {
        throw 'The downloaded draft asset failed its size/digest check.'
    }
}

$draft = Read-Draft
$version = $ReleaseTag.Substring(1)
$installers = @($draft.assets | Where-Object { $_.name -is [string] -and $_.name.StartsWith('TetoTV-v') -and $_.name.Contains('-windows-x64-') -and $_.name.EndsWith('-setup.exe') })
if ($installers.Count -ne 1) { throw 'The draft must have exactly one Windows x64 installer.' }
$installer = $installers[0]
$identity = Get-TetoWindowsInstallerIdentity $installer.name $version
if ($null -eq $identity) { throw 'The draft installer does not match its release version.' }
Assert-Asset $installer $identity.Name 1MB 300MB
$installerPath = Join-Path $output $identity.Name
if (Test-Path -LiteralPath $installerPath) { throw 'Use a fresh output directory; existing installers are never overwritten.' }
Invoke-TetoGh @('release', 'download', $ReleaseTag, '--repo', $Repository, '--pattern', $identity.Name, '--dir', $output) | Out-Null
Assert-DownloadedAsset $installerPath $installer
Assert-TetoWindowsInstallerFile $installerPath
# Inspect, never execute, the installer. Do not claim an unknown/invalid
# signature is valid. The action runs on Windows with Authenticode available.
$signature = Get-AuthenticodeSignature -LiteralPath $installerPath
if ($signature.Status -notin @('Valid', 'NotSigned')) { throw 'The installer has an invalid or unverifiable Authenticode signature.' }
$metadata = New-TetoWindowsUpdateMetadata $installerPath $version $identity.Build ($signature.Status -eq 'Valid')
$manifestName = "TetoTV-$ReleaseTag-windows-x64-update.json"
$manifestPath = Join-Path $output $manifestName
$existing = @($draft.assets | Where-Object { $_.name -ceq $manifestName })
if ($existing.Count -gt 1) { throw 'The draft has ambiguous compatibility metadata.' }
if ($existing.Count -eq 1) {
    Assert-Asset $existing[0] $manifestName 100 8192
    Invoke-TetoGh @('release', 'download', $ReleaseTag, '--repo', $Repository, '--pattern', $manifestName, '--dir', $output) | Out-Null
    Assert-DownloadedAsset $manifestPath $existing[0]
    Assert-TetoWindowsUpdateMetadata (Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable) $metadata
    Write-Output 'The draft already has matching legacy Windows metadata; nothing was changed.'
    return
}
if (Test-Path -LiteralPath $manifestPath) { throw 'Existing local metadata is never overwritten.' }
[IO.File]::WriteAllText($manifestPath, ($metadata | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
if (-not $Upload) {
    Write-Output "Prepared $manifestName locally. No upload, publication or tag change was performed."
    return
}
# Recheck immediately before the one authorized write. Never publish, replace
# an asset, edit release notes, change Latest, or bypass the release-review job.
$current = Read-Draft
$currentInstallers = @($current.assets | Where-Object { $_.name -ceq $identity.Name })
if ($current.id -ne $draft.id -or $currentInstallers.Count -ne 1 -or
    $currentInstallers[0].id -ne $installer.id -or $currentInstallers[0].digest -cne $installer.digest -or
    $currentInstallers[0].size -ne $installer.size -or
    @($current.assets | Where-Object { $_.name -ceq $manifestName }).Count -ne 0) {
    throw 'The draft changed while metadata was prepared. Retry against a fresh snapshot.'
}
Assert-Asset $currentInstallers[0] $identity.Name 1MB 300MB
Invoke-TetoGh @('release', 'upload', $ReleaseTag, $manifestPath, '--repo', $Repository) | Out-Null
$finished = Read-Draft
$hosted = @($finished.assets | Where-Object { $_.name -ceq $manifestName })
if ($hosted.Count -ne 1) { throw 'The compatibility metadata upload could not be confirmed.' }
Assert-Asset $hosted[0] $manifestName 100 8192
Assert-DownloadedAsset $manifestPath $hosted[0]
Write-Output "Attached verified $manifestName to the draft. It is still a draft; publication and review remain your decision."
