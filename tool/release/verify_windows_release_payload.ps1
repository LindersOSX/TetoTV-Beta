[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$InstallerPath,
    [string]$UpdateManifestPath = '',
    [Parameter(Mandatory)][string]$AppSourcePath,
    [ValidatePattern('^(?:0\.[1-9][0-9]{0,4}|1\.(?:0|[1-9][0-9]{0,4}))$')][string]$PublicVersion = '',
    [ValidateRange(0,999999999)][int]$PublicBuildNumber = 0
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'windows_update_metadata.ps1')
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$version = [regex]::Match((Get-Content -LiteralPath (Join-Path $repo 'pubspec.yaml') -Raw), '(?m)^version:\s*(1\.\d+(?:\.\d+)?|2\.\d+\.\d+)\+([1-9]\d*)\s*$')
if (-not $version.Success) { throw 'Shared version is missing.' }
$name = $version.Groups[1].Value
$build = [long]$version.Groups[2].Value
$sharedVersion = $name
if ($PublicVersion) {
    if ($PublicBuildNumber -ne $build -or [int]($PublicVersion.Split('.')[1]) -gt 65535) {
        throw 'Public payload must match the shared build code and supported Windows version range.'
    }
    $name = $PublicVersion
} elseif ($PublicBuildNumber -ne 0) {
    throw 'PublicBuildNumber requires PublicVersion.'
}
$installerName = "TetoTV-v$name-build$build-windows-x64-release-setup.exe"
$hasLegacyMetadata = -not [string]::IsNullOrWhiteSpace($UpdateManifestPath)
$requiredFiles = @($InstallerPath, $AppSourcePath)
if ($hasLegacyMetadata) { $requiredFiles += $UpdateManifestPath }
foreach ($file in $requiredFiles) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw 'Release payload is missing a required file.' }
}
if ([IO.Path]::GetFileName($InstallerPath) -cne $installerName -or
    ($hasLegacyMetadata -and [IO.Path]::GetFileName($UpdateManifestPath) -cne "TetoTV-v$name-windows-x64-update.json") -or
    [IO.Path]::GetFileName($AppSourcePath) -cne "TetoTV-v$name-source.zip") { throw 'Release payload names do not match the shared version.' }
Assert-TetoWindowsInstallerFile $InstallerPath
if ($hasLegacyMetadata) {
    if ((Get-Item -LiteralPath $UpdateManifestPath).Length -gt 8192) { throw 'Windows update metadata is too large.' }
    $update = Get-Content -LiteralPath $UpdateManifestPath -Raw | ConvertFrom-Json -AsHashtable
    if ($update.signed -isnot [bool]) { throw 'Windows update signing metadata is invalid.' }
    $expected = New-TetoWindowsUpdateMetadata $InstallerPath $name $build $update.signed
    Assert-TetoWindowsUpdateMetadata $update $expected
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($AppSourcePath))
function ReadEntry([string]$Path) {
    $entry = $script:archive.GetEntry($script:prefix + $Path)
    if ($null -eq $entry) { throw "Source ZIP is missing $Path" }
    $reader = [IO.StreamReader]::new($entry.Open())
    try { $reader.ReadToEnd() } finally { $reader.Dispose() }
}
$prefix = "TetoTV-v$name-source/"
try {
    $paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($entry in $archive.Entries) {
        if ($entry.FullName.EndsWith('/')) { continue }
        if (-not $entry.FullName.StartsWith($prefix, [StringComparison]::Ordinal) -or
            $entry.FullName.Contains('\') -or $entry.FullName -match '(^|/)\.\.(/|$)' -or
            -not $paths.Add($entry.FullName)) { throw 'Source ZIP contains an unsafe or duplicate entry.' }
    }
    $sourceVersion = [regex]::Match((ReadEntry 'pubspec.yaml'), '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$')
    $info = ReadEntry 'SOURCE_BUILD_INFO.json' | ConvertFrom-Json
    if (-not $sourceVersion.Success -or $sourceVersion.Groups[1].Value -cne $sharedVersion -or [long]$sourceVersion.Groups[2].Value -ne $build -or
        $info.version -cne $name -or $info.build -ne $build) { throw 'Source ZIP has a different version.' }
    if ($PublicVersion -and ($info.sharedVersion -cne $sharedVersion -or
        -not $info.publicBuildInstructions.android.Contains("--build-name=$name --build-number=$build") -or
        -not $info.publicBuildInstructions.windows.Contains("-Version $name -BuildNumber $build"))) {
        throw 'Public source ZIP lacks matching explicit build instructions.'
    }
    foreach ($required in @('lib/app/app.dart', 'android/app/build.gradle.kts', 'windows/runner/main.cpp', 'tool/native/torrent_cache/torrent_cache_jni.cpp')) {
        if (-not $paths.Contains($prefix + $required)) { throw 'The combined source ZIP is missing required platform sources.' }
    }
    $checked = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($line in ((ReadEntry 'SOURCE_SHA256SUMS') -split '\r?\n' | Where-Object { $_ })) {
        $record = [regex]::Match($line, '^(?<hash>[0-9a-f]{64})  (?<path>.+)$')
        if (-not $record.Success) { throw 'Invalid source checksum record.' }
        $path = $prefix + $record.Groups['path'].Value
        if (-not $paths.Contains($path) -or -not $checked.Add($path)) { throw 'Source checksum references an invalid entry.' }
        $inputStream = $archive.GetEntry($path).Open()
        $sha = [Security.Cryptography.SHA256]::Create()
        try { $actual = ([BitConverter]::ToString($sha.ComputeHash($inputStream)) -replace '-', '').ToLowerInvariant() }
        finally { $sha.Dispose(); $inputStream.Dispose() }
        if ($actual -cne $record.Groups['hash'].Value) { throw 'Source ZIP content does not match its checksum manifest.' }
    }
    if ($checked.Count -ne $paths.Count - 2 -or $info.sourceFiles -ne $checked.Count) { throw 'Source ZIP checksum coverage is incomplete.' }
} finally { $archive.Dispose() }
Write-Output "Verified Windows $name / $build installer and combined Android/Windows source ZIP (legacy JSON present: $hasLegacyMetadata). No installer was executed."
