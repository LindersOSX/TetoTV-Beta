[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$runtime = Join-Path $project 'build/windows-aniyomi/runtime'
Copy-Item -LiteralPath (Join-Path $project 'build/windows-aniyomi/sandbox/Release/TetoAniyomiSandbox.exe') -Destination $runtime
function Exchange([string]$kind, [hashtable]$envelope, [int]$budget = 30000) {
    $start = [Diagnostics.ProcessStartInfo]::new((Join-Path $runtime 'TetoAniyomiSandbox.exe'))
    $fixture = Join-Path $project "android/app/src/androidTest/assets/aniyomi-fixture-$kind.apk"
    $start.ArgumentList.Add($fixture); $start.ArgumentList.Add("$budget")
    $start.UseShellExecute = $false; $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    try {
        $text = [Text.Encoding]::UTF8.GetBytes(($envelope | ConvertTo-Json -Compress -Depth 15))
        $length = [BitConverter]::GetBytes([int]$text.Length); [Array]::Reverse($length)
        $process.StandardInput.BaseStream.Write($length); $process.StandardInput.BaseStream.Write($text); $process.StandardInput.BaseStream.Flush()
        $memory = [IO.MemoryStream]::new()
        $reading = $process.StandardOutput.BaseStream.CopyToAsync($memory)
        if (-not $process.WaitForExit($budget + 10000)) { $process.Kill($true); throw 'Launcher deadline failed' }
        $reading.GetAwaiter().GetResult() | Out-Null
        if ($process.ExitCode -ne 0) { throw "Sandbox launcher failed at stage $($process.ExitCode)" }
        $bytes = $memory.ToArray(); $memory.Dispose()
        if ($bytes.Length -lt 6 -or $bytes.Length -gt 192KB + 4) { throw 'Invalid fixture protocol' }
        $size = $bytes[0]*16777216 + $bytes[1]*65536 + $bytes[2]*256 + $bytes[3]
        if ($size -ne $bytes.Length - 4) { throw 'Invalid frame length' }
        return [Text.Encoding]::UTF8.GetString($bytes,4,$size) | ConvertFrom-Json -AsHashtable
    } finally { $process.Dispose() }
}
foreach ($kind in @('anime','manga')) {
    $inspection = Exchange $kind @{action='inspect'; kind=$kind}
    if (-not $inspection.ok) { throw "First-party $kind APK inspection failed: $($inspection | ConvertTo-Json -Compress -Depth 6)" }
    $identity = $inspection.data
    $sources = Exchange $kind @{action='execute'; kind=$kind; identity=$identity; request=@{operation='sources'}}
    if (-not $sources.ok -or $sources.data.sources.Count -ne 1) { throw "First-party $kind source API failed: $($sources | ConvertTo-Json -Compress -Depth 8)" }
    $sourceId = $sources.data.sources[0].id
    $result = Exchange $kind @{action='execute'; kind=$kind; identity=$identity; request=@{operation='search'; sourceId=$sourceId; page=1; query='quickjs'}}
    if (-not $result.ok -or $result.data.items.Count -ne 1) { throw "First-party $kind search failed: $($result | ConvertTo-Json -Compress -Depth 8)" }
    Write-Output "PASS $kind signed APK inspection, DEX conversion, source discovery and offline search inside verified AppContainer"
    if ($kind -eq 'anime') {
        $sentinel = Join-Path $project ('build/windows-aniyomi/private-sentinel-' + [Guid]::NewGuid().ToString('N') + '.bin')
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
        try {
            [IO.File]::WriteAllBytes($sentinel, [byte[]]@(17,83,42))
            $listener.Start()
            $reachable = [Net.Sockets.TcpClient]::new()
            try {
                $reachable.Connect([Net.IPAddress]::Loopback, $listener.LocalEndpoint.Port)
                $accepted = $listener.AcceptTcpClient(); $accepted.Dispose()
            } finally { $reachable.Dispose() }
            $probe = Exchange $kind @{action='isolationProbe'; kind=$kind; sentinel=$sentinel; port=$listener.LocalEndpoint.Port}
            if (-not $probe.ok -or -not $probe.data.hostFileDenied -or -not $probe.data.directNetworkDenied -or $listener.Pending()) { throw "AppContainer file/network isolation failed: $($probe | ConvertTo-Json -Compress -Depth 4), accepted=$($listener.Pending())" }
            Write-Output 'PASS host-private file access and direct loopback connections denied by Windows'
        } finally { $listener.Stop(); if (Test-Path -LiteralPath $sentinel) { Remove-Item -LiteralPath $sentinel } }
        $watch = [Diagnostics.Stopwatch]::StartNew()
        try {
            Exchange $kind @{action='execute'; kind=$kind; identity=$identity; request=@{operation='search'; sourceId=$sourceId; page=1; query='hang'}} 1500 | Out-Null
            throw 'Hung provider was not killed'
        } catch {
            if ($_.Exception.Message -notmatch 'stage 28' -or $watch.ElapsedMilliseconds -gt 10000) { throw }
        }
        Write-Output 'PASS hung provider terminated at native deadline'
    }
}
