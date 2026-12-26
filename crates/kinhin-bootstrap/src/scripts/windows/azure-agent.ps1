$agent = '{{folder}}'
# An agent in the image saves every job this download, and GitHub's limit of 60 such questions an hour.
if (-not (Test-Path -LiteralPath (Join-Path $agent 'bin\Agent.Listener.exe'))) {
    $archive = 'vsts-agent-win-x64-{{version}}.zip'
    # Microsoft publishes the digests in a table of the release notes.
    $notes = 'https://api.github.com/repos/microsoft/azure-pipelines-agent/releases/tags/v{{version}}'
    $release = Invoke-RestMethod -UseBasicParsing -Uri $notes
    $digest = ''
    if ($release.body -match ([regex]::Escape($archive) + '\) \| ([0-9a-fA-F]{64})')) { $digest = $Matches[1] }
    $url = "https://download.agent.dev.azure.com/agent/{{version}}/$archive"
    Install-Release 'the Azure Pipelines agent {{version}}' $url $digest $agent
}
