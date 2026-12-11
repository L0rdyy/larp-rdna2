<#
.SYNOPSIS
    Calcula as métricas de docs/rdna2/BENCHMARKS.md §4 a partir de CSVs do
    PresentMon 2.3.1 (esquema padrão, sem --v2_metrics). Somente leitura.

.DESCRIPTION
    Lê os CSVs indicados e escreve um objeto por arquivo (ou, com -Summary,
    um por ensaio/cenário/braço, com mediana e intervalo). Não inicia
    processos, não abre o jogo nem o larp.exe e não altera os CSVs; só
    escreve um arquivo se -OutCsv for passado.

    Definições (BENCHMARKS.md §4, todas em ms, a unidade do CSV):
      - Processo: linhas com Application = -Process (larp.exe).
      - Swap chain: a de maior número de linhas (presents); as outras são
        contadas e ignoradas. PresentMode diferente dentro dela é avisado.
      - Janela: opcionalmente recortada por -From/-Until (TimeInSeconds em
        segundos, ou TimeInDateTime em data e hora local; um horário com Z
        ou fuso é convertido para o local).
      - FPS de apresentação = 1000 * N / soma(MsBetweenPresents), sobre as
        linhas com MsBetweenPresents numérico e > 0.
      - Frame exibido = MsUntilDisplayed numérico (não NA).
      - Série exibida = MsBetweenDisplayChange numérico (> 0) das linhas
        exibidas, EXCLUÍDA a primeira linha exibida da janela, mesmo quando
        o intervalo dela é numérico (ele começou antes da janela).
      - FPS exibido = 1000 * N_exib / soma(série exibida).
      - % descartados = linhas com MsUntilDisplayed = NA / total de linhas.
      - 1% low = 1000 / média dos k maiores intervalos da série exibida,
        k = max(1, teto(N * 0,01)); 0,1% low igual com 0,001.
      - P95/P99 = percentil por posição mais próxima (nearest-rank) da série
        exibida em ordem crescente: elemento teto(p/100 * N).
      - Travamentos = intervalos da série exibida > 100 ms e > 250 ms, por
        minuto de janela. A janela vale, nesta ordem: -WindowSeconds; o
        recorte -From/-Until (fim - início); a duração do cenário pelo nome
        do arquivo (B 60 s, C 120 s, D 90 s, E 3000 s); o intervalo entre o
        primeiro e o último present da swap chain.

    Nome dos arquivos (roteiro da etapa A, docs/rdna2/STAGE_A_RUNBOOK.md §3):
    <data>_<ensaio>_<cenário>_<braço>_r<n>.csv. Fora desse padrão o arquivo
    é analisado, mas sem ensaio/cenário/braço e sem janela pelo nome.

.EXAMPLE
    .\tools\rdna2\analyze-presentmon.ps1 P:\larp-bench\2026-12-14\csv\*.csv -OutCsv P:\larp-bench\2026-12-14\metricas.csv

.EXAMPLE
    .\tools\rdna2\analyze-presentmon.ps1 P:\larp-bench\2026-12-14\csv\*_A1_C_base_r*.csv -Summary

.EXAMPLE
    # Cenário A: recorte até o marcador do play.log (horário UTC com Z).
    .\tools\rdna2\analyze-presentmon.ps1 P:\larp-bench\2026-12-14\csv\2026-12-14_A1_A_base_r1.csv -Until 2026-12-14T17:22:05.123456Z
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string[]] $Path,
    [string] $Process = 'larp.exe',
    [string] $From,
    [string] $Until,
    [double] $WindowSeconds = 0,
    [string] $OutCsv,
    [switch] $Summary
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$Inv = [System.Globalization.CultureInfo]::InvariantCulture

# Duração da janela medida por cenário (BENCHMARKS.md §6).
$ScenarioWindow = @{ 'B' = 60.0; 'C' = 120.0; 'D' = 90.0; 'E' = 3000.0 }
$StemPattern = '^(?<data>\d{4}-\d{2}-\d{2})_(?<ensaio>A\d)_(?<cenario>[A-E])_(?<braco>.+)_r(?<rep>\d+)$'

function ConvertTo-Ms([string] $Text) {
    # 'NA' ou vazio: sem valor. O PresentMon escreve com ponto decimal.
    if ([string]::IsNullOrWhiteSpace($Text) -or $Text -eq 'NA') { return $null }
    return [double]::Parse($Text, [System.Globalization.NumberStyles]::Float, $Inv)
}

function ConvertFrom-PmDateTime([string] $Text) {
    # TimeInDateTime: 'aaaa-m-d h:mm:ss.nnnnnnnnn', horário local.
    $parts = $Text.Trim().Split('.')
    $base = [datetime]::ParseExact($parts[0], 'yyyy-M-d H:mm:ss', $Inv)
    if ($parts.Count -gt 1) {
        $ns = $parts[1].PadRight(9, '0').Substring(0, 9)
        $base = $base.AddTicks([long]([long]$ns / 100))
    }
    return $base
}

function ConvertTo-Bound([string] $Text, [bool] $IsDateTime) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    if ($IsDateTime) {
        # Com Z ou fuso: convertido para o local; sem fuso: já é local.
        return [DateTimeOffset]::Parse($Text, $Inv).LocalDateTime
    }
    return [double]::Parse($Text, [System.Globalization.NumberStyles]::Float, $Inv)
}

function Get-Median([double[]] $Values) {
    if ($Values.Count -eq 0) { return $null }
    $s = @($Values | Sort-Object)
    $m = [int][Math]::Floor($s.Count / 2)
    if ($s.Count % 2 -eq 1) { return [double]$s[$m] }
    return ([double]$s[$m - 1] + [double]$s[$m]) / 2.0
}

function Get-NearestRank([double[]] $Ascending, [double] $Percent) {
    if ($Ascending.Count -eq 0) { return $null }
    $rank = [int][Math]::Ceiling($Percent / 100.0 * $Ascending.Count)
    if ($rank -lt 1) { $rank = 1 }
    return $Ascending[$rank - 1]
}

function Get-Low([double[]] $Descending, [double] $Fraction) {
    if ($Descending.Count -eq 0) { return $null }
    $k = [int][Math]::Ceiling($Descending.Count * $Fraction)
    if ($k -lt 1) { $k = 1 }
    $sum = 0.0
    for ($i = 0; $i -lt $k; $i++) { $sum += $Descending[$i] }
    return 1000.0 / ($sum / $k)
}

function Get-Round($Value, [int] $Digits = 4) {
    if ($null -eq $Value) { return $null }
    return [Math]::Round([double]$Value, $Digits)
}

function Measure-PresentMonFile([string] $File) {
    $rows = @(Import-Csv -LiteralPath $File)
    $name = [System.IO.Path]::GetFileNameWithoutExtension($File)
    $warnings = New-Object System.Collections.Generic.List[string]
    if ($rows.Count -eq 0) { throw "$File : CSV vazio" }

    $columns = @($rows[0].PSObject.Properties | ForEach-Object { $_.Name })
    if (($columns -contains 'DisplayedTime') -and -not ($columns -contains 'MsBetweenDisplayChange')) {
        throw "$File : esquema --v2_metrics; use o esquema padrão do PresentMon 2.3.1 (BENCHMARKS.md §4)"
    }
    foreach ($c in 'Application', 'SwapChainAddress', 'PresentMode', 'AllowsTearing', 'MsBetweenPresents', 'MsBetweenDisplayChange', 'MsUntilDisplayed') {
        if (-not ($columns -contains $c)) { throw "$File : falta a coluna $c (não use --no_track_display nem --no_track_gpu)" }
    }
    $isDateTime = $columns -contains 'TimeInDateTime'
    $timeColumn = if ($isDateTime) { 'TimeInDateTime' } elseif ($columns -contains 'TimeInSeconds') { 'TimeInSeconds' } else { $null }
    if (($From -or $Until) -and -not $timeColumn) { throw "$File : sem coluna de tempo (TimeInSeconds/TimeInDateTime) para recortar" }

    # Processo.
    $proc = @($rows | Where-Object { $_.Application -ieq $Process })
    if ($proc.Count -eq 0) { throw "$File : nenhuma linha de $Process" }

    # Swap chain com mais presents.
    $groups = @($proc | Group-Object SwapChainAddress | Sort-Object Count -Descending)
    $chain = $groups[0].Name
    if ($groups.Count -gt 1) { $warnings.Add("$($groups.Count) swap chains; usada $chain ($($groups[0].Count) de $($proc.Count) linhas)") }
    $sel = @($groups[0].Group)

    # Tempo de cada linha (na ordem do arquivo, que é a dos presents).
    $times = $null
    if ($timeColumn) {
        $times = New-Object 'System.Collections.Generic.List[object]'
        foreach ($r in $sel) {
            if ($isDateTime) { $times.Add((ConvertFrom-PmDateTime $r.TimeInDateTime)) } else { $times.Add((ConvertTo-Ms $r.TimeInSeconds)) }
        }
    }

    # Recorte da janela.
    $fromB = ConvertTo-Bound $From $isDateTime
    $untilB = ConvertTo-Bound $Until $isDateTime
    if ($null -ne $fromB -or $null -ne $untilB) {
        $kept = New-Object System.Collections.Generic.List[object]
        $keptTimes = New-Object 'System.Collections.Generic.List[object]'
        for ($i = 0; $i -lt $sel.Count; $i++) {
            $t = $times[$i]
            if ($null -ne $fromB -and $t -lt $fromB) { continue }
            if ($null -ne $untilB -and $t -gt $untilB) { continue }
            $kept.Add($sel[$i]); $keptTimes.Add($t)
        }
        $sel = $kept.ToArray(); $times = $keptTimes
        if ($sel.Count -eq 0) { throw "$File : nenhuma linha dentro do recorte" }
    }

    $modes = @($sel | ForEach-Object { $_.PresentMode } | Select-Object -Unique)
    if ($modes.Count -gt 1) { $warnings.Add("PresentMode mudou na janela: $($modes -join ' / ') (rodada inválida, BENCHMARKS.md §4)") }
    $tearing = @($sel | ForEach-Object { $_.AllowsTearing } | Select-Object -Unique)
    $sync = if ($columns -contains 'SyncInterval') { @($sel | ForEach-Object { $_.SyncInterval } | Select-Object -Unique) -join '/' } else { '' }

    # Apresentação.
    $nPres = 0; $sumPres = 0.0
    foreach ($r in $sel) {
        $v = ConvertTo-Ms $r.MsBetweenPresents
        if ($null -ne $v -and $v -gt 0) { $nPres++; $sumPres += $v }
    }

    # Exibição.
    $dropped = 0; $seenDisplayed = $false
    $series = New-Object 'System.Collections.Generic.List[double]'
    foreach ($r in $sel) {
        $until = ConvertTo-Ms $r.MsUntilDisplayed
        if ($null -eq $until) { $dropped++; continue }
        if (-not $seenDisplayed) { $seenDisplayed = $true; continue }   # primeiro exibido da janela: fora
        $d = ConvertTo-Ms $r.MsBetweenDisplayChange
        if ($null -ne $d -and $d -gt 0) { $series.Add($d) }
    }
    $asc = [double[]]($series | Sort-Object)
    if ($null -eq $asc) { $asc = [double[]]@() }
    $desc = [double[]]$asc.Clone()
    [Array]::Reverse($desc)
    $sumDisp = 0.0; foreach ($v in $asc) { $sumDisp += $v }
    $over100 = @($asc | Where-Object { $_ -gt 100 }).Count
    $over250 = @($asc | Where-Object { $_ -gt 250 }).Count

    # Janela para travamentos por minuto.
    $stem = [regex]::Match($name, $StemPattern)
    $window = $null; $windowFrom = ''
    if ($WindowSeconds -gt 0) {
        $window = $WindowSeconds; $windowFrom = '-WindowSeconds'
    } elseif ($null -ne $fromB -or $null -ne $untilB) {
        $start = if ($null -ne $fromB) { $fromB } else { $times[0] }
        $end = if ($null -ne $untilB) { $untilB } else { $times[$times.Count - 1] }
        $window = if ($isDateTime) { ($end - $start).TotalSeconds } else { $end - $start }
        $windowFrom = 'recorte'
    } elseif ($stem.Success -and $ScenarioWindow.ContainsKey($stem.Groups['cenario'].Value)) {
        $window = $ScenarioWindow[$stem.Groups['cenario'].Value]; $windowFrom = 'cenário ' + $stem.Groups['cenario'].Value
    } elseif ($null -ne $times -and $times.Count -gt 1) {
        $span = $times[$times.Count - 1] - $times[0]
        $window = if ($isDateTime) { $span.TotalSeconds } else { $span }
        $windowFrom = 'primeiro ao último present'
    }
    if ($asc.Count -lt 1000) { $warnings.Add("série exibida curta (N=$($asc.Count)); o 0,1% low usa k=1") }

    $perMin = { param($n) if ($null -ne $window -and $window -gt 0) { Get-Round ($n / ($window / 60.0)) } else { $null } }

    [pscustomobject][ordered]@{
        Arquivo          = [System.IO.Path]::GetFileName($File)
        Ensaio           = if ($stem.Success) { $stem.Groups['ensaio'].Value } else { '' }
        Cenario          = if ($stem.Success) { $stem.Groups['cenario'].Value } else { '' }
        Braco            = if ($stem.Success) { $stem.Groups['braco'].Value } else { '' }
        Tentativa        = if ($stem.Success) { [int]$stem.Groups['rep'].Value } else { $null }
        Linhas           = $sel.Count
        SwapChains       = $groups.Count
        SwapChain        = $chain
        PresentMode      = $modes -join ' / '
        AllowsTearing    = $tearing -join '/'
        SyncInterval     = $sync
        FpsApresentacao  = if ($nPres -gt 0) { Get-Round (1000.0 * $nPres / $sumPres) } else { $null }
        NApresentacao    = $nPres
        FpsExibido       = if ($asc.Count -gt 0) { Get-Round (1000.0 * $asc.Count / $sumDisp) } else { $null }
        NExibido         = $asc.Count
        PctDescartados   = Get-Round (100.0 * $dropped / $sel.Count)
        Low1             = Get-Round (Get-Low $desc 0.01)
        Low01            = Get-Round (Get-Low $desc 0.001)
        P95ms            = Get-Round (Get-NearestRank $asc 95)
        P99ms            = Get-Round (Get-NearestRank $asc 99)
        Trav100          = $over100
        Trav250          = $over250
        Trav100PorMin    = & $perMin $over100
        Trav250PorMin    = & $perMin $over250
        JanelaS          = Get-Round $window 3
        JanelaFonte      = $windowFrom
        Avisos           = $warnings -join '; '
    }
}

$files = @()
foreach ($p in $Path) {
    $found = @(Get-ChildItem -Path $p -File -ErrorAction SilentlyContinue)
    if ($found.Count -eq 0) { throw "nenhum arquivo em: $p" }
    $files += $found
}
$results = @($files | Sort-Object FullName -Unique | ForEach-Object { Measure-PresentMonFile $_.FullName })

$output = $results
if ($Summary) {
    $metrics = 'FpsApresentacao', 'FpsExibido', 'PctDescartados', 'Low1', 'Low01', 'P95ms', 'P99ms', 'Trav100PorMin', 'Trav250PorMin'
    $output = @($results | Group-Object Ensaio, Cenario, Braco | ForEach-Object {
        $g = @($_.Group)
        $o = [ordered]@{
            Ensaio     = $g[0].Ensaio
            Cenario    = $g[0].Cenario
            Braco      = $g[0].Braco
            Tentativas = $g.Count
            Arquivos   = ($g | ForEach-Object { $_.Arquivo }) -join ' '
        }
        foreach ($m in $metrics) {
            $vals = [double[]]@($g | Where-Object { $null -ne $_.$m } | ForEach-Object { $_.$m })
            if ($vals.Count -eq 0) { $o[$m] = $null; $o[$m + 'Min'] = $null; $o[$m + 'Max'] = $null; continue }
            $o[$m] = Get-Round (Get-Median $vals)
            $o[$m + 'Min'] = ($vals | Measure-Object -Minimum).Minimum
            $o[$m + 'Max'] = ($vals | Measure-Object -Maximum).Maximum
        }
        $o['Avisos'] = (@($g | Where-Object { $_.Avisos } | ForEach-Object { $_.Arquivo + ': ' + $_.Avisos })) -join ' | '
        [pscustomobject]$o
    })
}

if ($OutCsv) {
    # Números com ponto decimal, independentemente do idioma do Windows.
    $old = [System.Threading.Thread]::CurrentThread.CurrentCulture
    try {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $Inv
        $output | Export-Csv -LiteralPath $OutCsv -NoTypeInformation -Encoding UTF8
    } finally {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $old
    }
}
$output
