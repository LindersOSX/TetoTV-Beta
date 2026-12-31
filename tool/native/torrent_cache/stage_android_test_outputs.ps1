[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$LinuxWork = '/home/lindows/tetotv-native/work',
    [string]$Distribution = 'Ubuntu',
    [string]$JavaHome = 'C:/Program Files/Microsoft/jdk-17.0.20.8-hotspot'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$output = [IO.Path]::GetFullPath($OutputDirectory)
$build = [IO.Path]::GetFullPath((Join-Path $project 'build')) + [IO.Path]::DirectorySeparatorChar
if (-not $output.StartsWith($build, [StringComparison]::OrdinalIgnoreCase) -or (Test-Path -LiteralPath $output)) {
    throw 'Use a new test output directory inside this project build directory.'
}
if ($LinuxWork -notmatch '^/home/[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+$' -or $LinuxWork.Contains('..') -or $Distribution -notmatch '^[A-Za-z0-9_.-]+$') {
    throw 'Unsupported local WSL build path.'
}
$base = Join-Path $project 'build/native-playback/outputs'
$baseProvenance = Get-Content -LiteralPath (Join-Path $base 'NATIVE_BUILD_PROVENANCE.json') -Raw | ConvertFrom-Json
foreach ($record in $baseProvenance.outputChecksums) {
    $parts = $record -split '\s+', 2
    if ($parts.Count -ne 2 -or $parts[1] -notmatch '^[A-Za-z0-9._-]+\.jar$') { throw 'Invalid base artifact record.' }
    if ((Get-FileHash -LiteralPath (Join-Path $base $parts[1]) -Algorithm SHA256).Hash.ToLowerInvariant() -cne $parts[0]) { throw 'Base artifact differs from its source-build provenance.' }
}
New-Item -ItemType Directory -Path $output | Out-Null
foreach ($name in @('default-arm64-v8a.jar', 'default-armeabi-v7a.jar', 'libtorrent4j-2.1.0-38.jar')) {
    Copy-Item -LiteralPath (Join-Path $base $name) -Destination (Join-Path $output $name)
}
$jar = Join-Path $JavaHome 'bin/jar.exe'
$stages = @()
foreach ($abi in @('armeabi-v7a', 'arm64-v8a')) {
    $linuxSource = "$LinuxWork/libtorrent4j-build/$abi/libtorrent4j/swig"
    $unc = "\\wsl.localhost\$Distribution" + $linuxSource.Replace('/', '\')
    foreach ($name in @('bounded_piece_store.hpp', 'torrent_cache_jni.cpp')) {
        if ((Get-FileHash -LiteralPath (Join-Path $unc $name) -Algorithm SHA256).Hash -cne
            (Get-FileHash -LiteralPath (Join-Path $PSScriptRoot $name) -Algorithm SHA256).Hash) {
            throw 'Native cache source changed since the ABI build. Rebuild before staging.'
        }
    }
    $stage = Join-Path $output "stage-$abi"
    $lib = Join-Path $stage "lib/$abi"
    New-Item -ItemType Directory -Path $lib -Force | Out-Null
    $binary = Join-Path $lib 'libtorrent4j.so'
    Copy-Item -LiteralPath (Join-Path $unc "bin/release/android/$abi/libtorrent4j.so") -Destination $binary
    $linuxBinary = (& wsl -d $Distribution -- wslpath -a $binary).Trim()
    $llvm = "$LinuxWork/ndk28/android-ndk-r28c/toolchains/llvm/prebuilt/linux-x86_64/bin"
    & wsl -d $Distribution -- "$llvm/llvm-strip" --strip-unneeded -x $linuxBinary
    if ($LASTEXITCODE -ne 0) { throw 'Could not strip the test JNI library.' }
    $symbols = & wsl -d $Distribution -- "$llvm/llvm-nm" --dynamic --defined-only $linuxBinary
    if ($LASTEXITCODE -ne 0 -or -not ($symbols -match 'Java_dev_animetv_anime_1tv_DirectTorrentCacheNative_version')) { throw 'The rebuilt cache JNI exports are missing.' }
    $headers = & wsl -d $Distribution -- "$llvm/llvm-readelf" -l $linuxBinary
    $loads = @($headers | Where-Object { $_ -match '^\s*LOAD\s' })
    if ($LASTEXITCODE -ne 0 -or $loads.Count -lt 2 -or @($loads | Where-Object { $_ -notmatch '0x4000\s*$' }).Count -gt 0) { throw 'JNI library failed 16 KiB ELF alignment.' }
    $name = if ($abi -eq 'armeabi-v7a') { 'libtorrent4j-android-arm-2.1.0-38.jar' } else { 'libtorrent4j-android-arm64-2.1.0-38.jar' }
    & $jar --create --file (Join-Path $output $name) --date=2000-01-01T00:00:00Z -C $stage lib
    if ($LASTEXITCODE -ne 0) { throw 'Could not package the test JNI library.' }
    $stages += [ordered]@{ abi = $abi; sourceWork = $linuxSource; sha256 = (Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant() }
}
$sums = @(Get-ChildItem -LiteralPath $output -File -Filter '*.jar' | Sort-Object Name | ForEach-Object {
    (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + $_.Name
})
$provenance = [ordered]@{
    schemaVersion = 1; selfBuilt = $true; developmentTest = $true; boundedCacheVersion = 1
    sourceDateEpoch = 1704067200
    buildScriptSha256 = (Get-FileHash -LiteralPath $PSCommandPath -Algorithm SHA256).Hash.ToLowerInvariant()
    baseProvenance = $baseProvenance
    nativeStages = $stages
    cacheSources = @(Get-ChildItem -LiteralPath $PSScriptRoot -File | Sort-Object Name | ForEach-Object {
        @{ file = $_.Name; sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
    })
    outputChecksums = $sums
    notice = 'Incremental local test staging of the pinned source-built engine, not a new full native release build or independent license review.'
}
[IO.File]::WriteAllText((Join-Path $output 'NATIVE_BUILD_PROVENANCE.json'), ($provenance | ConvertTo-Json -Depth 10))
[IO.File]::WriteAllLines((Join-Path $output 'SHA256SUMS'), $sums)
Write-Output "Staged both bounded-cache JNI artifacts for the test APK: $output"
