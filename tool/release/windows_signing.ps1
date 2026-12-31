# Opt-in only. Uses an existing Windows certificate-store key; never exports
# keys, accepts passwords, installs certificates or changes system trust.
function Assert-TetoSigningOptions {
    param([string]$Thumbprint, [string]$SignTool, [string]$TimestampUrl)
    if (-not $Thumbprint -and -not $SignTool -and -not $TimestampUrl) { return }
    if ($Thumbprint -notmatch '^[a-fA-F0-9]{40}$' -or -not [IO.Path]::IsPathFullyQualified($SignTool) -or
        -not (Test-Path -LiteralPath $SignTool -PathType Leaf)) {
        throw 'Signing requires a certificate thumbprint and the absolute Windows SDK SignTool path.'
    }
    $endpoint = $null
    if (-not [Uri]::TryCreate($TimestampUrl, [UriKind]::Absolute, [ref]$endpoint) -or
        $endpoint.Scheme -notin @('http', 'https') -or -not $endpoint.Host -or $endpoint.UserInfo -or $endpoint.Fragment) {
        throw 'Supply your certificate issuer-approved RFC 3161 timestamp URL.'
    }
}

function Invoke-TetoSignArtifact {
    param([string]$File, [string]$Thumbprint, [string]$SignTool, [string]$TimestampUrl)
    Assert-TetoSigningOptions $Thumbprint $SignTool $TimestampUrl
    & $SignTool sign /sha1 $Thumbprint /s My /fd SHA256 /tr $TimestampUrl /td SHA256 $File
    if ($LASTEXITCODE -ne 0) { throw 'Authenticode signing failed. No release metadata was generated.' }
    & $SignTool verify /pa /all /tw $File
    if ($LASTEXITCODE -ne 0) { throw 'The signature or timestamp did not verify.' }
    $signature = Get-AuthenticodeSignature -LiteralPath $File
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Thumbprint -ine $Thumbprint -or
        $null -eq $signature.TimeStamperCertificate) {
        throw 'The artifact does not have the requested trusted, timestamped signature.'
    }
}
