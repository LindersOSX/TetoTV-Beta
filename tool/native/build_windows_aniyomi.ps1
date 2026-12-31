[CmdletBinding()]
param([string]$JavaHome = 'C:/Program Files/Microsoft/jdk-17.0.20.8-hotspot',
      [string]$GradleCache = "$env:USERPROFILE/.gradle/caches/modules-2/files-2.1")
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$work = Join-Path $project 'build/windows-aniyomi'
$runtime = Join-Path $work 'runtime'
$classes = Join-Path $work ('classes-' + [Guid]::NewGuid().ToString('N'))
$licenses = Join-Path $runtime 'licenses'
New-Item -ItemType Directory -Path $classes,(Join-Path $runtime 'lib'),(Join-Path $runtime 'native'),$licenses,(Join-Path $work 'deps') -Force | Out-Null
$visualStudio = & 'C:/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe' -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $visualStudio) { throw 'Visual Studio C++ build tools are required.' }
$cmake = Join-Path $visualStudio 'Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe'
& $cmake -S (Join-Path $PSScriptRoot 'windows_aniyomi/sandbox') -B (Join-Path $work 'sandbox') -G 'Visual Studio 18 2026' -A x64
if ($LASTEXITCODE -ne 0) { throw 'Native sandbox configuration failed.' }
& $cmake --build (Join-Path $work 'sandbox') --config Release
if ($LASTEXITCODE -ne 0) { throw 'Native sandbox build failed.' }
Copy-Item -LiteralPath (Join-Path $work 'sandbox/Release/TetoAniyomiSandbox.exe') -Destination $runtime
$wslScript = (Join-Path $PSScriptRoot 'windows_aniyomi/build_quickjs.sh').Replace('\','/')
if ($wslScript -notmatch '^([A-Za-z]):/(.*)$') { throw 'WSL source build requires a local drive path.' }
$wslScript = '/mnt/' + $Matches[1].ToLowerInvariant() + '/' + $Matches[2]
& wsl.exe -- bash $wslScript
if ($LASTEXITCODE -ne 0) { throw 'Source-built Windows QuickJS JNI failed.' }
$javaRelease = Get-Content -LiteralPath (Join-Path $JavaHome 'release') -Raw
if ($javaRelease -notmatch 'JAVA_VERSION="17\.0\.20"' -or $javaRelease -notmatch 'IMPLEMENTOR="Microsoft"') { throw 'Review and pin a JDK change before building.' }
[xml]$verification = Get-Content -LiteralPath (Join-Path $project 'android/gradle/verification-metadata.xml') -Raw
function VerifiedJar([string]$group,[string]$name,[string]$version) {
    $fileName = "$name-$version.jar"
    $component = @($verification.'verification-metadata'.components.component | Where-Object { $_.group -eq $group -and $_.name -eq $name -and $_.version -eq $version })
    if ($component.Count -ne 1) { throw "Missing approved component: $group/$name/$version" }
    $artifact = @($component[0].artifact | Where-Object name -eq $fileName)
    if ($artifact.Count -ne 1) { throw "Missing approved jar: $fileName" }
    $approved = @($artifact[0].sha256 | ForEach-Object { $_.value.ToLowerInvariant() })
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $GradleCache "$group/$name/$version") -Recurse -Filter $fileName -File)) {
        if ($approved -contains (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()) { return $file.FullName }
    }
    throw "Missing or unverified $fileName"
}
$stdlib = VerifiedJar 'org.jetbrains.kotlin' 'kotlin-stdlib' '2.3.20'
$compiler = @((VerifiedJar 'org.jetbrains.kotlin' 'kotlin-compiler-embeddable' '2.3.20'),$stdlib,
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-script-runtime' '2.3.20'),(VerifiedJar 'org.jetbrains.kotlin' 'kotlin-reflect' '1.6.10'),
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-daemon-embeddable' '2.3.20'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-coroutines-core-jvm' '1.8.0'),(VerifiedJar 'org.jetbrains' 'annotations' '13.0'))
$deps = @($stdlib,
    (VerifiedJar 'org.jetbrains.kotlin' 'kotlin-reflect' '2.2.10'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-coroutines-core-jvm' '1.10.1'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-serialization-core-jvm' '1.9.0'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-serialization-json-jvm' '1.9.0'),
    (VerifiedJar 'org.jetbrains.kotlinx' 'kotlinx-serialization-json-okio-jvm' '1.9.0'),
    (VerifiedJar 'com.squareup.okio' 'okio-jvm' '3.17.0'),
    (VerifiedJar 'io.reactivex' 'rxjava' '1.3.8'),(VerifiedJar 'org.jsoup' 'jsoup' '1.19.1'),
    (VerifiedJar 'uy.kohesive.injekt' 'injekt-core' '1.16.1'),(VerifiedJar 'uy.kohesive.injekt' 'injekt-api' '1.16.1'),
    (VerifiedJar 'org.slf4j' 'slf4j-api' '1.7.30'),(VerifiedJar 'org.json' 'json' '20240303'),
    (VerifiedJar 'com.android.tools.build' 'apksig' '9.0.1'))
$pins = @(
    @('okhttp-jvm-5.4.0.jar','https://repo.maven.apache.org/maven2/com/squareup/okhttp3/okhttp-jvm/5.4.0/okhttp-jvm-5.4.0.jar','b15e605ca0a4b12c62ea7f657dad413c236c947e875854767349cdbe20df473c'),
    @('apk-parser-2.6.10.jar','https://repo.maven.apache.org/maven2/net/dongliu/apk-parser/2.6.10/apk-parser-2.6.10.jar','4e07ef65005c0d7e7149f6e903828fdaa031f542ad3956f0d827197a5ccac640'),
    @('dex-tools-v2.4.zip','https://github.com/pxb1988/dex2jar/releases/download/v2.4/dex-tools-v2.4.zip','ee7c45eb3c1d2474a6145d8d447e651a736a22d9664b6d3d3be5a5a817dda23a'))
foreach ($pin in $pins) {
    $file = Join-Path $work "deps/$($pin[0])"
    if (-not (Test-Path -LiteralPath $file)) { Invoke-WebRequest -Uri $pin[1] -OutFile $file }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -cne $pin[2]) { throw "Dependency integrity failed: $($pin[0])" }
    if ($file.EndsWith('.jar')) { $deps += $file }
}
$archive = [IO.Compression.ZipFile]::OpenRead((Join-Path $work 'deps/dex-tools-v2.4.zip'))
$expectedLibraries = @($deps | ForEach-Object { [IO.Path]::GetFileName($_) })
try {
    foreach ($entry in $archive.Entries) {
        if ($entry.FullName -match '^dex-tools-v2\.4/lib/(dex-(reader|reader-api|translator|ir|writer)-v2\.4|asm(-tree|-analysis|-commons|-util)?-9\.5|dx-30\.0\.2)\.jar$') {
            $target = Join-Path $runtime "lib/$($entry.Name)"
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$target,$true)
            $expectedLibraries += $entry.Name
        }
        if ($entry.FullName -in @('dex-tools-v2.4/LICENSE.txt','dex-tools-v2.4/NOTICE.txt','dex-tools-v2.4/lib/open-source-license.txt')) {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $licenses ('DEX2JAR-' + $entry.Name)),$true)
        }
    }
} finally { $archive.Dispose() }
foreach ($dep in $deps) { Copy-Item -LiteralPath $dep -Destination (Join-Path $runtime "lib/$([IO.Path]::GetFileName($dep))") }
foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $runtime 'lib') -File)) {
    if ($file.Name -notin $expectedLibraries) { throw "Unexpected old runtime dependency: $($file.Name). Review and remove that generated file before rebuilding." }
}
$deps = @(Get-ChildItem -LiteralPath (Join-Path $runtime 'lib') -File -Filter '*.jar' | ForEach-Object FullName)
$quickJava = Join-Path $project 'third_party/app_cash_quickjs/upstream/quickjs/common/java/app/cash/quickjs'
$javaSources = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'windows_aniyomi/java') -Recurse -Filter '*.java' | ForEach-Object FullName) +
    @(Get-ChildItem -LiteralPath (Join-Path $project 'android/aniyomi-compat/src/main/java') -Recurse -Filter '*.java' | ForEach-Object FullName) +
    @((Join-Path $quickJava 'QuickJs.java'),(Join-Path $quickJava 'QuickJsException.java'),
      (Join-Path $project 'third_party/app_cash_quickjs/upstream/quickjs/android/src/main/java/app/cash/quickjs/QuickJsNativeLoader.java'))
& (Join-Path $JavaHome 'bin/javac.exe') '--release' '17' '-d' $classes @javaSources
if ($LASTEXITCODE -ne 0) { throw 'Desktop ABI compilation failed.' }
$shared = Join-Path $project 'android/archived-extensions/main/kotlin/dev/animetv/anime_tv/aniyomi'
$sources = @(Get-ChildItem -LiteralPath (Join-Path $project 'android/aniyomi-compat/src/main/kotlin') -Recurse -Filter '*.kt' | ForEach-Object FullName) +
    @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'windows_aniyomi/kotlin') -Recurse -Filter '*.kt' | ForEach-Object FullName) +
    @('AniyomiPolicy.kt','AniyomiDexLocalProxyDetector.kt','AniyomiApkResources.kt','AniyomiExtensionParentClassLoader.kt',
      'AniyomiRequestPolicy.kt','AniyomiResultPolicy.kt','AniyomiFailurePolicy.kt',
      'AniyomiMangaMemoStore.kt','AniyomiHttpBroker.kt','AniyomiHttpBrokerPolicy.kt','AniyomiHttpBodyPolicy.kt',
      'AniyomiImageCapabilityStore.kt','AniyomiImageFetcher.kt','AniyomiImageSafety.kt','AllMangaBrowserPolicy.kt' | ForEach-Object { Join-Path $shared $_ })
$serialization = VerifiedJar 'org.jetbrains.kotlin' 'kotlin-serialization-compiler-plugin-embeddable' '2.3.20'
& (Join-Path $JavaHome 'bin/java.exe') '-cp' ($compiler -join ';') 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler' '-no-stdlib' '-no-reflect' '-jvm-target' '17' '-jvm-default=enable' "-Xplugin=$serialization" '-classpath' ((@($classes) + $deps) -join ';') '-d' $classes @sources
if ($LASTEXITCODE -ne 0) { throw 'Shared Aniyomi JVM runtime compilation failed.' }
& (Join-Path $JavaHome 'bin/jar.exe') '--create' '--file' (Join-Path $runtime 'tetotv-extension-host.jar') '-C' $classes '.'
if ($LASTEXITCODE -ne 0) { throw 'Desktop runtime packaging failed.' }
$native = Join-Path $work 'native/quickjs.dll'
if (-not (Test-Path -LiteralPath $native)) { throw 'Build windows_aniyomi/build_quickjs.sh in WSL first.' }
Copy-Item -LiteralPath $native -Destination (Join-Path $runtime 'native/quickjs.dll')
if (-not (Test-Path -LiteralPath (Join-Path $runtime 'java'))) {
    & (Join-Path $JavaHome 'bin/jlink.exe') '--add-modules' 'java.base,java.logging,java.management,java.xml,jdk.unsupported,jdk.crypto.ec,jdk.zipfs' '--strip-debug' '--no-header-files' '--no-man-pages' '--compress=2' '--output' (Join-Path $runtime 'java')
    if ($LASTEXITCODE -ne 0) { throw 'Bundled JRE build failed.' }
}
$probe = Start-Process -FilePath (Join-Path $runtime 'java/bin/java.exe') -ArgumentList @('-Xmx128m', ('"-Djava.library.path='+(Join-Path $runtime 'native')+'"'),'-cp',('"'+(Join-Path $runtime 'tetotv-extension-host.jar')+';'+(Join-Path $runtime 'lib/*')+'"'),'dev.animetv.anime_tv.aniyomi.WindowsExtensionHost','--build-self-test') -WindowStyle Hidden -Wait -PassThru -RedirectStandardOutput (Join-Path $work 'probe.bin') -RedirectStandardError (Join-Path $work 'probe-errors.txt')
if ($probe.ExitCode -ne 0 -or [IO.File]::ReadAllBytes((Join-Path $work 'probe.bin'))[0] -ne 1) { throw 'JNI/shared source ABI probe failed. No provider APK was executed.' }
foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $project 'assets/legal/aniyomi') -File -Filter '*.txt')) {
    Copy-Item -LiteralPath $file.FullName -Destination $licenses
}
Copy-Item -LiteralPath (Join-Path $project 'third_party/app_cash_quickjs/upstream/LICENSE') -Destination (Join-Path $licenses 'CASHAPP_QUICKJS_APACHE_2_0.txt')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'windows_aniyomi/QUICKJS_LICENSE.txt'),(Join-Path $PSScriptRoot 'windows_aniyomi/SLF4J_LICENSE.txt'),(Join-Path $PSScriptRoot 'windows_aniyomi/JSON_LICENSE.txt') -Destination $licenses
Copy-Item -LiteralPath (Join-Path $project 'assets/legal/aniyomi/ANDROIDX_AND_APKSIG_LICENSE.txt') -Destination (Join-Path $licenses 'APK_PARSER_APACHE_2_0.txt')
Copy-Item -LiteralPath (Join-Path $project 'docs/WINDOWS_ANIYOMI_RUNTIME.md') -Destination (Join-Path $runtime 'TETO_RUNTIME_NOTICE.md')
Copy-Item -LiteralPath (Join-Path $JavaHome 'release') -Destination (Join-Path $runtime 'JAVA_RELEASE.txt')
& (Join-Path $PSScriptRoot 'windows_aniyomi/test_runtime.ps1')
& (Join-Path $PSScriptRoot 'windows_aniyomi/test_control.ps1')
$inputFiles = @($sources + $javaSources + @($PSCommandPath, (Join-Path $project 'android/gradle/verification-metadata.xml'), (Join-Path $project 'docs/WINDOWS_ANIYOMI_RUNTIME.md')) +
    @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'windows_aniyomi') -Recurse -File | ForEach-Object FullName) +
    @(Get-ChildItem -LiteralPath (Join-Path $project 'third_party/app_cash_quickjs/upstream/quickjs/common/native') -Recurse -File | Where-Object Extension -In '.c','.h','.cpp' | ForEach-Object FullName) |
    Sort-Object -Unique)
$inputs = @($inputFiles | ForEach-Object {
    @{ path = [IO.Path]::GetRelativePath($project,$_).Replace('\','/'); sha256 = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant() }
})
$files = @(Get-ChildItem -LiteralPath $runtime -Recurse -File | Sort-Object FullName | ForEach-Object {
    @{ path = [IO.Path]::GetRelativePath($runtime,$_.FullName).Replace('\','/'); size = $_.Length; sha256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
})
[IO.File]::WriteAllText((Join-Path $work 'runtime-manifest.json'), (@{schema=1; java='Microsoft OpenJDK 17.0.20'; runtime='windows-appcontainer-2'; fixtureChecks=$true; inputs=$inputs; files=$files} | ConvertTo-Json -Depth 5))
Write-Output 'Built the sandboxed Windows APK compatibility runtime. Signed first-party offline and isolation checks passed; no third-party source was contacted.'
