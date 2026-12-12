<#
.SYNOPSIS
    Relatório de saúde do Active Directory em HTML (somente leitura).

.DESCRIPTION
    Coleta, para todos os controladores de domínio do domínio atual:
      - Lista de DCs, site, sistema operacional e detentores das funções FSMO
      - Última replicação e falhas por parceiro (Get-ADReplicationPartnerMetadata)
      - Testes essenciais do dcdiag (Connectivity, Advertising, Services,
        SysVolCheck, Replications)
      - Diferença de horário de cada DC em relação à máquina que executa o script
      - Estado da replicação do SYSVOL via DFSR
    e gera um único arquivo HTML com o resultado.

    O script NÃO altera nada no ambiente.

.PARAMETER OutputPath
    Caminho do relatório HTML. Padrão: %TEMP%\ad-health-<data>.html

.PARAMETER MaxReplicationAgeHours
    Idade máxima aceitável da última replicação bem-sucedida. Padrão: 24.

.PARAMETER MaxTimeOffsetSeconds
    Diferença de horário máxima aceitável. Padrão: 60 (o Kerberos falha a partir de 300).

.EXAMPLE
    .\Get-ADHealthReport.ps1

.EXAMPLE
    .\Get-ADHealthReport.ps1 -OutputPath C:\Relatorios\ad.html -MaxReplicationAgeHours 6

.NOTES
    Autor : Wagner Silva
    Requer: módulo ActiveDirectory (RSAT), dcdiag e w32tm; executar com conta
            que tenha leitura no domínio e acesso WMI/CIM aos DCs.
    Teste em laboratório antes de usar em produção.
#>
#Requires -Modules ActiveDirectory
[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path $env:TEMP ("ad-health-{0:yyyyMMdd-HHmm}.html" -f (Get-Date))),
    [int]$MaxReplicationAgeHours = 24,
    [int]$MaxTimeOffsetSeconds = 60
)

Set-StrictMode -Version Latest
Import-Module ActiveDirectory

function Get-Status([bool]$Ok) { if ($Ok) { 'OK' } else { 'FALHA' } }

$forest = Get-ADForest
$domain = Get-ADDomain
$dcs    = @(Get-ADDomainController -Filter * | Sort-Object Site, Name)
Write-Verbose "Domínio $($domain.DNSRoot): $($dcs.Count) DC(s) encontrados."

# ---------- 1. Controladores e FSMO ----------
$fsmo = [ordered]@{
    'Schema Master'         = $forest.SchemaMaster
    'Domain Naming Master'  = $forest.DomainNamingMaster
    'PDC Emulator'          = $domain.PDCEmulator
    'RID Master'            = $domain.RIDMaster
    'Infrastructure Master' = $domain.InfrastructureMaster
}
$dcTable = $dcs | Select-Object Name, Site, IPv4Address, OperatingSystem,
    @{ n = 'GC';   e = { $_.IsGlobalCatalog } },
    @{ n = 'RODC'; e = { $_.IsReadOnly } }

# ---------- 2. Replicação ----------
$limit = (Get-Date).AddHours(-$MaxReplicationAgeHours)
$replication = foreach ($dc in $dcs) {
    try {
        Get-ADReplicationPartnerMetadata -Target $dc.HostName -Scope Server -ErrorAction Stop |
            ForEach-Object {
                $partner = (($_.Partner -split ',')[1]) -replace '^CN='
                $ok = ($_.LastReplicationResult -eq 0) -and ($_.LastReplicationSuccess -gt $limit)
                [pscustomobject]@{
                    Status          = Get-Status $ok
                    Servidor        = $dc.Name
                    Parceiro        = $partner
                    Particao        = $_.Partition
                    UltimoSucesso   = $_.LastReplicationSuccess
                    UltimoResultado = $_.LastReplicationResult
                    FalhasSeguidas  = $_.ConsecutiveReplicationFailures
                }
            }
    } catch {
        [pscustomobject]@{
            Status = 'FALHA'; Servidor = $dc.Name; Parceiro = '(sem resposta)'; Particao = ''
            UltimoSucesso = $null; UltimoResultado = $_.Exception.Message; FalhasSeguidas = $null
        }
    }
}

# ---------- 3. dcdiag ----------
# Aceita saída em inglês e em português.
$tests = 'Connectivity', 'Advertising', 'Services', 'SysVolCheck', 'Replications'
$dcdiag = foreach ($dc in $dcs) {
    $dcdiagArgs = @("/s:$($dc.HostName)") + ($tests | ForEach-Object { "/test:$_" })
    $out = & dcdiag.exe @dcdiagArgs 2>&1 | Out-String
    foreach ($t in $tests) {
        $passed = $out -match "(passed test|passou no teste)\s+$t\b"
        $failed = $out -match "(failed test|falhou no teste)\s+$t\b"
        [pscustomobject]@{
            Status   = if ($failed) { 'FALHA' } elseif ($passed) { 'OK' } else { 'AVISO' }
            Servidor = $dc.Name
            Teste    = $t
        }
    }
}

# ---------- 4. Horário ----------
$time = foreach ($dc in $dcs) {
    $line = & w32tm.exe /stripchart /computer:$($dc.HostName) /samples:1 /dataonly 2>&1 |
        Select-String -Pattern '([+-]\d+[\.,]\d+)s' | Select-Object -Last 1
    if ($line) {
        $raw    = $line.Matches[0].Groups[1].Value -replace ',', '.'
        $offset = [math]::Round([double]::Parse($raw, [Globalization.CultureInfo]::InvariantCulture), 3)
        [pscustomobject]@{
            Status            = Get-Status ([math]::Abs($offset) -le $MaxTimeOffsetSeconds)
            Servidor          = $dc.Name
            DiferencaSegundos = $offset
            Referencia        = $env:COMPUTERNAME
        }
    } else {
        [pscustomobject]@{ Status = 'AVISO'; Servidor = $dc.Name; DiferencaSegundos = $null; Referencia = 'sem resposta' }
    }
}

# ---------- 5. SYSVOL (DFSR) ----------
$dfsrStates = @{ 0 = 'Não inicializado'; 1 = 'Inicializado'; 2 = 'Sincronização inicial';
                 3 = 'Recuperação automática'; 4 = 'Normal'; 5 = 'Em erro' }
$sysvol = foreach ($dc in $dcs) {
    try {
        $info = Get-CimInstance -ComputerName $dc.HostName -Namespace 'root\MicrosoftDFS' `
            -ClassName DfsrReplicatedFolderInfo -Filter "ReplicatedFolderName='SYSVOL Share'" -ErrorAction Stop
        [pscustomobject]@{
            Status   = Get-Status ($info.State -eq 4)
            Servidor = $dc.Name
            Estado   = $dfsrStates[[int]$info.State]
        }
    } catch {
        [pscustomobject]@{ Status = 'AVISO'; Servidor = $dc.Name; Estado = "Não consultado: $($_.Exception.Message)" }
    }
}

# ---------- Relatório HTML ----------
$all    = @($replication) + @($dcdiag) + @($time) + @($sysvol)
$falhas = @($all | Where-Object Status -eq 'FALHA').Count
$avisos = @($all | Where-Object Status -eq 'AVISO').Count
$resumo = if ($falhas) { "$falhas falha(s) e $avisos aviso(s)" } elseif ($avisos) { "Sem falhas, $avisos aviso(s)" } else { 'Tudo OK' }
$classe = if ($falhas) { 'bad' } elseif ($avisos) { 'warn' } else { 'good' }

function ConvertTo-Section($Title, $Data) {
    $html = $Data | ConvertTo-Html -Fragment -PreContent "<h2>$Title</h2>" | Out-String
    $html -replace '<td>OK</td>', '<td class="ok">OK</td>' `
          -replace '<td>FALHA</td>', '<td class="bad">FALHA</td>' `
          -replace '<td>AVISO</td>', '<td class="warn">AVISO</td>'
}

$css = @'
<style>
body{font-family:Segoe UI,Arial,sans-serif;margin:32px;color:#1b2430;background:#f6f8fa}
h1{margin:0 0 4px} h2{margin:32px 0 10px;font-size:18px}
.sub{color:#5b6875;margin-bottom:18px}
.badge{display:inline-block;padding:8px 14px;border-radius:8px;font-weight:600}
.badge.good{background:#dafbe1;color:#1a7f37}.badge.warn{background:#fff8c5;color:#7d4e00}.badge.bad{background:#ffebe9;color:#cf222e}
table{border-collapse:collapse;width:100%;background:#fff;font-size:13px}
th,td{border:1px solid #d8e0e8;padding:6px 10px;text-align:left}th{background:#eef2f6}
td.ok{color:#1a7f37;font-weight:600}td.bad{color:#cf222e;font-weight:600}td.warn{color:#9a6700;font-weight:600}
footer{margin-top:32px;color:#7a8896;font-size:12px}
</style>
'@

$fsmoHtml = ($fsmo.GetEnumerator() | ForEach-Object { [pscustomobject]@{ Funcao = $_.Key; Servidor = $_.Value } }) |
    ConvertTo-Html -Fragment -PreContent '<h2>Funções FSMO</h2>' | Out-String

$body = @"
<h1>Saúde do Active Directory</h1>
<div class="sub">Domínio <b>$($domain.DNSRoot)</b> · Floresta $($forest.Name) · Gerado em $(Get-Date -Format 'dd/MM/yyyy HH:mm') por $env:USERNAME em $env:COMPUTERNAME</div>
<span class="badge $classe">$resumo</span>
$(ConvertTo-Section 'Controladores de domínio' $dcTable)
$fsmoHtml
$(ConvertTo-Section "Replicação (limite: $MaxReplicationAgeHours h)" $replication)
$(ConvertTo-Section 'dcdiag' $dcdiag)
$(ConvertTo-Section "Horário (limite: $MaxTimeOffsetSeconds s)" $time)
$(ConvertTo-Section 'SYSVOL (DFSR)' $sysvol)
<footer>Get-ADHealthReport.ps1 · somente leitura · Wagner Silva</footer>
"@

ConvertTo-Html -Title "Saúde do AD - $($domain.DNSRoot)" -Head $css -Body $body |
    Out-File -FilePath $OutputPath -Encoding utf8

Write-Host "Relatório gerado: $OutputPath ($resumo)"
