# Terra-media: Reinos (mod do Dwarf Fortress) - abre a porta da sala no roteador por UPnP (v0.16, MP-05/MP-06).
# Usa só a API do próprio Windows (HNetCfg.NATUPnP): não instala nada e não fala com nenhum servidor da internet.
# O resultado vai para upnp.json, ao lado deste arquivo; o mod lê e monta o código de convite sozinho.
#   Abrir:  powershell -ExecutionPolicy Bypass -File abrir_porta.ps1 -Porta 27016
#   Fechar: powershell -ExecutionPolicy Bypass -File abrir_porta.ps1 -Porta 27016 -Fechar
param([int]$Porta = 27016, [switch]$Fechar)

$saida = Join-Path $PSScriptRoot 'upnp.json'
function Gravar($dados) {
    $dados['quando'] = [DateTimeOffset]::Now.ToUnixTimeSeconds()
    $json = $dados | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($saida, $json, (New-Object Text.UTF8Encoding($false)))
}

# IP desta máquina na rede local (a interface com gateway padrão)
$ipLocal = $null
try {
    $ipLocal = (Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -ne $null -and $_.NetAdapter.Status -eq 'Up' } |
        Select-Object -First 1).IPv4Address.IPAddress
} catch { }
if (-not $ipLocal) {
    $ipLocal = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
        Select-Object -First 1).IPAddress
}

try {
    $upnp = New-Object -ComObject HNetCfg.NATUPnP
    $mapas = $upnp.StaticPortMappingCollection
} catch { $mapas = $null }

if ($mapas -eq $null) {
    Gravar @{ ok = $false; erro = 'sem_upnp'; ip_local = $ipLocal; porta = $Porta }
    Write-Host 'O roteador nao respondeu ao UPnP (desligado no roteador ou nao suportado).' -ForegroundColor Yellow
    Write-Host 'Use o tunel gratuito ou abra a porta a mao. Enter para fechar.'; [void](Read-Host); exit 1
}

if ($Fechar) {
    try { $mapas.Remove($Porta, 'TCP') } catch { }
    Gravar @{ ok = $false; erro = 'fechada'; ip_local = $ipLocal; porta = $Porta }
    Write-Host "Porta $Porta fechada no roteador." -ForegroundColor Green
    Start-Sleep -Seconds 3; exit 0
}

try {
    try { $mapas.Remove($Porta, 'TCP') } catch { }
    [void]$mapas.Add($Porta, 'TCP', $Porta, $ipLocal, $true, 'Terra-media DF')
    $mapa = $null
    foreach ($m in $mapas) { if ($m.ExternalPort -eq $Porta -and $m.Protocol -eq 'TCP') { $mapa = $m } }
    $ipPublico = if ($mapa) { $mapa.ExternalIPAddress } else { $null }
    Gravar @{ ok = $true; ip_publico = $ipPublico; ip_local = $ipLocal; porta = $Porta }
    Write-Host "Porta $Porta aberta: $ipPublico -> $ipLocal" -ForegroundColor Green
    Write-Host 'Pode voltar ao Dwarf Fortress: o codigo de convite ja aparece na sala.'
    Start-Sleep -Seconds 5
} catch {
    Gravar @{ ok = $false; erro = 'recusado'; detalhe = "$($_.Exception.Message)"; ip_local = $ipLocal; porta = $Porta }
    Write-Host "O roteador recusou abrir a porta: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host 'Enter para fechar.'; [void](Read-Host); exit 1
}
