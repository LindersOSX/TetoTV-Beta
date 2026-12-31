[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$AssetDirectory,
    [Parameter(Mandatory)][string]$NotesPath,
    [Parameter(Mandatory)][string]$AttestationPath,
    [Parameter(Mandatory)][string]$SignaturePath,
    [Parameter(Mandatory)][string]$OutputPath
)

# Local preflight only: does not authenticate, create a draft, or publish.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'release_version_policy.ps1')
$tag = "v$Version"
if ((Get-TetoReleaseRepositoryForTag $tag) -cne 'LindersOSX/TetoTV-Public') {
    throw 'This preflight only prepares Public releases.'
}

$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$shared = [regex]::Match(
    (Get-Content -LiteralPath (Join-Path $root 'pubspec.yaml') -Raw),
    '(?m)^version:[ \t]*[12]\.\d+\.\d+\+([1-9][0-9]{0,8})[ \t\r]*$'
)
if (-not $shared.Success) { throw 'The tagged source must specify one shared Android/Windows build code.' }
$build = [int]$shared.Groups[1].Value

$dirty = & git -C $root status --porcelain
if ($LASTEXITCODE -ne 0 -or $dirty) { throw 'The release worktree must be clean.' }
$commit = & git -C $root rev-parse --verify HEAD
if ($LASTEXITCODE -ne 0 -or $commit -cnotmatch '^[0-9a-f]{40}$') {
    throw 'Cannot resolve the intended release commit.'
}
$tagCommit = & git -C $root rev-parse --verify "refs/tags/${tag}^{commit}"
if ($LASTEXITCODE -ne 0 -or $tagCommit -cne $commit) { throw "Local tag $tag must point to HEAD." }

$assets = (Resolve-Path -LiteralPath $AssetDirectory).Path
$apk = Join-Path $assets "TetoTV-$tag-universal.apk"
$native = Join-Path $assets "TetoTV-$tag-native-playback-sources.zip"
$installer = Join-Path $assets "TetoTV-$tag-build$build-windows-x64-release-setup.exe"
$source = Join-Path $assets "TetoTV-$tag-source.zip"
$legacyJson = Join-Path $assets "TetoTV-$tag-windows-x64-update.json"
$checksums = Join-Path $assets 'SHA256SUMS'
$review = (Resolve-Path -LiteralPath $AttestationPath).Path
$signature = (Resolve-Path -LiteralPath $SignaturePath).Path
$notes = (Get-Content -LiteralPath $NotesPath -Raw).TrimEnd()
if ($notes -match '(?i)tetotv-(android-version-code|native-license-review-|unreviewed-beta-|retained-beta-bridge-)') {
    throw 'Pass plain release notes without generated version, review, or Beta metadata.'
}
$destination = [IO.Path]::GetFullPath($OutputPath)
if (Test-Path -LiteralPath $destination) { throw 'Refusing to replace existing release notes.' }

& (Join-Path $PSScriptRoot 'verify_native_license_review.ps1') -AttestationPath $review `
    -SignaturePath $signature -ReleaseTag $tag -GitCommit $commit -ApkPath $apk -NativeSourcePath $native

$digest = (Get-FileHash -Algorithm SHA256 -LiteralPath $review).Hash.ToLowerInvariant()
$body = @(
    $notes
    ''
    "<!-- tetotv-android-version-code: $build -->"
    "<!-- tetotv-native-license-review-sha256: $digest -->"
    "<!-- tetotv-native-license-review-attestation-base64: $([Convert]::ToBase64String([IO.File]::ReadAllBytes($review))) -->"
    "<!-- tetotv-native-license-review-signature-base64: $([Convert]::ToBase64String([IO.File]::ReadAllBytes($signature))) -->"
) -join "`n"

$windows = @{
    InstallerPath = $installer
    AppSourcePath = $source
    PublicVersion = $Version
    PublicBuildNumber = $build
}
if (Test-Path -LiteralPath $legacyJson -PathType Leaf) { $windows.UpdateManifestPath = $legacyJson }
& (Join-Path $PSScriptRoot 'verify_windows_release_payload.ps1') @windows

$utf8 = [Text.UTF8Encoding]::new($false)
$temporaryNotes = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($temporaryNotes, "$body`n", $utf8)
    & (Join-Path $PSScriptRoot 'verify_release_payloads.ps1') -Channel Public `
        -PublicVersion $Version -PublicBuildNumber $build -ApkPath $apk -NativeSourcePath $native `
        -ChecksumsPath $checksums -ReleaseNotesPath $temporaryNotes -NativeLicenseReviewSha256 $digest
    $output = [IO.File]::Open($destination, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try {
        $bytes = $utf8.GetBytes("$body`n")
        $output.Write($bytes, 0, $bytes.Length)
    } finally {
        $output.Dispose()
    }
} finally {
    [IO.File]::Delete($temporaryNotes)
}
Write-Output "Prepared verified notes for Public $tag / $build. Nothing was uploaded."
