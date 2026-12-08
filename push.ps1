[CmdletBinding()]
param(
    [string]$Branch = "main"
)

$ErrorActionPreference = "Stop"

# Uses the normal git credential helper (Git Credential Manager / `gh auth setup-git`).
# The token is never put in the URL, so it can't show up in process lists or logs.
git push origin "HEAD:$Branch"
if ($LASTEXITCODE -ne 0) {
    throw "git push fallo con codigo $LASTEXITCODE"
}

Write-Host "Push OK a origin/$Branch"
