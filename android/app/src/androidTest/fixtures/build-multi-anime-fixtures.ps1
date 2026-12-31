[CmdletBinding()]
param(
    [string]$SdkPath = '',
    [string]$VerifiedCache = '',
    [ValidatePattern('^first-party-multi-fixtures(?:-[A-Za-z0-9_-]{1,64})?$')]
    [string]$OutputName = 'first-party-multi-fixtures'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# This generator never modifies the original androidTest APK assets, package
# signing configuration, or release keystore. It consumes only local inputs.
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../../../..')).Path
$staging = Join-Path $project 'build/aniyomi-cross-platform-dec17'
if (!$SdkPath) { $SdkPath = Join-Path $staging 'android-sdk' }
if (!$VerifiedCache) { $VerifiedCache = Join-Path $staging 'verified-jars' }
$work = Join-Path $staging $OutputName
$api14 = Join-Path $work 'aniyomi-fixture-api14.apk'
$api17 = Join-Path $work 'aniyomi-fixture-api17.apk'
if ((Test-Path -LiteralPath $api14) -or (Test-Path -LiteralPath $api17)) {
    throw 'Fixture outputs already exist; choose a fresh -OutputName first-party-multi-fixtures-<suffix> to preserve them.'
}
$scratch = Join-Path $work ('compile-' + [Guid]::NewGuid().ToString('N'))
$classes = Join-Path $scratch 'classes'
$dex = Join-Path $scratch 'dex'
New-Item -ItemType Directory -Path $classes,$dex -Force | Out-Null

[xml]$verification = Get-Content -LiteralPath (Join-Path $project 'android/gradle/verification-metadata.xml') -Raw
function VerifiedJar([string]$group,[string]$name,[string]$version) {
    $fileName = "$name-$version.jar"
    $components = @($verification.'verification-metadata'.components.component | Where-Object {
        $_.group -eq $group -and $_.name -eq $name -and $_.version -eq $version
    })
    if ($components.Count -ne 1) { throw "Missing verified component: $group/$name/$version" }
    $artifact = @($components[0].artifact | Where-Object name -eq $fileName)
    if ($artifact.Count -ne 1) { throw "Missing approved JAR: $fileName" }
    $digests = @($artifact[0].sha256 | ForEach-Object { $_.value.ToLowerInvariant() })
    foreach ($jar in @(Get-ChildItem -LiteralPath (Join-Path $VerifiedCache "$group/$name/$version") -Recurse -Filter $fileName -File)) {
        if ($digests -contains (Get-FileHash -LiteralPath $jar.FullName -Algorithm SHA256).Hash.ToLowerInvariant()) {
            return $jar.FullName
        }
    }
    throw "Missing or unverified dependency: $fileName"
}

$stdlib = VerifiedJar 'org.jetbrains.kotlin' 'kotlin-stdlib' '2.3.20'
$compiler = @((VerifiedJar 'org.jetbrains.kotlin' 'kotlin-compiler-embeddable' '2.3.20'), $stdlib,
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-script-runtime' '2.3.20'),
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-reflect' '1.6.10'),
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-daemon-embeddable' '2.3.20'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-coroutines-core-jvm' '1.8.0'),
    (VerifiedJar 'org.jetbrains' 'annotations' '13.0'))
$compat = Join-Path $project 'build/aniyomi-compat/intermediates/compile_library_classes_jar/debug/bundleLibCompileToJarDebug/classes.jar'
if (!(Test-Path -LiteralPath $compat -PathType Leaf)) { throw 'Build :aniyomi-compat:bundleLibCompileToJarDebug first.' }
$okhttp = Join-Path $project 'build/windows-aniyomi/runtime/lib/okhttp-jvm-5.4.0.jar'
# Same compile-time OkHttp ABI and digest as the reviewed Windows runtime.
if ((Get-FileHash -LiteralPath $okhttp -Algorithm SHA256).Hash.ToLowerInvariant() -cne 'b15e605ca0a4b12c62ea7f657dad413c236c947e875854767349cdbe20df473c') {
    throw 'Pinned local OkHttp ABI JAR is missing or changed.'
}
$dependencies = @($compat, $stdlib, $okhttp,
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-coroutines-core-jvm' '1.10.1'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-serialization-core-jvm' '1.9.0'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-serialization-json-jvm' '1.9.0'),
    (VerifiedJar 'com.squareup.okio' 'okio-jvm' '3.17.0'),
    (VerifiedJar 'io.reactivex' 'rxjava' '1.3.8'),
    (VerifiedJar 'uy.kohesive.injekt' 'injekt-core' '1.16.1'),
    (VerifiedJar 'uy.kohesive.injekt' 'injekt-api' '1.16.1'))

$tools = Join-Path $SdkPath 'build-tools/36.0.0'
$androidJar = Join-Path $SdkPath 'platforms/android-36/android.jar'
if (!(Test-Path -LiteralPath $androidJar -PathType Leaf)) { throw 'Android 36 SDK is required.' }
$java = (Get-Command java.exe -CommandType Application).Source
& $java '-cp' ($compiler -join ';') 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler' '-no-stdlib' '-no-reflect' '-jvm-target' '17' '-jvm-default=enable' '-classpath' (($dependencies + @($androidJar)) -join ';') '-d' $classes (Join-Path $PSScriptRoot 'MultiFixtureApi17AnimeSource.kt')
if ($LASTEXITCODE) { throw 'API17 fixture Kotlin compilation failed.' }
$d8Arguments = @('--min-api', '26', '--lib', $androidJar, '--output', $dex)
foreach ($dependency in $dependencies) { $d8Arguments += @('--classpath', $dependency) }
$d8Arguments += @(Get-ChildItem -LiteralPath $classes -Recurse -Filter '*.class' -File | Select-Object -ExpandProperty FullName)
& (Join-Path $tools 'd8.bat') @d8Arguments
if ($LASTEXITCODE) { throw 'API17 fixture DEX compilation failed.' }

$unsigned = Join-Path $scratch 'unsigned.apk'
& (Join-Path $tools 'aapt2.exe') link -o $unsigned --manifest (Join-Path $PSScriptRoot 'anime17-manifest.xml') -I $androidJar
if ($LASTEXITCODE) { throw 'API17 fixture manifest compilation failed.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::Open($unsigned, [IO.Compression.ZipArchiveMode]::Update)
try {
    [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $dex 'classes.dex'), 'classes.dex') | Out-Null
} finally { $archive.Dispose() }

# Deliberately use the Android debug/test key's standard location. This is not
# the app's release signing configuration, and no private material is emitted.
$debugKey = Join-Path $env:USERPROFILE '.android/debug.keystore'
if (!(Test-Path -LiteralPath $debugKey -PathType Leaf)) { throw 'Standard Android debug keystore is unavailable.' }
$newFixture = Join-Path $scratch 'api17-signed.apk'
$signer = Join-Path $tools 'apksigner.bat'
& $signer sign --ks $debugKey --ks-key-alias androiddebugkey --ks-pass 'pass:android' --key-pass 'pass:android' --v4-signing-enabled false --out $newFixture $unsigned
if ($LASTEXITCODE) { throw 'Fixture debug signing failed.' }
$existingFixture = Join-Path $PSScriptRoot '../assets/aniyomi-fixture-anime.apk'
function CheckFixture([string]$path,[string]$package,[string]$version) {
    $certificate = @(& $signer verify --print-certs $path | Where-Object { $_ -match '^Signer #1 certificate SHA-256 digest: [a-fA-F0-9]{64}$' })
    if ($LASTEXITCODE -or $certificate.Count -ne 1) { throw 'Fixture signature verification failed.' }
    $badging = @(& (Join-Path $tools 'aapt.exe') dump badging $path | Where-Object { $_ -match '^package:' })
    if ($LASTEXITCODE -or $badging.Count -ne 1 -or $badging[0] -notlike "package: name='$package' *versionName='$version'*") {
        throw 'Fixture package or version mismatch.'
    }
    return [ordered]@{
        packageName = $package
        versionName = $version
        apkSha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
        certificateSha256 = ($certificate[0] -split ': ')[-1].ToLowerInvariant()
    }
}
$existingIdentity = CheckFixture $existingFixture 'tetotv.fixture' '14.1'
$newIdentity = CheckFixture $newFixture 'tetotv.fixture.api17' '17.1'
Copy-Item -LiteralPath $existingFixture -Destination $api14
Copy-Item -LiteralPath $newFixture -Destination $api17
[ordered]@{ api14 = $existingIdentity; api17 = $newIdentity } | ConvertTo-Json -Depth 3
Write-Output 'Verified two signed first-party APKs in the scratch directory. No provider content accessed; no installation performed.'
