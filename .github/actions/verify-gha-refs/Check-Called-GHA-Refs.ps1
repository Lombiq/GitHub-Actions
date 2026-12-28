param(
    [String[]] $CalledRepoBaseIncludeList,
    [String[]] $PathIncludeList,
    [String[]] $FileIncludeList,
    [String] $ExpectedRef,
    [String] $GitHubRepository,
    [String] $GitHubRefName
)

$first = $true
$files = @()

if ($CalledRepoBaseIncludeList.Count -eq 0)
{
    Write-GitHub -Warning 'Check-Called-GHA-refs.ps1: CalledRepoBaseIncludeList is empty which is unexpected. If this was intentional, you can ignore this warning.'
    exit 0 # Nothing to check because array is empty.
}

$CalledRepoBaseIncludeList = $CalledRepoBaseIncludeList.ForEach({
    'uses:\s*(?<quote>[''"]?)' + [regex]::Escape($PSItem) + '[^\s@''"]*@(?<ref>[^\s''"]+)\k<quote>(?:\s+#.*)?\s*$'
})

while ($true)
{
    $mismatchRefs = @(
        @(Get-ChildItem -Path $PathIncludeList -Include $FileIncludeList -Force -Recurse) |
            Select-String -Pattern $CalledRepoBaseIncludeList |
            Where-Object { $PSItem.Matches[0].Groups['ref'].Value -cne $ExpectedRef }
    )

    if ($mismatchRefs.Count -eq 0)
    {
        break
    }

    if ($first)
    {
        Set-GitHubOutput 'has-files' 'true'

        Write-Output '> :warning: Warning :warning:' >> $env:GITHUB_STEP_SUMMARY
        Write-Output '> Your pull request branch may be outdated if you see errors for files you did not edit. Please merge the target branch to resolve these errors.' >> $env:GITHUB_STEP_SUMMARY

        Write-Output '' >> $env:GITHUB_STEP_SUMMARY

        "These called GitHub Actions and Workflows do not match expected ref '$ExpectedRef'." >> $env:GITHUB_STEP_SUMMARY
        $first = $false
    }

    foreach ($mismatch in $mismatchRefs)
    {
        $filename = $mismatch.RelativePath($PWD)
        $lineNumber = $mismatch.LineNumber
        $title = $mismatch.Line

        # The below statement won't work becuase actions/toolkit will not link to files that are not part of the commit.
        # See: https://github.com/actions/toolkit/issues/470
        # Write-Output "::error file=$filename,line=$lineNumber,title=$title::GHA Ref does not match '$ExpectedRef'"

        # As a workaround, link directly to file.
        "- <a href='https://github.com/$GitHubRepository/blob/$GitHubRefName/$filename#L$lineNumber'>$filename#L$lineNumber</a>" >> $env:GITHUB_STEP_SUMMARY
        # And write better log message.
        Write-GitHub "$filename#L$lineNumber - called GitHub Action does not match expected Ref '$ExpectedRef'."

        '```yaml' >> $env:GITHUB_STEP_SUMMARY
        $title >> $env:GITHUB_STEP_SUMMARY
        '```' >> $env:GITHUB_STEP_SUMMARY

        $refGroup = $mismatch.Matches[0].Groups['ref']
        $targetLine = $mismatch.Line.Remove($refGroup.Index, $refGroup.Length).Insert($refGroup.Index, $ExpectedRef)
        $content = @(Get-Content $filename)
        $content[$lineNumber - 1] = $targetLine
        $content > $filename

        $files += $filename
    }
}

if ($files.Count -gt 0)
{
    "Check Job Summary for more details on which GitHub Actions Refs do not match '$ExpectedRef'." > .gha-error
    Set-GitHubOutput 'artifact-path' (($files | Select-Object -Unique) -join [Environment]::NewLine)
}
