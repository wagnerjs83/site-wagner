<#
.SYNOPSIS
    Relatório simples de saúde dos controladores de domínio (somente leitura).

.DESCRIPTION
    Para cada controlador de domínio (DC) do domínio atual, o script verifica:
      1. Se o DC responde na rede (ping)
      2. Se os serviços principais estão rodando: NTDS, DNS e Netlogon
      3. Quando foi a última replicação e se houve erro

    No final, gera um arquivo HTML com uma tabela de resultados.
    O script NÃO altera nada no ambiente.

.EXAMPLE
    .\Get-ADHealthReport.ps1

.EXAMPLE
    .\Get-ADHealthReport.ps1 -OutputPath C:\Temp\ad.html

.NOTES
    Autor : Wagner Silva
    Requer: Windows PowerShell 5.1 e o módulo ActiveDirectory (RSAT).
    Teste em laboratório antes de usar em produção.
#>
#Requires -Modules ActiveDirectory
param(
    [string]$OutputPath = "$env:TEMP\ad-health.html"
)

$resultado = @()

# Lista todos os controladores de domínio do domínio atual
$dcs = Get-ADDomainController -Filter *

foreach ($dc in $dcs) {
    $nome = $dc.HostName

    # 1. O DC responde na rede?
    $ping = Test-Connection -ComputerName $nome -Count 1 -Quiet

    # 2. Os serviços principais estão rodando?
    $servicos = foreach ($s in 'NTDS', 'DNS', 'Netlogon') {
        $svc = Get-Service -ComputerName $nome -Name $s -ErrorAction SilentlyContinue
        if ($svc.Status -eq 'Running') { "$s OK" } else { "$s PARADO" }
    }

    # 3. Última replicação com cada parceiro (LastReplicationResult 0 = sucesso)
    $replicacao = Get-ADReplicationPartnerMetadata -Target $nome -ErrorAction SilentlyContinue |
        ForEach-Object {
            $parceiro = ($_.Partner -split ',')[1] -replace 'CN=', ''
            if ($_.LastReplicationResult -eq 0) { "$parceiro OK ($($_.LastReplicationSuccess))" }
            else { "$parceiro ERRO $($_.LastReplicationResult)" }
        }

    $resultado += [pscustomobject]@{
        DC         = $nome
        Site       = $dc.Site
        Ping       = if ($ping) { 'OK' } else { 'FALHA' }
        Servicos   = $servicos -join ', '
        Replicacao = $replicacao -join '; '
    }
}

# Mostra na tela e gera o HTML
$resultado | Format-Table -AutoSize

$resultado | ConvertTo-Html -Title 'Saúde do AD' `
    -PreContent "<h1>Saúde do Active Directory</h1><p>Gerado em $(Get-Date)</p>" |
    Out-File -FilePath $OutputPath -Encoding UTF8

Write-Host "Relatório gerado: $OutputPath"
