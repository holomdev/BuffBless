[CmdletBinding()]
param(
    [string]$WowPath = $env:WOW_PATH,
    [switch]$Copy,
    [switch]$Remove
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($WowPath)) {
    throw "Indicá la ruta de WoW con -WowPath (ej: -WowPath 'C:\Path\To\WoW') o definí la variable de entorno WOW_PATH."
}

$src = $PSScriptRoot
$addons = Join-Path $WowPath "Interface\AddOns"
$dest = Join-Path $addons "BuffBless"

if (-not (Test-Path $WowPath)) {
    throw "No existe WoW en: $WowPath"
}

if (-not (Test-Path $addons)) {
    New-Item -ItemType Directory -Path $addons -Force | Out-Null
}

if ($Remove) {
    if (-not (Test-Path $dest)) {
        Write-Host "No existe: $dest"
        return
    }

    $item = Get-Item $dest -Force
    $isLink = [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)

    if ($isLink) {
        cmd /c rmdir "$dest" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "No se pudo borrar el junction (codigo $LASTEXITCODE)." }
        Write-Host "Junction eliminado: $dest"
    } else {
        Write-Warning "$dest es una carpeta real. No la borro automaticamente; borrala a mano si es una copia."
    }
    return
}

if (Test-Path $dest) {
    throw "Ya existe $dest. Usa -Remove (junction) o borra la copia a mano."
}

if ($Copy) {
    # Solo los archivos del addon (los que carga el .toc), no docs/, zips ni scripts.
    # Los .lua/.xml se leen del .toc para no olvidar archivos cuando se agregan.
    $tocFiles = Get-Content (Join-Path $src "BuffBless.toc") |
        Where-Object { $_ -and -not $_.StartsWith("#") } |
        ForEach-Object { $_.Trim() }
    $addonFiles = @("BuffBless.toc", "LICENSE") + $tocFiles
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    foreach ($file in $addonFiles) {
        Copy-Item -LiteralPath (Join-Path $src $file) -Destination $dest -Force
    }
    Write-Host "Copiado a: $dest"
} else {
    cmd /c mklink /J "$dest" "$src" | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "No se pudo crear el junction (codigo $LASTEXITCODE). Proba con -Copy."
    }
    Write-Host "Junction creado: $dest -> $src"
}

Write-Host ""
Write-Host "Siguiente:"
Write-Host "  1. Si WoW estaba abierto, cerralo y volve a entrar (o /reload si el addon ya estaba cargado)."
Write-Host "  2. En la pantalla de personajes, activa BuffBless en AddOns."
Write-Host "  3. En el juego: /bbl  y  /bbl scan"
