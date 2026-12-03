[CmdletBinding()]
param(
    [string]$Repo = "holomdev/BuffBless",
    [string]$Branch = "main"
)

$ErrorActionPreference = "Stop"

$token = (gh auth token).Trim()
if (-not $token) {
    throw "gh no esta autenticado. Corre: gh auth login"
}

$env:GIT_TERMINAL_PROMPT = "0"
$url = "https://x-access-token:$token@github.com/$Repo.git"

git -c credential.helper= -c http.sslBackend=openssl push $url "HEAD:$Branch"
if ($LASTEXITCODE -ne 0) {
    throw "git push fallo con codigo $LASTEXITCODE"
}

git -c credential.helper= -c http.sslBackend=openssl fetch $url "+refs/heads/${Branch}:refs/remotes/origin/${Branch}"
if ($LASTEXITCODE -ne 0) {
    throw "git fetch fallo con codigo $LASTEXITCODE"
}

git remote set-url origin "https://github.com/$Repo.git"
Write-Host "Push OK a https://github.com/$Repo ($Branch)"
