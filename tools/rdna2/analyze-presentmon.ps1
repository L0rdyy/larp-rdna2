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
        contadas e ignoradas. PresentMode diferente dentro dela torna a
        tentativa inválida (coluna Invalida).
      - Janela: opcionalmente recortada por -From/-Until. Com TimeInSeconds,
        em segundos. Com TimeInDateTime (horário local da máquina de
        captura, sem fuso no CSV), -CaptureUtcOffset é obrigatório: o CSV é
        lido nesse fuso, e os limites sem fuso também; um limite com Z ou
        fuso é usado como está. A comparação é feita em UTC, então o
        resultado não depende do fuso de quem analisa.
      - FPS de apresentação = 1000 * N / soma(MsBetweenPresents), sobre as
        linhas com MsBetweenPresents numérico e > 0.
      - Frame exibido = MsUntilDisplayed numérico (não NA).
      - Série exibida = MsBetweenDisplayChange numérico (> 0) das linhas
        exibidas, EXCLUÍDA a primeira linha exibida da janela, mesmo quando
        o intervalo dela é numérico (ele começou antes da janela).
      - FPS exibido = 1000 * N_exib / soma(série exibida).
      - % descartados = linhas com MsUntilDisplayed = NA / total de linhas.
        Só o NA escrito pelo PresentMon conta como descarte.
      - 1% low = 1000 / média dos k maiores intervalos da série exibida,
        k = max(1, teto(N * 0,01)); 0,1% low igual com 0,001.
      - P95/P99 = percentil por posição mais próxima (nearest-rank) da série
        exibida em ordem crescente: elemento teto(p/100 * N).
      - Travamentos = intervalos da série exibida > 100 ms e > 250 ms, por
        minuto de janela. A janela vale, nesta ordem: -WindowSeconds; o
        recorte -From/-Until (fim - início); a duração do cenário pelo nome
        do arquivo (B 60 s, C 120 s, D 90 s, E 3000 s); o intervalo entre o
        primeiro e o último present da swap chain.

    Entrada danificada não vira número: célula vazia, texto que não é
    número, NaN ou infinito nas colunas usadas geram um erro com arquivo,
    linha e coluna (coluna Erro, e um aviso na tela). O lote continua; o
    arquivo com erro fica fora do resumo. Também invalidam a tentativa
    (coluna Invalida, fora do resumo): PresentMode mudando na janela, série
    exibida vazia e captura mais curta que 95 % da janela do cenário
    (captura truncada).

    Validade (-Anotacoes): o anotacoes.csv do roteiro (separador ';',
    colunas arquivo e valida). A coluna Valida de cada CSV recebe o valor da
    linha cujo arquivo é o nome do CSV sem extensão. -Summary exige
    -Anotacoes e só agrega arquivos com valida = sim, sem Erro e sem
    Invalida; os demais aparecem em Excluidos, com o motivo. Grupo com menos
    de 3 tentativas válidas recebe um aviso: não interprete.

    Nome dos arquivos (roteiro da etapa A, docs/rdna2/STAGE_A_RUNBOOK.md §3):
    <data>_<ensaio>_<cenário>_<braço>_r<n>.csv. Fora desse padrão o arquivo
    é analisado, mas sem ensaio/cenário/braço e sem janela pelo nome.

.EXAMPLE
    .\tools\rdna2\analyze-presentmon.ps1 P:\larp-bench\2026-12-14\csv\*.csv -Anotacoes P:\larp-bench\2026-12-14\anotacoes.csv -OutCsv P:\larp-bench\2026-12-14\metricas.csv

.EXAMPLE
    .\tools\rdna2\analyze-presentmon.ps1 P:\larp-bench\2026-12-14\csv\*_A1_C_*.csv -Anotacoes P:\larp-bench\2026-12-14\anotacoes.csv -Summary

.EXAMPLE
    # Cenário A: recorte até o marcador do play.log (horário UTC com Z).
    # O fuso da máquina de captura está em ambiente.txt (fuso_captura).
    .\tools\rdna2\analyze-presentmon.ps1 P:\larp-bench\2026-12-14\csv\2026-12-14_A1_A_base_r1.csv -Until 2026-12-14T17:22:05.123456Z -CaptureUtcOffset -03:00
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string[]] $Path,
    [string] $Process = 'larp.exe',
    [string] $From,
    [string] $Until,
    [string] $CaptureUtcOffset,
    [double] $WindowSeconds = 0,
    [string] $Anotacoes,
    [string] $OutCsv,
    [switch] $Summary
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$Inv = [System.Globalization.CultureInfo]::InvariantCulture
$Float = [System.Globalization.NumberStyles]::Float

# Duração da janela medida por cenário (BENCHMARKS.md §6).
$ScenarioWindow = @{ 'B' = 60.0; 'C' = 120.0; 'D' = 90.0; 'E' = 3000.0 }
$StemPattern = '^(?<data>\d{4}-\d{2}-\d{2})_(?<ensaio>A\d)_(?<cenario>[A-E])_(?<braco>.+)_r(?<rep>\d+)$'
$OffsetPattern = '(?i)(Z|[+-]\d{2}:?\d{2})$'
# Fração mínima da janela do cenário coberta pela captura.
$MinCoverage = 0.95

function Get-Where([string] $File, [int] $Line, [string] $Column) {
    if ($Line -gt 0) { return "${File}: linha $Line, coluna $Column" }
    return "${File}: $Column"
}

function ConvertTo-Ms([string] $Text, [string] $File, [int] $Line, [string] $Column, [bool] $AllowNA = $true) {
    # 'NA' (onde o PresentMon o escreve): sem valor. Vazio, texto, NaN e
    # infinito: erro com a posição. O PresentMon escreve com ponto decimal.
    if ($AllowNA -and $Text -ceq 'NA') { return $null }
    if ([string]::IsNullOrWhiteSpace($Text)) { throw "$(Get-Where $File $Line $Column): célula vazia (captura truncada ou danificada)" }
    $v = 0.0
    if (-not [double]::TryParse($Text, $Float, $Inv, [ref] $v)) { throw "$(Get-Where $File $Line $Column): '$Text' não é número" }
    if ([double]::IsNaN($v) -or [double]::IsInfinity($v)) { throw "$(Get-Where $File $Line $Column): '$Text' não é finito" }
    return $v
}

function ConvertTo-Offset([string] $Text) {
    if ($Text -notmatch '^(?<s>[+-])(?<h>\d{2}):?(?<m>[0-5]\d)$') { throw "-CaptureUtcOffset '$Text': use +hh:mm ou -hh:mm, por exemplo -03:00" }
    $ts = New-Object TimeSpan ([int]$Matches['h']), ([int]$Matches['m']), 0
    if ($ts.TotalHours -gt 14) { throw "-CaptureUtcOffset '$Text': fora de -14:00 a +14:00" }
    if ($Matches['s'] -eq '-') { $ts = $ts.Negate() }
    return $ts
}

function ConvertFrom-PmDateTime([string] $Text, [TimeSpan] $Offset, [string] $File, [int] $Line) {
    # TimeInDateTime: 'aaaa-m-d h:mm:ss.nnnnnnnnn', horário local da captura.
    $where = Get-Where $File $Line 'TimeInDateTime'
    if ([string]::IsNullOrWhiteSpace($Text)) { throw "${where}: célula vazia (captura truncada ou danificada)" }
    $parts = $Text.Trim().Split('.')
    $base = [datetime]::MinValue
    if ($parts.Count -gt 2 -or -not [datetime]::TryParseExact($parts[0], 'yyyy-M-d H:mm:ss', $Inv, [System.Globalization.DateTimeStyles]::None, [ref] $base)) {
        throw "${where}: '$Text' não é data e hora do PresentMon"
    }
    if ($parts.Count -gt 1) {
        if ($parts[1] -notmatch '^\d{1,9}$') { throw "${where}: '$Text' não é data e hora do PresentMon" }
        $base = $base.AddTicks([long]([long]$parts[1].PadRight(9, '0') / 100))
    }
    return New-Object DateTimeOffset ([datetime]::SpecifyKind($base, [DateTimeKind]::Unspecified)), $Offset
}

function ConvertTo-Bound([string] $Name, [string] $Text, [bool] $IsDateTime, $Offset) {
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    if ($IsDateTime) {
        # Com Z ou fuso, o instante já está definido; sem fuso, é horário da captura.
        if ($Text.Trim() -match $OffsetPattern) { return [DateTimeOffset]::Parse($Text, $Inv) }
        $dt = [datetime]::Parse($Text, $Inv, [System.Globalization.DateTimeStyles]::None)
        return New-Object DateTimeOffset ([datetime]::SpecifyKind($dt, [DateTimeKind]::Unspecified)), $Offset
    }
    $v = 0.0
    if (-not [double]::TryParse($Text, $Float, $Inv, [ref] $v) -or [double]::IsNaN($v) -or [double]::IsInfinity($v)) { throw "${Name} '$Text': com TimeInSeconds, use segundos" }
    return $v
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

function Get-Seconds($Start, $End) {
    if ($Start -is [DateTimeOffset]) { return ($End - $Start).TotalSeconds }
    return [double]$End - [double]$Start
}

# Mesmas colunas para resultado e erro (Export-Csv usa as do primeiro objeto).
$ResultColumns = 'Arquivo', 'Ensaio', 'Cenario', 'Braco', 'Tentativa', 'Valida', 'Invalida', 'Erro',
    'Linhas', 'SwapChains', 'SwapChain', 'PresentMode', 'AllowsTearing', 'SyncInterval',
    'FpsApresentacao', 'NApresentacao', 'FpsExibido', 'NExibido', 'PctDescartados', 'Low1', 'Low01',
    'P95ms', 'P99ms', 'Trav100', 'Trav250', 'Trav100PorMin', 'Trav250PorMin', 'JanelaS', 'JanelaFonte',
    'PrimeiroPresentUtc', 'UltimoPresentUtc', 'Avisos'

function New-Result([string] $File) {
    $o = [ordered]@{}
    foreach ($c in $ResultColumns) { $o[$c] = $null }
    $name = [System.IO.Path]::GetFileNameWithoutExtension($File)
    $stem = [regex]::Match($name, $StemPattern)
    $o.Arquivo = [System.IO.Path]::GetFileName($File)
    $o.Ensaio = if ($stem.Success) { $stem.Groups['ensaio'].Value } else { '' }
    $o.Cenario = if ($stem.Success) { $stem.Groups['cenario'].Value } else { '' }
    $o.Braco = if ($stem.Success) { $stem.Groups['braco'].Value } else { '' }
    $o.Tentativa = if ($stem.Success) { [int]$stem.Groups['rep'].Value } else { $null }
    $o.Valida = ''; $o.Invalida = ''; $o.Erro = ''; $o.Avisos = ''
    return $o
}

function Measure-PresentMonFile([string] $File, $Offset) {
    $o = New-Result $File
    $rows = @(Import-Csv -LiteralPath $File)
    $warnings = New-Object System.Collections.Generic.List[string]
    $invalid = New-Object System.Collections.Generic.List[string]
    if ($rows.Count -eq 0) { throw "${File}: CSV vazio" }

    $columns = @($rows[0].PSObject.Properties | ForEach-Object { $_.Name })
    if (($columns -contains 'DisplayedTime') -and -not ($columns -contains 'MsBetweenDisplayChange')) {
        throw "${File}: esquema --v2_metrics; use o esquema padrão do PresentMon 2.3.1 (BENCHMARKS.md §4)"
    }
    foreach ($c in 'Application', 'SwapChainAddress', 'PresentMode', 'AllowsTearing', 'MsBetweenPresents', 'MsBetweenDisplayChange', 'MsUntilDisplayed') {
        if (-not ($columns -contains $c)) { throw "${File}: falta a coluna $c (não use --no_track_display nem --no_track_gpu)" }
    }
    $isDateTime = $columns -contains 'TimeInDateTime'
    $timeColumn = if ($isDateTime) { 'TimeInDateTime' } elseif ($columns -contains 'TimeInSeconds') { 'TimeInSeconds' } else { $null }
    if (($From -or $Until) -and -not $timeColumn) { throw "${File}: sem coluna de tempo (TimeInSeconds/TimeInDateTime) para recortar" }
    if ($isDateTime -and $null -eq $Offset) { throw "${File}: TimeInDateTime é horário local da captura, sem fuso; passe -CaptureUtcOffset (fuso_captura do ambiente.txt)" }

    # Linha no arquivo de cada registro (cabeçalho = linha 1).
    for ($i = 0; $i -lt $rows.Count; $i++) { $rows[$i] | Add-Member -NotePropertyName '__Line' -NotePropertyValue ($i + 2) }

    # Processo.
    $proc = @($rows | Where-Object { $_.Application -ieq $Process })
    if ($proc.Count -eq 0) { throw "${File}: nenhuma linha de $Process" }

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
            if ($isDateTime) { $times.Add((ConvertFrom-PmDateTime $r.TimeInDateTime $Offset $File $r.__Line)) }
            else { $times.Add((ConvertTo-Ms $r.TimeInSeconds $File $r.__Line 'TimeInSeconds' $false)) }
        }
    }

    # Recorte da janela (DateTimeOffset compara o instante, em UTC).
    $fromB = ConvertTo-Bound '-From' $From $isDateTime $Offset
    $untilB = ConvertTo-Bound '-Until' $Until $isDateTime $Offset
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
        if ($sel.Count -eq 0) { throw "${File}: nenhuma linha dentro do recorte (confira -From/-Until e -CaptureUtcOffset)" }
    }

    $modes = @($sel | ForEach-Object { $_.PresentMode } | Select-Object -Unique)
    if ($modes.Count -gt 1) { $invalid.Add("PresentMode mudou na janela: $($modes -join ' / ') (BENCHMARKS.md §4)") }
    $tearing = @($sel | ForEach-Object { $_.AllowsTearing } | Select-Object -Unique)
    $sync = if ($columns -contains 'SyncInterval') { @($sel | ForEach-Object { $_.SyncInterval } | Select-Object -Unique) -join '/' } else { '' }

    # Apresentação.
    $nPres = 0; $sumPres = 0.0
    foreach ($r in $sel) {
        $v = ConvertTo-Ms $r.MsBetweenPresents $File $r.__Line 'MsBetweenPresents'
        if ($null -ne $v -and $v -gt 0) { $nPres++; $sumPres += $v }
    }

    # Exibição. Só o NA de MsUntilDisplayed é descarte; vazio é erro.
    $dropped = 0; $seenDisplayed = $false
    $series = New-Object 'System.Collections.Generic.List[double]'
    foreach ($r in $sel) {
        $untilDisp = ConvertTo-Ms $r.MsUntilDisplayed $File $r.__Line 'MsUntilDisplayed'
        $d = ConvertTo-Ms $r.MsBetweenDisplayChange $File $r.__Line 'MsBetweenDisplayChange'
        if ($null -eq $untilDisp) { $dropped++; continue }
        if (-not $seenDisplayed) { $seenDisplayed = $true; continue }   # primeiro exibido da janela: fora
        if ($null -ne $d -and $d -gt 0) { $series.Add($d) }
    }
    $asc = [double[]]($series | Sort-Object)
    if ($null -eq $asc) { $asc = [double[]]@() }
    $desc = [double[]]$asc.Clone()
    [Array]::Reverse($desc)
    $sumDisp = 0.0; foreach ($v in $asc) { $sumDisp += $v }
    $over100 = @($asc | Where-Object { $_ -gt 100 }).Count
    $over250 = @($asc | Where-Object { $_ -gt 250 }).Count
    if ($asc.Count -eq 0) { $invalid.Add('série exibida vazia') }

    # Janela para travamentos por minuto.
    $span = $null
    if ($null -ne $times -and $times.Count -gt 1) { $span = Get-Seconds $times[0] $times[$times.Count - 1] }
    $window = $null; $windowFrom = ''
    if ($WindowSeconds -gt 0) {
        $window = $WindowSeconds; $windowFrom = '-WindowSeconds'
    } elseif ($null -ne $fromB -or $null -ne $untilB) {
        $start = if ($null -ne $fromB) { $fromB } else { $times[0] }
        $end = if ($null -ne $untilB) { $untilB } else { $times[$times.Count - 1] }
        $window = Get-Seconds $start $end
        $windowFrom = 'recorte'
    } elseif ($o.Cenario -and $ScenarioWindow.ContainsKey($o.Cenario)) {
        $window = $ScenarioWindow[$o.Cenario]; $windowFrom = 'cenário ' + $o.Cenario
        if ($null -ne $span -and $span -lt $MinCoverage * $window) {
            $invalid.Add(('captura truncada: {0} s de {1} s do cenário {2}' -f (Get-Round $span 3).ToString($Inv), $window.ToString($Inv), $o.Cenario))
        }
    } elseif ($null -ne $span) {
        $window = $span; $windowFrom = 'primeiro ao último present'
    }
    if ($asc.Count -gt 0 -and $asc.Count -lt 1000) { $warnings.Add("série exibida curta (N=$($asc.Count)); o 0,1% low usa k=1") }

    $perMin = { param($n) if ($null -ne $window -and $window -gt 0) { Get-Round ($n / ($window / 60.0)) } else { $null } }

    $o.Linhas = $sel.Count
    $o.SwapChains = $groups.Count
    $o.SwapChain = $chain
    $o.PresentMode = $modes -join ' / '
    $o.AllowsTearing = $tearing -join '/'
    $o.SyncInterval = $sync
    $o.FpsApresentacao = if ($nPres -gt 0) { Get-Round (1000.0 * $nPres / $sumPres) } else { $null }
    $o.NApresentacao = $nPres
    $o.FpsExibido = if ($asc.Count -gt 0) { Get-Round (1000.0 * $asc.Count / $sumDisp) } else { $null }
    $o.NExibido = $asc.Count
    $o.PctDescartados = Get-Round (100.0 * $dropped / $sel.Count)
    $o.Low1 = Get-Round (Get-Low $desc 0.01)
    $o.Low01 = Get-Round (Get-Low $desc 0.001)
    $o.P95ms = Get-Round (Get-NearestRank $asc 95)
    $o.P99ms = Get-Round (Get-NearestRank $asc 99)
    $o.Trav100 = $over100
    $o.Trav250 = $over250
    $o.Trav100PorMin = & $perMin $over100
    $o.Trav250PorMin = & $perMin $over250
    $o.JanelaS = Get-Round $window 3
    $o.JanelaFonte = $windowFrom
    if ($isDateTime) {
        $o.PrimeiroPresentUtc = $times[0].UtcDateTime.ToString('o', $Inv)
        $o.UltimoPresentUtc = $times[$times.Count - 1].UtcDateTime.ToString('o', $Inv)
    }
    $o.Invalida = $invalid -join '; '
    $o.Avisos = $warnings -join '; '
    return $o
}

# Fuso da captura (só exigido para TimeInDateTime).
$offset = $null
if ($CaptureUtcOffset) { $offset = ConvertTo-Offset $CaptureUtcOffset }

# Validade pelas anotações.
$valid = $null
if ($Anotacoes) {
    $notes = @(Import-Csv -LiteralPath $Anotacoes -Delimiter ';')
    if ($notes.Count -eq 0) { throw "${Anotacoes}: sem linhas" }
    $noteColumns = @($notes[0].PSObject.Properties | ForEach-Object { $_.Name })
    foreach ($c in 'arquivo', 'valida') { if (-not ($noteColumns -contains $c)) { throw "${Anotacoes}: falta a coluna $c (cabeçalho do roteiro, §9)" } }
    $valid = @{}
    foreach ($n in $notes) {
        $key = ([string]$n.arquivo).Trim()
        if (-not $key) { continue }
        if ($key.EndsWith('.csv', [StringComparison]::OrdinalIgnoreCase)) { $key = $key.Substring(0, $key.Length - 4) }
        if ($valid.ContainsKey($key)) { throw "${Anotacoes}: o arquivo $key aparece em mais de uma linha" }
        $valid[$key] = ([string]$n.valida).Trim().ToLowerInvariant()
    }
}
if ($Summary -and $null -eq $valid) { throw '-Summary exige -Anotacoes: o resumo só agrega tentativas marcadas como válidas (roteiro, §9)' }

$files = @()
foreach ($p in $Path) {
    $found = @(Get-ChildItem -Path $p -File -ErrorAction SilentlyContinue)
    if ($found.Count -eq 0) { throw "nenhum arquivo em: $p" }
    $files += $found
}
$results = @($files | Sort-Object FullName -Unique | ForEach-Object {
    $f = $_.FullName
    try {
        $o = Measure-PresentMonFile $f $offset
    } catch {
        $o = New-Result $f
        $o.Erro = $_.Exception.Message
        Write-Warning $o.Erro
    }
    if ($null -ne $valid) {
        $key = [System.IO.Path]::GetFileNameWithoutExtension($f)
        $o.Valida = if ($valid.ContainsKey($key)) { $valid[$key] } else { 'sem anotação' }
    }
    [pscustomobject]$o
})

$output = $results
if ($Summary) {
    $metrics = 'FpsApresentacao', 'FpsExibido', 'PctDescartados', 'Low1', 'Low01', 'P95ms', 'P99ms', 'Trav100PorMin', 'Trav250PorMin'
    $output = @($results | Group-Object Ensaio, Cenario, Braco | ForEach-Object {
        $all = @($_.Group)
        $g = @($all | Where-Object { $_.Valida -eq 'sim' -and -not $_.Erro -and -not $_.Invalida })
        $out = @($all | Where-Object { -not ($_.Valida -eq 'sim' -and -not $_.Erro -and -not $_.Invalida) } | ForEach-Object {
            $why = if ($_.Erro) { 'erro' } elseif ($_.Invalida) { $_.Invalida } else { "valida=$($_.Valida)" }
            "$($_.Arquivo) ($why)"
        })
        $o = [ordered]@{
            Ensaio     = $all[0].Ensaio
            Cenario    = $all[0].Cenario
            Braco      = $all[0].Braco
            Tentativas = $g.Count
            Arquivos   = ($g | ForEach-Object { $_.Arquivo }) -join ' '
            Excluidos  = $out -join ' '
        }
        foreach ($m in $metrics) {
            $vals = [double[]]@($g | Where-Object { $null -ne $_.$m } | ForEach-Object { $_.$m })
            if ($vals.Count -eq 0) { $o[$m] = $null; $o[$m + 'Min'] = $null; $o[$m + 'Max'] = $null; continue }
            $o[$m] = Get-Round (Get-Median $vals)
            $o[$m + 'Min'] = ($vals | Measure-Object -Minimum).Minimum
            $o[$m + 'Max'] = ($vals | Measure-Object -Maximum).Maximum
        }
        $notesOut = @($g | Where-Object { $_.Avisos } | ForEach-Object { $_.Arquivo + ': ' + $_.Avisos })
        if ($g.Count -lt 3) { $notesOut = @("menos de 3 tentativas válidas ($($g.Count)): não interprete") + $notesOut }
        $o['Avisos'] = $notesOut -join ' | '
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
