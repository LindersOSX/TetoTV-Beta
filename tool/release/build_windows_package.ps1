[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$Label = 'desktop-parity',
    [string]$PublicVersion = '',
    [int]$PublicBuildNumber = 0,
    [string]$NsisDirectory = '',
    [string]$SigningCertificateThumbprint = '',
    [string]$SignToolPath = '',
    [string]$TimestampUrl = '',
    [switch]$IncludeLegacyUpdateManifest
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'windows_signing.ps1')
. (Join-Path $PSScriptRoot 'windows_update_metadata.ps1')
Assert-TetoSigningOptions $SigningCertificateThumbprint $SignToolPath $TimestampUrl
$signed = [bool]$SigningCertificateThumbprint
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if ($Label -notmatch '^[a-z0-9-]{1,48}$') { throw 'Use a short safe package label.' }
$match = [regex]::Match((Get-Content -LiteralPath (Join-Path $project 'pubspec.yaml') -Raw), '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$')
if (-not $match.Success) { throw 'The shared app version is missing.' }
$version = $match.Groups[1].Value
$buildCode = $match.Groups[2].Value
if ($PublicVersion) {
    if ($PublicVersion -notmatch '^(?:0\.[1-9][0-9]{0,4}|1\.(?:0|[1-9][0-9]{0,4}))$' -or
        [int]($PublicVersion.Split('.')[1]) -gt 65535 -or
        $PublicBuildNumber -lt 1 -or $PublicBuildNumber -gt 999999999) {
        throw 'Public packaging requires a valid 1.x or pre-launch 0.x name and explicit positive build number.'
    }
    $version = $PublicVersion
    $buildCode = [string]$PublicBuildNumber
} elseif ($PublicBuildNumber -ne 0) {
    throw 'PublicBuildNumber requires PublicVersion.'
}
$name = "TetoTV-v$version-build$buildCode-windows-x64-$Label"
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (-not (Test-Path -LiteralPath $output -PathType Container)) { throw 'The output parent must already exist.' }
$bundle = Join-Path $output $name
$zip = "$bundle.zip"
$installer = Join-Path $output "$name-setup.exe"
$updateManifest = Join-Path $output "TetoTV-v$version-windows-x64-update.json"
# One reviewed installer per release. Use a new output folder to compare labels.
$targets = @($bundle, $zip, $installer)
if ($IncludeLegacyUpdateManifest) { $targets += $updateManifest }
foreach ($target in $targets) {
    if (Test-Path -LiteralPath $target) { throw "Refusing to overwrite $target" }
}
$release = Join-Path $project 'build/windows/x64/runner/Release'
$required = @('TetoTV.exe', 'flutter_windows.dll', 'libmpv-2.dll', 'SDL3.dll', 'sqlite3.dll', 'webview_windows_plugin.dll', 'WebView2Loader.dll', 'data/app.so', 'data/icudtl.dat', 'licenses/SDL3-LICENSE.txt', 'licenses/webview_windows-LICENSE.txt', 'licenses/WebView2-SDK-LICENSE.txt', 'licenses/WIL-LICENSE.txt',
    'runtime/torrent/java/bin/java.exe', 'runtime/torrent/tetotv-torrent-host.jar',
    'runtime/torrent/lib/libtorrent4j.dll', 'runtime/torrent/java/legal/java.base/LICENSE',
    'runtime/torrent/TETO_RUNTIME_NOTICE.md', 'runtime/torrent/runtime-manifest.json')
foreach ($file in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $release $file) -PathType Leaf)) { throw "Build Windows Release first: missing $file" }
}
$torrentRoot = Join-Path $release 'runtime/torrent'
$torrentManifest = Get-Content -LiteralPath (Join-Path $torrentRoot 'runtime-manifest.json') -Raw | ConvertFrom-Json
$torrentFiles = @(Get-ChildItem -LiteralPath $torrentRoot -Recurse -File | Where-Object { $_.FullName -ne (Join-Path $torrentRoot 'runtime-manifest.json') })
if ($torrentFiles.Count -ne $torrentManifest.files.Count) { throw 'Torrent runtime contains missing/stale extra files. Rebuild a clean Windows bundle.' }
foreach ($entry in $torrentManifest.files) {
    if ($entry.path -match '(^/|[\\:$]|\.\.)') { throw 'Unsafe torrent runtime manifest path.' }
    $file = Join-Path $torrentRoot $entry.path
    if (-not (Test-Path -LiteralPath $file -PathType Leaf) -or
        (Get-Item -LiteralPath $file).Length -ne $entry.size -or
        (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -cne $entry.sha256) {
        throw 'Torrent runtime payload failed its build-manifest check.'
    }
}
$exeInfo = (Get-Item -LiteralPath (Join-Path $release 'TetoTV.exe')).VersionInfo
$numericVersion = "$($exeInfo.FileMajorPart).$($exeInfo.FileMinorPart).$($exeInfo.FileBuildPart).$($exeInfo.FilePrivatePart)"
$expectedNumericVersion = if ($PublicVersion) { "$version.0.0" } else { "$version.0" }
if ($numericVersion -ne $expectedNumericVersion -or $exeInfo.FileVersion -ne "$version+$buildCode") {
    throw "Release EXE version $($exeInfo.FileVersion) differs from the shared app version/build."
}
# No stale Android-oriented scaffold executable or debug symbols in the payload.
$files = @(Get-ChildItem -LiteralPath $release -File -Recurse | Where-Object { $_.Name -ne 'anime_tv.exe' -and $_.Extension -notin @('.pdb', '.ilk', '.exp', '.lib') })
foreach ($file in $files) {
    $path = [IO.Path]::GetRelativePath($release, $file.FullName).Replace('\','/')
    if ($path -match '(?i)(?:quickjs|aniyomi|seanime|addon_runtime/|assets/typescript/|packages/flutter_js/)') {
        throw "Archived source runtime found in Windows build: $path. Rebuild from a clean output."
    }
    if (($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Release payload contains a redirected file.' }
    if ($file.Extension -in @('.exe', '.dll')) {
        $stream = [IO.File]::OpenRead($file.FullName)
        $reader = [IO.BinaryReader]::new($stream)
        try {
            if ($reader.ReadUInt16() -ne 0x5a4d) { throw "Invalid PE file: $($file.Name)" }
            $stream.Position = 0x3c
            $peOffset = $reader.ReadInt32()
            if ($peOffset -lt 64 -or $peOffset -gt $stream.Length - 6) { throw 'Invalid PE offset.' }
            $stream.Position = $peOffset
            if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) { throw "Non-x64 native file: $($file.Name)" }
        } finally { $reader.Dispose(); $stream.Dispose() }
    }
}
if (-not $NsisDirectory) { $NsisDirectory = Join-Path $project 'build/windows-deps/nsis-3.13' }
$compiler = Join-Path ([IO.Path]::GetFullPath($NsisDirectory)) 'makensis.exe'
if (-not (Test-Path -LiteralPath $compiler)) { throw 'Unpack the official checksum-verified NSIS 3.13 portable archive first; see BUILD_WINDOWS_DESKTOP.md.' }
if ((Get-FileHash -LiteralPath $compiler -Algorithm SHA256).Hash -ne '4EC390D0F96F9728507FBC2F4E91311DD90BFC6C8DDFE2159357B3651AE151C0') { throw 'NSIS compiler hash differs from the verified official 3.13 archive.' }
New-Item -ItemType Directory -Path $bundle | Out-Null
foreach ($file in $files) {
    $relative = [IO.Path]::GetRelativePath($release, $file.FullName)
    $destination = Join-Path $bundle $relative
    New-Item -ItemType Directory -Path ([IO.Path]::GetDirectoryName($destination)) -Force | Out-Null
    Copy-Item -LiteralPath $file.FullName -Destination $destination
}
foreach ($doc in @('LICENSE', 'docs/BUILD_WINDOWS_DESKTOP.md', 'docs/WINDOWS_DESKTOP_MODE.md', 'docs/WINDOWS_DESKTOP_WORKFLOW_PROGRESS.md', 'docs/WINDOWS_DESKTOP_WORKFLOW_TESTING.md', 'docs/WINDOWS_PARITY_PROGRESS.md', 'docs/WINDOWS_DEVICE_ACCEPTANCE.md', 'docs/THIRD_PARTY_NOTICES.md')) {
    Copy-Item -LiteralPath (Join-Path $project $doc) -Destination (Join-Path $bundle ([IO.Path]::GetFileName($doc)))
}
$readme = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'windows_test_build_README.txt') -Raw).Replace('@APP_VERSION@', $version).Replace('@APP_BUILD@', $buildCode)
[IO.File]::WriteAllText((Join-Path $bundle 'README.txt'), $readme)
Copy-Item -LiteralPath (Join-Path $NsisDirectory 'COPYING') -Destination (Join-Path $bundle 'licenses/NSIS-COPYING.txt')
if ($signed) {
    Invoke-TetoSignArtifact (Join-Path $bundle 'TetoTV.exe') $SigningCertificateThumbprint $SignToolPath $TimestampUrl
}
$work = Join-Path $project "build/windows-installer/$name"
if (Test-Path -LiteralPath $work) { throw 'Installer intermediate folder already exists. Use a new label.' }
New-Item -ItemType Directory -Path $work | Out-Null
$payload = [Collections.Generic.List[string]]::new()
$checks = [Collections.Generic.List[string]]::new()
$uninstall = [Collections.Generic.List[string]]::new()
$manifest = @()
$bundleFiles = @(Get-ChildItem -LiteralPath $bundle -File -Recurse | Sort-Object FullName)
$directories = @(Get-ChildItem -LiteralPath $bundle -Directory -Recurse | Sort-Object FullName -Descending)
foreach ($item in @($directories) + @($bundleFiles)) {
    $relative = [IO.Path]::GetRelativePath($bundle, $item.FullName)
    if ($relative -match '[\x00-\x1f\$"*?<>|:]' -or $relative.StartsWith('..')) { throw "Unsafe installer path: $relative" }
    $checks.Add('!insertmacro TetoCheckPath "$INSTDIR\' + $relative + '"')
}
foreach ($file in $bundleFiles) {
    $relative = [IO.Path]::GetRelativePath($bundle, $file.FullName)
    $parent = [IO.Path]::GetDirectoryName($relative)
    $payload.Add('SetOutPath "$INSTDIR' + $(if ($parent) { "\$parent" } else { '' }) + '"')
    $payload.Add('File "' + $file.FullName.Replace('$', '$$') + '"')
    $uninstall.Add('ClearErrors')
    $uninstall.Add('Delete "$INSTDIR\' + $relative + '"')
    $uninstall.Add('IfErrors 0 +3')
    $uninstall.Add('MessageBox MB_OK|MB_ICONSTOP "A file is in use. Close TetoTV and rerun this uninstaller. Settings and downloads were not removed."')
    $uninstall.Add('Abort')
    $manifest += [ordered]@{ path = $relative.Replace('\', '/'); size = $file.Length; sha256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
}
foreach ($directory in $directories) {
    $uninstall.Add('RMDir "$INSTDIR\' + [IO.Path]::GetRelativePath($bundle, $directory.FullName) + '"')
}
$payloadPath = Join-Path $work 'payload.nsh'
$checkPath = Join-Path $work 'check-paths.nsh'
$uninstallPath = Join-Path $work 'uninstall.nsh'
[IO.File]::WriteAllLines($payloadPath, $payload, [Text.UTF8Encoding]::new($true))
[IO.File]::WriteAllLines($checkPath, $checks, [Text.UTF8Encoding]::new($true))
[IO.File]::WriteAllLines($uninstallPath, $uninstall, [Text.UTF8Encoding]::new($true))
[IO.File]::WriteAllText((Join-Path $work 'payload-manifest.json'), ($manifest | ConvertTo-Json -Depth 4))
$previousNsisDir = $env:NSISDIR
try {
    $env:NSISDIR = [IO.Path]::GetFullPath($NsisDirectory)
    & $compiler /NOCONFIG /V2 "/DAPP_VERSION=$version" "/DAPP_NUMERIC_VERSION=$expectedNumericVersion" "/DAPP_BUILD=$buildCode" "/DINSTALLER_FILE=$installer" "/DAPP_ICON=$(Join-Path $project 'windows/runner/resources/app_icon.ico')" "/DPAYLOAD_INCLUDE=$payloadPath" "/DCHECK_INCLUDE=$checkPath" "/DUNINSTALL_INCLUDE=$uninstallPath" (Join-Path $PSScriptRoot 'windows_installer.nsi')
    if ($LASTEXITCODE -ne 0) { throw 'Windows installer compilation failed.' }
} finally { $env:NSISDIR = $previousNsisDir }
if ($signed) {
    Invoke-TetoSignArtifact $installer $SigningCertificateThumbprint $SignToolPath $TimestampUrl
}
[IO.Compression.ZipFile]::CreateFromDirectory($bundle, $zip, [IO.Compression.CompressionLevel]::Optimal, $true)
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $entries = @($archive.Entries | Where-Object { $_.Name })
    if ($entries.Count -ne $bundleFiles.Count) { throw 'ZIP payload count mismatch.' }
    foreach ($entry in $entries) {
        $relative = $entry.FullName.Substring($name.Length + 1)
        $expected = $manifest | Where-Object path -CEQ $relative
        $stream = $entry.Open()
        try { $actualHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)).ToLowerInvariant() } finally { $stream.Dispose() }
        if (-not $expected -or $entry.Length -ne $expected.size -or $actualHash -cne $expected.sha256) { throw "ZIP content mismatch: $relative" }
    }
} finally { $archive.Dispose() }
$artifacts = foreach ($artifact in @($zip, $installer)) {
    [ordered]@{
        file = [IO.Path]::GetFileName($artifact)
        bytes = (Get-Item -LiteralPath $artifact).Length
        sha256 = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}
$metadata = [ordered]@{ version = $version; build = [long]$buildCode; platform = 'windows'; architecture = 'x64'; signed = $signed; payloadFiles = $bundleFiles.Count; artifacts = @($artifacts) }
if ($IncludeLegacyUpdateManifest) {
    $legacyMetadata = New-TetoWindowsUpdateMetadata $installer $version ([long]$buildCode) $signed
    [IO.File]::WriteAllText($updateManifest, ($legacyMetadata | ConvertTo-Json -Compress))
}
[IO.File]::WriteAllText((Join-Path $work 'package-manifest.json'), ($metadata | ConvertTo-Json -Depth 5))
$metadata | ConvertTo-Json -Depth 5
Write-Output "Packaged $($bundleFiles.Count) files. Signed: $signed. No installation or upload was performed."
