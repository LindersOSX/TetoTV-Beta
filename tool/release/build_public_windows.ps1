[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^(?:0\.[1-9][0-9]{0,4}|1\.(?:0|[1-9][0-9]{0,4}))$')][string]$Version,
    [Parameter(Mandatory)][ValidateRange(1,999999999)][int]$BuildNumber,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$FlutterPath = 'flutter',
    [string]$NsisDirectory = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if ([int]($Version.Split('.')[1]) -gt 65535) { throw 'Windows version component exceeds 65535.' }
if (-not (Test-Path -LiteralPath $OutputDirectory -PathType Container)) {
    throw 'Create a new output directory before building.'
}
$previousVersion = $env:TETOTV_PUBLIC_VERSION
Push-Location $project
try {
    $env:TETOTV_PUBLIC_VERSION = $Version
    & $FlutterPath build windows --release "--build-name=${Version}.0" "--build-number=$BuildNumber"
    if ($LASTEXITCODE -ne 0) { throw 'Public Windows compilation failed.' }
    & (Join-Path $PSScriptRoot 'build_windows_package.ps1') -OutputDirectory $OutputDirectory `
        -Label release -PublicVersion $Version -PublicBuildNumber $BuildNumber -NsisDirectory $NsisDirectory
} finally {
    $env:TETOTV_PUBLIC_VERSION = $previousVersion
    Pop-Location
}
