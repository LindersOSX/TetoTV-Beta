[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
$runtime = Join-Path $project 'build/windows-aniyomi/runtime'
$state = Join-Path $project ('build/windows-aniyomi/control-fixture-' + [Guid]::NewGuid().ToString('N') + '/windows-aniyomi')
$script:sequence = 0
$script:responses = @{}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class TetoFixtureJob {
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr CreateJobObject(IntPtr attributes, string name);
    [DllImport("kernel32.dll")] public static extern bool SetInformationJobObject(IntPtr job, int type, byte[] data, uint size);
    [DllImport("kernel32.dll")] public static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr handle);
}
'@
function Send([string]$method, [hashtable]$arguments) {
    $id = ++$script:sequence
    $bytes = [Text.Encoding]::UTF8.GetBytes((@{id=$id; method=$method; args=$arguments} | ConvertTo-Json -Compress -Depth 15))
    $length = [BitConverter]::GetBytes([int]$bytes.Length); [Array]::Reverse($length)
    $script:fixtureProcess.StandardInput.BaseStream.Write($length)
    $script:fixtureProcess.StandardInput.BaseStream.Write($bytes)
    $script:fixtureProcess.StandardInput.BaseStream.Flush()
    return $id
}
function Receive([int]$id) {
    while (-not $script:responses.ContainsKey($id)) {
        $header = [byte[]]::new(4)
        $reading = $script:fixtureProcess.StandardOutput.BaseStream.ReadExactlyAsync($header).AsTask()
        if (-not $reading.Wait(35000)) { throw 'Controller response deadline failed' }
        $size = $header[0]*16777216 + $header[1]*65536 + $header[2]*256 + $header[3]
        if ($size -lt 2 -or $size -gt 29MB) { throw 'Controller response size failed' }
        $bytes = [byte[]]::new($size)
        $reading = $script:fixtureProcess.StandardOutput.BaseStream.ReadExactlyAsync($bytes).AsTask()
        if (-not $reading.Wait(10000)) { throw 'Controller frame deadline failed' }
        $response = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json -AsHashtable
        $script:responses[[int]$response.id] = $response
    }
    $result = $script:responses[$id]; $script:responses.Remove($id)
    return $result
}
function Call([string]$method, [hashtable]$arguments = @{}) {
    $response = Receive (Send $method $arguments)
    if (-not $response.ok) { throw "Controller $method failed: $($response | ConvertTo-Json -Compress -Depth 5)" }
    return $response.data
}
function OpenController {
    $start = [Diagnostics.ProcessStartInfo]::new((Join-Path $runtime 'java/bin/java.exe'))
    foreach ($arg in @('-Xmx384m','-XX:+DisableAttachMechanism','-XX:-UsePerfData','-cp', ((Join-Path $runtime 'tetotv-extension-host.jar')+';'+(Join-Path $runtime 'lib/*')), 'dev.animetv.anime_tv.aniyomi.WindowsControlHost')) { $start.ArgumentList.Add($arg) }
    $start.UseShellExecute=$false; $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$true; $start.RedirectStandardOutput=$true; $start.RedirectStandardError=$true
    $script:fixtureProcess = [Diagnostics.Process]::Start($start)
    # Mirror the app's outer kill-on-close job, proving the AppContainer's
    # nested one-process job still works. This handle owns only our fixture PID.
    $script:fixtureJob = [TetoFixtureJob]::CreateJobObject([IntPtr]::Zero, $null)
    $limits = [byte[]]::new(144)
    [BitConverter]::GetBytes([uint32]0x2008).CopyTo($limits,16)
    [BitConverter]::GetBytes([uint32]8).CopyTo($limits,40)
    if ($script:fixtureJob -eq [IntPtr]::Zero -or -not [TetoFixtureJob]::SetInformationJobObject($script:fixtureJob,9,$limits,144) -or -not [TetoFixtureJob]::AssignProcessToJobObject($script:fixtureJob,$script:fixtureProcess.Handle)) { throw 'Fixture parent Job Object failed' }
    Call 'initialize' @{root=$state} | Out-Null
    Call 'configure' @{enabled=$true; revokeApprovals=$false} | Out-Null
}
function CloseController {
    $script:fixtureProcess.StandardInput.Close()
    if (-not $script:fixtureProcess.WaitForExit(5000)) { $script:fixtureProcess.Kill($true); throw 'Controller EOF cleanup failed' }
    $script:fixtureProcess.Dispose()
    [TetoFixtureJob]::CloseHandle($script:fixtureJob) | Out-Null
}
OpenController
try {
    $firstSource = $null; $animeIdentity = $null
    foreach ($kind in @('anime','manga')) {
        $apk = Join-Path $project "android/app/src/androidTest/assets/aniyomi-fixture-$kind.apk"
        $inspection = Call 'inspect' @{path=$apk; kind=$kind}
        $identity = Call 'approve' @{inspectionId=$inspection.inspectionId}
        $sources = Call 'request' @{extensionId=$identity.extensionId; operation='sources'; requestId=1000+$script:sequence}
        $source = $sources.sources[0].id
        $search = Call 'request' @{extensionId=$identity.extensionId; operation='search'; sourceId=$source; query='quickjs'; page=1; requestId=1000+$script:sequence}
        if ($search.items.Count -ne 1) { throw 'Controller source search failed' }
        if ($kind -eq 'manga') {
            $chapters = Call 'request' @{extensionId=$identity.extensionId; operation='chapters'; sourceId=$source; url='/fixture'; requestId=1000+$script:sequence}
            $pages = Call 'request' @{extensionId=$identity.extensionId; operation='pages'; sourceId=$source; url=$chapters.chapters[0].url; requestId=1000+$script:sequence; timeoutMs=25000}
            if ($pages.pages.Count -ne 1 -or -not $pages.pages[0].ContainsKey('imageCapability') -or $pages.pages[0].ContainsKey('url') -or $pages.pages[0].ContainsKey('headers')) { throw 'Opaque page image policy failed' }
        } else {
            $firstSource=$source; $animeIdentity=$identity
            $episodes = Call 'request' @{extensionId=$identity.extensionId; operation='episodes'; sourceId=$source; url='/series'; requestId=1000+$script:sequence}
            $videos = Call 'request' @{extensionId=$identity.extensionId; operation='videos'; sourceId=$source; url=$episodes.chapters[0].url; requestId=1000+$script:sequence}
            if ($episodes.chapters.Count -ne 1 -or $videos.videos.Count -ne 1 -or $videos.videos[0].ContainsKey('mpvArgs') -or $videos.videos[0].ContainsKey('ffmpegStreamArgs')) { throw 'Episode/video projection failed' }
        }
        Write-Output "PASS $kind controller approval, disposable worker, shared validation and result policies"
    }
    $export = @(Call 'exportExtensions')
    if ($export.Count -ne 2) { throw 'Extension export failed' }
    $prepared = Call 'prepareExtensions' @{extensions=$export}
    CloseController
    OpenController
    Call 'commitExtensions' @{token=$prepared.token} | Out-Null
    Call 'commitExtensions' @{token=$prepared.token} | Out-Null
    Call 'discardExtensions' @{token=$prepared.token} | Out-Null
    if ((Call 'list').extensions.Count -ne 2) { throw 'Restart approval recovery failed' }
    Write-Output 'PASS Android-format extension export/import with signature recheck, restart recovery and idempotent commit'
    $hang = Send 'request' @{extensionId=$animeIdentity.extensionId; operation='search'; sourceId=$firstSource; query='hang'; requestId=7788}
    Call 'cancel' @{requestId=7788} | Out-Null
    $cancelled = Receive $hang
    if ($cancelled.ok -or $cancelled.error -ne 'request_cancelled') { throw 'Targeted worker cancellation failed' }
    Call 'revoke' @{extensionId=$animeIdentity.extensionId} | Out-Null
    if ((Call 'list').extensions.Count -ne 1) { throw 'Approval revocation failed' }
    Write-Output 'PASS targeted cancellation and approval revocation'
} finally {
    if (-not $script:fixtureProcess.HasExited) { CloseController }
}
