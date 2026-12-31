[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ApprovalFile,
    [Parameter(Mandatory)][string]$SnapshotDirectory,
    [string[]]$Packages = @(),
    [string[]]$Types = @(),
    [switch]$TypeProbe
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$launcher = Join-Path $project 'build/windows-aniyomi/runtime/TetoAniyomiSandbox.exe'
$identities = @(Get-Content -LiteralPath $ApprovalFile -Raw | ConvertFrom-Json -AsHashtable)
foreach ($identity in $identities) {
    if ($Packages.Count -and $identity.packageName -notin $Packages) { continue }
    $hash = $identity.apkSha256
    if ($hash -notmatch '^[a-f0-9]{64}$') { throw 'Invalid imported snapshot identity.' }
    $apk = Join-Path $SnapshotDirectory "$hash.apk"
    if ((Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash.ToLowerInvariant() -cne $hash) { throw 'Snapshot hash mismatch.' }
    # Source code can run only in the native zero-capability AppContainer. No
    # controller/network broker is attached; an attempted HTTP call cannot go
    # anywhere and the native deadline terminates an unresponsive invocation.
    $start = [Diagnostics.ProcessStartInfo]::new($launcher)
    $start.ArgumentList.Add($apk); $start.ArgumentList.Add('10000')
    $start.UseShellExecute = $false; $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true; $start.RedirectStandardOutput = $true; $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::Start($start)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    try {
        $action = if ($TypeProbe) { 'offlineCompatibilityProbe' } else { 'execute' }
        $envelope = @{action=$action; kind=$identity.kind; identity=$identity; probeTypes=$Types; request=@{operation='sources'}}
        $bytes = [Text.Encoding]::UTF8.GetBytes(($envelope | ConvertTo-Json -Compress -Depth 12))
        $header = [BitConverter]::GetBytes([int]$bytes.Length); [Array]::Reverse($header)
        $process.StandardInput.BaseStream.Write($header)
        $process.StandardInput.BaseStream.Write($bytes)
        $process.StandardInput.BaseStream.Flush()
        $memory = [IO.MemoryStream]::new()
        $reading = $process.StandardOutput.BaseStream.CopyToAsync($memory)
        if (-not $process.WaitForExit(15000)) { $process.Kill($true); throw 'Offline probe exceeded the native deadline.' }
        $reading.GetAwaiter().GetResult() | Out-Null
        $output = $memory.ToArray(); $memory.Dispose()
        $summary = [ordered]@{package=$identity.packageName; exit=$process.ExitCode; elapsedMs=$watch.ElapsedMilliseconds}
        if ($output.Length -ge 6 -and $output.Length -le 2MB) {
            $size = $output[0]*16777216 + $output[1]*65536 + $output[2]*256 + $output[3]
            if ($size -gt 1 -and $size + 4 -le $output.Length) {
                $reply = [Text.Encoding]::UTF8.GetString($output,4,$size) | ConvertFrom-Json -AsHashtable
                if ($reply.type -eq 'http') { $summary.result='offline_network_required' }
                else {
                    $summary.ok=$reply.ok
                    if ($reply.ok) { $summary.sourceCount=@($reply.data.sources).Count }
                    else { foreach ($field in @('error','stage','cause')) { $summary[$field]=$reply[$field] } }
                    if ($reply.ContainsKey('offlineTypeProbe')) { $summary.offlineTypeProbe=$reply.offlineTypeProbe }
                    if ($Types.Count -and $reply.ContainsKey('offlineClassHeaders')) { $summary.offlineClassHeaders=$reply.offlineClassHeaders }
                }
            }
        }
        $summary | ConvertTo-Json -Compress -Depth 8
    } finally {
        if (-not $process.HasExited) { $process.Kill($true) }
        $process.Dispose()
    }
}
