[CmdletBinding()]
param(
    [string]$JavaHome = 'C:/Program Files/Microsoft/jdk-17.0.20.8-hotspot',
    [string]$GradleCache = "$env:USERPROFILE/.gradle/caches/modules-2/files-2.1"
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$work = Join-Path $project 'build/windows-torrent'
$runtime = Join-Path $work 'runtime'
$classes = Join-Path $work 'classes'
New-Item -ItemType Directory -Path $work, $classes, (Join-Path $runtime 'lib') -Force | Out-Null
$java = Join-Path $JavaHome 'bin/java.exe'
$jlink = Join-Path $JavaHome 'bin/jlink.exe'
$jarTool = Join-Path $JavaHome 'bin/jar.exe'
foreach ($tool in @($java, $jlink, $jarTool)) { if (-not (Test-Path -LiteralPath $tool)) { throw 'Install the verified Microsoft JDK 17 toolchain first.' } }
$javaRelease = Get-Content -LiteralPath (Join-Path $JavaHome 'release') -Raw
if ($javaRelease -notmatch 'JAVA_VERSION="17\.0\.20"' -or $javaRelease -notmatch 'IMPLEMENTOR="Microsoft"') { throw 'Unexpected JDK provenance. Review/pin a toolchain update before building.' }

# Compile with the same checksum-approved Kotlin toolchain as Android. Never
# disable Gradle verification or resolve an unpinned compiler from PATH.
[xml]$verification = Get-Content -LiteralPath (Join-Path $project 'android/gradle/verification-metadata.xml') -Raw
function VerifiedJar([string]$group, [string]$name, [string]$version) {
    $fileName = "$name-$version.jar"
    $component = @($verification.'verification-metadata'.components.component | Where-Object { $_.group -eq $group -and $_.name -eq $name -and $_.version -eq $version })
    if ($component.Count -ne 1) { throw "No Android-verified compiler component for $name $version" }
    $artifact = @($component[0].artifact | Where-Object name -eq $fileName)
    if ($artifact.Count -ne 1) { throw "No approved digest for $fileName" }
    $approved = @($artifact[0].sha256 | ForEach-Object { $_.value.ToLowerInvariant() })
    $files = @(Get-ChildItem -LiteralPath (Join-Path $GradleCache "$group/$name/$version") -Recurse -File -Filter $fileName)
    foreach ($file in $files) {
        if ($approved -contains (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()) { return $file.FullName }
    }
    throw "Missing or unverified $fileName; synchronize Android's strict dependencies first."
}
$stdlib = VerifiedJar 'org.jetbrains.kotlin' 'kotlin-stdlib' '2.3.20'
$compiler = @(
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-compiler-embeddable' '2.3.20'), $stdlib,
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-script-runtime' '2.3.20'),
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-reflect' '1.6.10'),
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-daemon-embeddable' '2.3.20'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-coroutines-core-jvm' '1.8.0'),
    (VerifiedJar 'org.jetbrains' 'annotations' '13.0')
)
$javaApi = Join-Path $project 'build/native-playback/outputs/libtorrent4j-2.1.0-38.jar'
if ((Get-FileHash -LiteralPath $javaApi -Algorithm SHA256).Hash -ne 'CB86224533873DE990B24360A8BA26CB66286A0842EAC3B4FACC58A7370FCF91') { throw 'The source-built shared libtorrent4j API changed; review both platform builds.' }
$native = Join-Path $work 'deps/libtorrent4j-windows-2.1.0-38.jar'
if (-not (Test-Path -LiteralPath $native)) {
    New-Item -ItemType Directory -Path (Split-Path $native) -Force | Out-Null
    Invoke-WebRequest -Uri 'https://repo.maven.apache.org/maven2/org/libtorrent4j/libtorrent4j-windows/2.1.0-38/libtorrent4j-windows-2.1.0-38.jar' -OutFile $native
}
if ((Get-FileHash -LiteralPath $native -Algorithm SHA256).Hash -ne '293A2598C406794BB6F948B70EA9FE5C1CAEF848833BC73031A76E58A7386E89') { throw 'Windows JNI dependency differs from the pinned official Maven artifact.' }
$archive = [IO.Compression.ZipFile]::OpenRead($native)
try {
    $entry = $archive.GetEntry('lib/x86_64/libtorrent4j.dll')
    if ($null -eq $entry -or $entry.Length -gt 32MB) { throw 'Invalid native archive.' }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $runtime 'lib/libtorrent4j.dll'), $true)
} finally { $archive.Dispose() }
Copy-Item -LiteralPath $javaApi -Destination (Join-Path $runtime 'lib/libtorrent4j.jar')
Copy-Item -LiteralPath $stdlib -Destination (Join-Path $runtime 'lib/kotlin-stdlib.jar')
# Retain the complete bundled runtime/component notices. This does not replace
# a distributor's corresponding-source review for the exact native artifact.
$licenses = Join-Path $runtime 'licenses'
New-Item -ItemType Directory -Path $licenses -Force | Out-Null
foreach ($name in @('LIBTORRENT4J_LICENSE.txt', 'LIBTORRENT_RASTERBAR_LICENSE.txt',
    'LIBTORRENT_ED25519_LICENSE.txt', 'BOOST_LICENSE_1_0.txt', 'OPENSSL_LICENSE.txt',
    'TRY_SIGNAL_LICENSE.txt', 'LIBDATACHANNEL_LICENSE.txt', 'LIBJUICE_LICENSE.txt',
    'USRSCTP_LICENSE.txt', 'LIBSRTP_LICENSE.txt', 'PLOG_LICENSE.txt')) {
    Copy-Item -LiteralPath (Join-Path $project "assets/legal/native/$name") -Destination (Join-Path $licenses $name)
}
# Kotlin/JVM's Apache 2.0 license is also retained explicitly beside its JAR.
Copy-Item -LiteralPath (Join-Path $project 'assets/legal/aniyomi/KOTLINX_COROUTINES_LICENSE.txt') -Destination (Join-Path $licenses 'KOTLIN_APACHE_2_0.txt')
Copy-Item -LiteralPath (Join-Path $project 'docs/WINDOWS_TORRENT_RUNTIME.md') -Destination (Join-Path $runtime 'TETO_RUNTIME_NOTICE.md')
$shared = Join-Path $project 'android/app/src/main/kotlin/dev/animetv/anime_tv'
$sources = @((Join-Path $shared 'DirectTorrentManager.kt'), (Join-Path $shared 'DirectTorrentPolicy.kt'),
    (Join-Path $shared 'DirectTorrentBufferPolicy.kt'), (Join-Path $shared 'DirectTorrentCacheNative.kt')) +
    @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'windows_torrent/src') -Recurse -Filter '*.kt' | ForEach-Object FullName)
& $java '-cp' ($compiler -join ';') 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler' '-no-stdlib' '-no-reflect' '-jvm-target' '17' '-classpath' "$stdlib;$javaApi" '-d' $classes @sources
if ($LASTEXITCODE -ne 0) { throw 'Desktop torrent host compilation failed.' }
& $jarTool '--create' '--file' (Join-Path $runtime 'tetotv-torrent-host.jar') '-C' $classes '.'
if ($LASTEXITCODE -ne 0) { throw 'Desktop torrent host packaging failed.' }
$jre = Join-Path $runtime 'java'
if (-not (Test-Path -LiteralPath $jre)) {
    & $jlink '--add-modules' 'java.base,java.logging,java.management,jdk.unsupported' '--strip-debug' '--no-header-files' '--no-man-pages' '--compress=2' '--output' $jre
    if ($LASTEXITCODE -ne 0) { throw 'Minimal Java runtime creation failed.' }
}
$probe = Start-Process -FilePath (Join-Path $jre 'bin/java.exe') -ArgumentList @('-Xmx128m', ('"-Dlibtorrent4j.jni.path=' + (Join-Path $runtime 'lib/libtorrent4j.dll') + '"'), '-cp', ('"' + (Join-Path $runtime 'tetotv-torrent-host.jar') + ';' + (Join-Path $runtime 'lib/kotlin-stdlib.jar') + ';' + (Join-Path $runtime 'lib/libtorrent4j.jar') + '"'), 'dev.animetv.anime_tv.DesktopTorrentHost', '--self-test') -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput (Join-Path $work 'self-test.bin') -RedirectStandardError (Join-Path $work 'self-test-stderr.txt')
if ($probe.ExitCode -ne 0 -or [IO.File]::ReadAllBytes((Join-Path $work 'self-test.bin'))[0] -ne 1) { throw 'Windows JNI/policy probe failed. No peer traffic was started.' }
Copy-Item -LiteralPath (Join-Path $JavaHome 'release') -Destination (Join-Path $runtime 'JAVA_RELEASE.txt')
$inputs = @(@($sources) + @($PSCommandPath) | Sort-Object | ForEach-Object {
    @{ path = [IO.Path]::GetRelativePath($project, $_).Replace('\', '/'); sha256 = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() }
})
$manifest = @(Get-ChildItem -LiteralPath $runtime -Recurse -File | Sort-Object FullName | ForEach-Object {
    @{ path = [IO.Path]::GetRelativePath($runtime, $_.FullName).Replace('\', '/'); size = $_.Length; sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
})
[IO.File]::WriteAllText((Join-Path $work 'runtime-manifest.json'), (@{ schema = 1; java = 'Microsoft OpenJDK 17.0.20'; libtorrent4j = '2.1.0-38'; inputs = $inputs; files = $manifest } | ConvertTo-Json -Depth 5))
Write-Output 'Built the separate Windows torrent host and minimal runtime; JNI/policy probe passed without starting a session or contacting peers.'
