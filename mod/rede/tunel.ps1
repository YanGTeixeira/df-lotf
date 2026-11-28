# Terra-media: Reinos (mod do Dwarf Fortress) - túnel TCP gratuito para a sala (v0.16, MP-05/MP-06).
# Roda o "bore" (https://github.com/ekzhang/bore, gratuito, sem conta): ele dá um endereço público
# (bore.pub:NNNNN) que repassa para a porta da sala neste PC. O endereço vai para tunel.json, ao lado deste
# arquivo; o mod lê e monta o código de convite. Deixe esta janela aberta enquanto jogarem.
#   powershell -ExecutionPolicy Bypass -File tunel.ps1 -Porta 27016 [-Bore C:\caminho\bore.exe]
param([int]$Porta = 27016, [string]$Bore = '', [string]$Servidor = 'bore.pub')

$saida = Join-Path $PSScriptRoot 'tunel.json'
function Gravar($dados) {
    $dados['quando'] = [DateTimeOffset]::Now.ToUnixTimeSeconds()
    $json = $dados | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($saida, $json, (New-Object Text.UTF8Encoding($false)))
}

if (-not $Bore) {
    $junto = Join-Path $PSScriptRoot 'bore.exe'
    if (Test-Path $junto) { $Bore = $junto }
    else { $c = Get-Command bore -ErrorAction SilentlyContinue; if ($c) { $Bore = $c.Source } }
}
if (-not $Bore -or -not (Test-Path $Bore)) {
    Gravar @{ ok = $false; erro = 'sem_bore'; porta = $Porta }
    Write-Host 'Nao achei o bore.exe.' -ForegroundColor Yellow
    Write-Host 'Baixe em https://github.com/ekzhang/bore/releases (arquivo ...x86_64-pc-windows-msvc.zip),'
    Write-Host "extraia o bore.exe para esta pasta: $PSScriptRoot  e rode de novo. Enter para fechar."
    [void](Read-Host); exit 1
}

Write-Host "Abrindo o tunel para a porta $Porta (deixe esta janela aberta)..." -ForegroundColor Cyan
& $Bore local $Porta --to $Servidor 2>&1 | ForEach-Object {
    $linha = "$_"
    Write-Host $linha
    if ($linha -match 'listening at ([^\s:]+):(\d+)') {
        Gravar @{ ok = $true; endereco = $Matches[1]; porta = [int]$Matches[2]; porta_local = $Porta }
        Write-Host "Endereco publico: $($Matches[1]):$($Matches[2]) - o codigo de convite ja aparece na sala." -ForegroundColor Green
    }
}
Gravar @{ ok = $false; erro = 'tunel_fechou'; porta = $Porta }
Write-Host 'O tunel fechou. Enter para sair.'; [void](Read-Host)
