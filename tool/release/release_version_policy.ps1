# Pure numbering policy only. Importing this file never contacts GitHub,
# writes artifacts, creates tags, or changes publishing/review authority.
function Get-TetoReleaseRepositoryForTag {
    param([string]$Tag)

    if ($Tag -cmatch '^v[12]\.\d+\.\d+$') {
        return 'LindersOSX/TetoTV-Beta'
    }
    if ($Tag -cmatch '^v(?:1\.(?:0|[1-9][0-9]{0,4})|0\.[1-9][0-9]{0,4})$' -and
        [int]($Tag.Split('.')[1]) -le 65535) {
        return 'LindersOSX/TetoTV-Public'
    }
    throw 'Release tag must be canonical Public v1.x/pre-launch v0.x or Beta v1.x.y/legacy v2.x.y.'
}

function Test-TetoBetaVersionNumberingTransition {
    param(
        [string]$LatestTag,
        [long]$LatestBuildCode,
        [string]$CandidateVersion,
        [long]$CandidateBuildCode
    )

    if ($LatestTag -cnotmatch '^v2\.\d+\.\d+$') { return $false }
    if ($CandidateVersion -cnotmatch '^1\.\d+\.\d+$') { return $false }
    # A legacy feed must first publish the transition build; its users cannot
    # discover a 1.x tag using the older updater. Build metadata is mandatory
    # for this exception, and Android's monotonic code still wins.
    if ([version]$LatestTag.Substring(1) -lt [version]'2.0.79') { return $false }
    if ($LatestBuildCode -lt 410056) { return $false }
    if ($CandidateBuildCode -lt 410057) { return $false }
    return $CandidateBuildCode -gt $LatestBuildCode
}

function Test-TetoRetainedBetaBridgeLatest {
    param(
        [string]$LatestTag,
        [long]$LatestBuildCode,
        [string]$CandidateVersion,
        [long]$CandidateBuildCode
    )
    # Narrow exception for the approved temporary bridge, not arbitrary old
    # releases or another repository/channel. It never authorizes publication.
    if ($LatestTag -cne 'v2.0.80' -or $LatestBuildCode -ne 410060) { return $false }
    if ($CandidateVersion -cnotmatch '^1\.\d+\.\d+$') { return $false }
    if ([version]$CandidateVersion -lt [version]'1.0.81') { return $false }
    return $CandidateBuildCode -gt $LatestBuildCode
}
