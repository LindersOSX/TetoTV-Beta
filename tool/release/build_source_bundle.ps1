[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputPath,
    [ValidatePattern('^(?:0\.[1-9][0-9]{0,4}|1\.(?:0|[1-9][0-9]{0,4}))$')][string]$PublicVersion = '',
    [ValidateRange(0,999999999)][int]$PublicBuildNumber = 0
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$output = [IO.Path]::GetFullPath($OutputPath)
if (Test-Path -LiteralPath $output) { throw 'Refusing to overwrite an existing source archive.' }
if (-not (Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($output)) -PathType Container)) { throw 'Create the output directory first.' }
$match = [regex]::Match((Get-Content -LiteralPath (Join-Path $project 'pubspec.yaml') -Raw), '(?m)^version:\s*(1\.\d+(?:\.\d+)?|2\.\d+\.\d+)\+([1-9]\d*)\s*$')
if (-not $match.Success) { throw 'Shared version missing.' }
$version = $match.Groups[1].Value
$buildNumber = [long]$match.Groups[2].Value
if ($PublicVersion) {
    if ($PublicBuildNumber -ne $buildNumber -or [int]($PublicVersion.Split('.')[1]) -gt 65535) {
        throw 'Public source must match the shared build code and supported Windows version range.'
    }
    $version = $PublicVersion
} elseif ($PublicBuildNumber -ne 0) {
    throw 'PublicBuildNumber requires PublicVersion.'
}
$prefix = "TetoTV-v$version-source/"
$paths = @(& git -c core.quotepath=false -C $project ls-files --cached --others --exclude-standard)
if ($LASTEXITCODE -ne 0) { throw 'Could not inventory the current source checkout.' }
$files = [Collections.Generic.List[object]]::new()
$excluded = 0
foreach ($relative in @($paths | Sort-Object -Unique)) {
    if ($relative -match '[\x00-\x1f":\\]' -or $relative -match '(^|/)\.\.(/|$)') { throw 'Unsafe source filename.' }
    if ($relative -notmatch '^(?:\.github/|android/|assets/|config/|docs/|integration_test/|lib/|test/|third_party/|tool/|windows/|(?:\.gitattributes|\.gitignore|\.metadata|analysis_options\.yaml|pubspec\.(?:yaml|lock)|LICENSE|README\.md|SECURITY\.md|CONTENT_POLICY\.md)$)' -or
        $relative -match '(?i)(^|/)(?:\.git|\.dart_tool|\.gradle|\.cxx|\.kotlin|build|node_modules|coverage|\.idea|\.vscode)(/|$)' -or
        $relative -match '(?i)(^|/)(?:\.env(?:\..*)?|local\.properties|key\.properties|dev\.json|\.npmrc|id_rsa|id_ed25519)$' -or
        $relative -match '(?i)\.(?:apk|aar|so|dylib|dll|exe|jar|class|jks|keystore|p12|pfx|pem|key|log|db|sqlite3?|dmp|dump|zip|7z|tar|gz|xz)$') {
        $excluded++; continue
    }
    $path = [IO.Path]::GetFullPath((Join-Path $project $relative))
    if (-not $path.StartsWith($project + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Source path escaped the project.' }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $item = Get-Item -LiteralPath $path
    $ancestor = $item
    while ($null -ne $ancestor -and $ancestor.FullName -ne $project) {
        if (($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Redirected source entries cannot be published.' }
        $ancestor = if ($ancestor -is [IO.DirectoryInfo]) { $ancestor.Parent } else { $ancestor.Directory }
    }
    if ($item.Length -gt 10MB) { throw "Unexpected large source entry: $relative" }
    if ($item.Extension -in @('.dart','.kt','.kts','.java','.cpp','.h','.c','.ps1','.sh','.json','.yaml','.yml','.md','.txt','.xml','.properties')) {
        $text = [IO.File]::ReadAllText($path)
        if ($text -match '(?:gh[pousr]_[A-Za-z0-9]{30,255}|github_pat_[A-Za-z0-9_]{60,255}|AKIA[0-9A-Z]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)') {
            throw "Potential private credential in $relative. Inspect locally before publishing; contents were not printed."
        }
    }
    $files.Add([pscustomobject]@{path=$relative; fullPath=$path; size=$item.Length; sha256=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()})
}
foreach ($required in @('pubspec.yaml','pubspec.lock','LICENSE','lib/app/app.dart','lib/features/catalog/application/catalog_refresh_coordinator.dart','android/app/build.gradle.kts','windows/runner/main.cpp','tool/native/build_windows_aniyomi.ps1','third_party/app_cash_quickjs/upstream/LICENSE')) {
    if ($required -notin $files.path) { throw "Source archive missing $required" }
}
$commit = (& git -C $project rev-parse HEAD).Trim()
$metadata = [ordered]@{
    version=$version; build=$buildNumber; sharedVersion=$match.Groups[1].Value; platforms=@('android','windows-x64');
    baseCommit=$commit; snapshot='current working files, including modified and untracked source; not a Git tag';
    sourceFiles=$files.Count; privateAndGeneratedEntriesExcluded=$excluded;
    externalInputs='Flutter/Gradle dependencies, native playback source bundle, separately obtained Discord Android SDK and release signing configuration';
    independentlyLicenseReviewed=$false
}
if ($PublicVersion) {
    $metadata.publicBuildInstructions = @{
        android="flutter build apk --release --target-platform android-arm,android-arm64 --build-name=$version --build-number=$buildNumber"
        windows="tool/release/build_public_windows.ps1 -Version $version -BuildNumber $buildNumber -OutputDirectory <existing-output-directory>"
        note='pubspec.yaml intentionally retains the valid three-part shared Beta version. Public versions are explicit build overrides; do not put a two-part version in pubspec.yaml.'
    }
}
$stream = [IO.File]::Open($output, [IO.FileMode]::CreateNew)
$zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
$timestamp = [DateTimeOffset]::new(2000,1,1,0,0,0,[TimeSpan]::Zero)
function AddText([string]$name,[string]$value) {
    $entry = $script:zip.CreateEntry($script:prefix + $name, [IO.Compression.CompressionLevel]::Optimal)
    $entry.LastWriteTime = $script:timestamp
    $writer = [IO.StreamWriter]::new($entry.Open(), [Text.UTF8Encoding]::new($false))
    try { $writer.Write($value) } finally { $writer.Dispose() }
}
try {
    foreach ($file in $files) {
        $entry = $zip.CreateEntry($prefix + $file.path, [IO.Compression.CompressionLevel]::Optimal)
        $entry.LastWriteTime = $timestamp
        $source = [IO.File]::OpenRead($file.fullPath); $destination = $entry.Open()
        try { $source.CopyTo($destination) } finally { $source.Dispose(); $destination.Dispose() }
    }
    AddText 'SOURCE_SHA256SUMS' ((@($files | ForEach-Object { "$($_.sha256)  $($_.path)" }) -join "`n") + "`n")
    AddText 'SOURCE_BUILD_INFO.json' ($metadata | ConvertTo-Json -Depth 5)
} finally { $zip.Dispose(); $stream.Dispose() }
$archive = [IO.Compression.ZipFile]::OpenRead($output)
try {
    if ($archive.Entries.Count -ne $files.Count + 2) { throw 'Unexpected source ZIP file count.' }
    foreach ($file in $files) {
        $entry = $archive.GetEntry($prefix + $file.path)
        if ($null -eq $entry -or $entry.Length -ne $file.size) { throw 'Missing or changed source entry.' }
        $source = $entry.Open()
        try { $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($source)).ToLowerInvariant() } finally { $source.Dispose() }
        if ($hash -cne $file.sha256) { throw "Source ZIP content mismatch: $($file.path)" }
    }
} finally { $archive.Dispose() }
$metadata | ConvertTo-Json -Depth 5
Write-Output 'Source ZIP verified byte-for-byte. No Git history, private configuration, signing keys, proprietary SDK archive or generated build payload was included.'
