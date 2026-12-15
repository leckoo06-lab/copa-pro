$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$projectRoot = Split-Path -Parent $PSScriptRoot
$publicUrl = 'https://copa-pro.leckoo06.workers.dev/'
$secureToken = $null
$tokenPointer = [IntPtr]::Zero

try {
    Write-Host ''
    Write-Host 'Copa Pro - atualizacao segura da Cloudflare' -ForegroundColor Cyan
    Write-Host 'O token nao sera exibido nem salvo no projeto.' -ForegroundColor DarkGray
    Write-Host ''

    $secureToken = Read-Host 'Cole o API Token da Cloudflare e pressione Enter' -AsSecureString
    $tokenPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureToken)
    $env:CLOUDFLARE_API_TOKEN = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($tokenPointer)

    Push-Location $projectRoot
    try {
        Write-Host ''
        Write-Host '1/3 Validando a conta autorizada...' -ForegroundColor Yellow
        & npx --yes wrangler@latest whoami
        if ($LASTEXITCODE -ne 0) {
            throw 'A Cloudflare recusou o token. Confira as permissoes e a validade.'
        }

        Write-Host ''
        Write-Host '2/3 Publicando o Worker copa-pro...' -ForegroundColor Yellow
        & npx --yes wrangler@latest deploy
        if ($LASTEXITCODE -ne 0) {
            throw 'O deploy da Cloudflare falhou.'
        }

        Write-Host ''
        Write-Host '3/3 Verificando a versao publica...' -ForegroundColor Yellow
        $cacheBuster = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $response = Invoke-WebRequest -Uri "$publicUrl`?deploy_check=$cacheBuster" -UseBasicParsing
        if ($response.StatusCode -ne 200) {
            throw "O site respondeu HTTP $($response.StatusCode)."
        }
        if ($response.Content -notmatch 'copa-pro-turnstile.js') {
            throw 'O endereco respondeu, mas ainda nao apresenta a marca da versao final.'
        }

        Write-Host ''
        Write-Host 'PUBLICACAO CONCLUIDA' -ForegroundColor Green
        Write-Host $publicUrl -ForegroundColor Cyan
        Write-Host 'O token foi usado somente nesta execucao.' -ForegroundColor DarkGray
    }
    finally {
        Pop-Location
    }
}
catch {
    Write-Host ''
    Write-Host 'A publicacao nao foi concluida:' -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}
finally {
    Remove-Item Env:CLOUDFLARE_API_TOKEN -ErrorAction SilentlyContinue
    if ($tokenPointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($tokenPointer)
    }
    $secureToken = $null
}
