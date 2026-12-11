[CmdletBinding()]
param(
    [string]$RunsPath = 'P:\larp-bench\runs',
    [ValidatePattern('\.md$')][string]$ReportPath = 'P:\larp-bench\relatorio.md'
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$analyzer = Join-Path $PSScriptRoot 'analyze-presentmon.ps1'

function Get-Peak([string[]]$Lines, [string]$Pattern, [int]$Group = 1) {
    $values = @(foreach ($line in $Lines) {
        if ($line -match $Pattern) { [double]::Parse($Matches[$Group], $culture) }
    })
    if ($values.Count) { ($values | Measure-Object -Maximum).Maximum }
}

function Show-Number($Value) {
    if ($null -eq $Value) { return '—' }
    ([double]$Value).ToString('0.##', $culture)
}

function Get-Median($Values) {
    $sorted = @($Values | Sort-Object)
    if (-not $sorted.Count) { return }
    $upper = [int][Math]::Floor($sorted.Count / 2)
    $lower = [int][Math]::Floor(($sorted.Count - 1) / 2)
    ([double]$sorted[$upper] + [double]$sorted[$lower]) / 2
}

function Get-Run($Directory) {
    $metaPath = Join-Path $Directory.FullName 'run.json'
    if (-not (Test-Path -LiteralPath $metaPath)) { return }
    $m = Get-Content -Raw -LiteralPath $metaPath | ConvertFrom-Json
    $armPattern = 'base|r0|fsr31|720p|720p-r0|seriesx|card6144|stream3072'
    if ($m.Mode -ne 'Run' -or $m.Stem -ne $Directory.Name -or $m.Stem -notmatch "^\d{4}-\d{2}-\d{2}_A[0-6]_[A-E]_($armPattern)_r\d{1,3}$") {
        throw "Identidade de sessão inesperada: $($Directory.Name)"
    }
    if ($m.Experiment -notmatch '^A[0-6]$' -or $m.Scenario -notmatch '^[A-E]$' -or $m.Arm -notmatch "^($armPattern)$") {
        throw "Metadados de sessão inválidos: $($Directory.Name)"
    }
    $logPath = Join-Path $Directory.FullName 'play.log'
    $log = @(if (Test-Path -LiteralPath $logPath) { Get-Content -Encoding UTF8 -LiteralPath $logPath })
    $problems = [Collections.Generic.List[string]]::new()
    $review = Join-Path $Directory.FullName 'review.txt'
    if (-not (Test-Path -LiteralPath $review) -or (Get-Content -Raw -LiteralPath $review).Trim() -ne 'sim') {
        $problems.Add('validade manual pendente ou rejeitada')
    }
    $crash = ($null -ne $m.ExitCode -and $m.ExitCode -ne 0) -or @($log -match 'host GPU device removed|panicked at').Count -gt 0
    if ($null -eq $m.ExitCode) { $problems.Add('execução sem código de saída') }
    if ($crash) { $problems.Add('falha de execução') }
    if ($m.FrameGeneration -ne 'off') { $problems.Add('FG fora do protocolo') }
    if (-not $log.Count -or $log -match 'D3D12 runtime: asking Windows') { $problems.Add('log ausente ou Agility fora do protocolo') }
    if ($m.CaptureExit -ne 0 -or $null -eq $m.CaptureExit) { $problems.Add('captura sem saída confirmada') }
    if ($m.Scenario -ne 'A' -and -not ($log -match 'pipeline warm manifest: loaded')) {
        $problems.Add('manifesto warm sem confirmação')
    }
    if ($m.Scenario -eq 'A' -and ($log -match 'pipeline warm manifest: loaded')) {
        $problems.Add('manifesto carregado em partida a frio')
    }
    $providerMatches = foreach ($line in $log) {
        if ($line -match '\bruns="?([0-9][0-9.]*|\?)') { $Matches[1] }
    }
    $providers = @($providerMatches | Select-Object -Unique)
    $provider = $providers -join '/'
    if ($m.Arm -in @('r0','720p-r0')) {
        if ($providers.Count) { $problems.Add('contexto FSR com upscaler do layer desligado') }
    } elseif ($providers.Count -ne 1 -or $provider -eq '?') {
        $problems.Add('provider FSR sem confirmação única')
    } elseif ($m.Arm -eq 'fsr31' -and $provider -notmatch '^3\.1\.') {
        $problems.Add('provider efetivo fora de FSR 3.1.x')
    }

    $timing = @{}
    $startup = $null
    if ($m.Scenario -eq 'A') {
        $marker = $log -match 'pipelines: every queued one is made, the title gets its input' | Select-Object -First 1
        if ($marker -match '^(\S+Z)\s') {
            $timing.Until = $Matches[1]
        } else {
            $manualPath = Join-Path $Directory.FullName 'control-utc.txt'
            if (Test-Path -LiteralPath $manualPath) {
                $manual = (Get-Content -Raw -LiteralPath $manualPath).Trim()
                $utc = [datetimeoffset]::MinValue
                if ($manual -match 'Z$' -and [datetimeoffset]::TryParse($manual,$culture,[Globalization.DateTimeStyles]::None,[ref]$utc)) {
                    $timing.Until = $utc.UtcDateTime.ToString('o')
                }
            }
        }
        if ($timing.ContainsKey('Until') -and $m.StartUtc) {
            $startup = ([datetimeoffset]::Parse($timing.Until) - [datetimeoffset]::Parse($m.StartUtc)).TotalSeconds
            if ($startup -le 0) { $problems.Add('marcador anterior ao início da tentativa') }
        } else { $problems.Add('marcador de controle liberado ausente') }
    }
    $csv = @(Get-ChildItem -LiteralPath $Directory.FullName -File |
        Where-Object { $_.Name -in @("$($m.Stem).csv","$($m.Stem)-1.csv") })
    $metrics = $null
    if ($csv.Count -eq 1 -and ($m.Scenario -ne 'A' -or $timing.ContainsKey('Until'))) {
        $metrics = & $analyzer -Path $csv[0].FullName -CaptureUtcOffset $m.Offset @timing 3>$null
        if ($metrics.Erro -or $metrics.Invalida) { $problems.Add('CSV rejeitado pelo analisador') }
        if (-not $metrics.PrimeiroPresentUtc -or -not $metrics.UltimoPresentUtc) {
            $problems.Add('limites UTC da captura ausentes')
        } elseif ($m.Scenario -ne 'A') {
            $from = [datetimeoffset]::Parse($metrics.PrimeiroPresentUtc)
            $until = [datetimeoffset]::Parse($metrics.UltimoPresentUtc)
            foreach ($line in $log) {
                if ($line -match '^(\S+Z)\s.*\([1-9]\d* being made\)' -and
                    ($stamp = [datetimeoffset]::Parse($Matches[1])) -ge $from -and $stamp -le $until) {
                    $problems.Add('amostra de compilação durante a janela')
                    break
                }
            }
        }
    } elseif ($csv.Count -ne 1) { $problems.Add('CSV ausente ou ambíguo') }

    [pscustomobject]@{
        Stem=$m.Stem; Group="$($m.Experiment)/$($m.Scenario)/$($m.Arm)"; Crash=$crash; Startup=$startup
        Provider=$provider; Metrics=$metrics; Valid=($problems.Count -eq 0); Problems=($problems -join ', ')
        Local=(Get-Peak $log 'card.s own in use ([\d.]+) MB')
        Shared=(Get-Peak $log 'shared with the card in use ([\d.]+) MB')
        ProcessCommit=(Get-Peak $log 'process commit ([\d.]+) MB')
        SystemCommit=(Get-Peak $log 'system commit ([\d.]+) of [\d.]+ MB')
        PrepareCpu=(Get-Peak $log '([\d.]+) ms preparing')
        WaitGpu=(Get-Peak $log '([\d.]+) ms on the GPU')
        PagerSamples=@($log -match 'streamed memory: \d+ refusals? of').Count
    }
}

$runs = @(if (Test-Path -LiteralPath $RunsPath -PathType Container) {
    Get-ChildItem -LiteralPath $RunsPath -Directory | Sort-Object Name | ForEach-Object { Get-Run $_ }
})
$lines = @(
    '# Resultados da bancada RC4',
    '',
    'Base 2554c234. FSR e resolução variam conforme o braço. Geração de quadros desativada.',
    '',
    'Métricas de exibição vêm do PresentMon. Picos de memória e amostras do pager cobrem o processo inteiro. O relatório contém métricas derivadas, sem caminhos dos arquivos, logs brutos ou dados do jogo.',
    ''
)
if (-not $runs.Count) {
    $lines += 'Nenhuma sessão de benchmark foi coletada.'
} else {
    $lines += @(
        '| Ensaio/cenário/braço | Válidas/total | Falhas de execução | FPS exibido mediano [mín–máx] | 1% low mediano | P99 mediano (ms) |',
        '|---|---:|---:|---:|---:|---:|'
    )
    foreach ($group in $runs | Group-Object Group) {
        $valid = @($group.Group | Where-Object Valid)
        $fps = @($valid | ForEach-Object { $_.Metrics.FpsExibido })
        $crashes = @($group.Group | Where-Object Crash).Count
        $range = if ($fps.Count) { " [$(Show-Number ($fps | Measure-Object -Minimum).Minimum)–$(Show-Number ($fps | Measure-Object -Maximum).Maximum)]" } else { '' }
        $lines += "| $($group.Name) | $($valid.Count)/$($group.Count) | $crashes | $(Show-Number (Get-Median $fps))$range | $(Show-Number (Get-Median @($valid | ForEach-Object {$_.Metrics.Low1}))) | $(Show-Number (Get-Median @($valid | ForEach-Object {$_.Metrics.P99ms}))) |"
    }
    $lines += @(
        '',
        'Menos de três tentativas válidas por braço indica triagem. Compare providers somente quando o log comprovar versões distintas e consistentes.',
        '',
        '| Tentativa | Provider | Até controle (s) | Pico LOCAL (MB) | Pico NON_LOCAL (MB) | Commit processo/sistema (MB) | Amostras do pager | Pico CPU preparando/GPU esperando (ms) | Estado |',
        '|---|---|---:|---:|---:|---|---:|---:|---|'
    )
    foreach ($r in $runs) {
        $state = if ($r.Valid) { 'válida' } else { $r.Problems }
        $lines += "| $($r.Stem) | $($r.Provider) | $(Show-Number $r.Startup) | $(Show-Number $r.Local) | $(Show-Number $r.Shared) | $(Show-Number $r.ProcessCommit)/$(Show-Number $r.SystemCommit) | $($r.PagerSamples) | $(Show-Number $r.PrepareCpu)/$(Show-Number $r.WaitGpu) | $state |"
    }
}
$lines | Set-Content -LiteralPath $ReportPath -Encoding UTF8
if ($runs.Count) {
    $csv = [IO.Path]::ChangeExtension($ReportPath, '.csv')
    $runs | Where-Object Metrics | ForEach-Object {
        [pscustomobject]@{ Tentativa=$_.Stem; Valida=$_.Valid; Provider=$_.Provider
            PrimeiroPresentUtc=$_.Metrics.PrimeiroPresentUtc; UltimoPresentUtc=$_.Metrics.UltimoPresentUtc
            FpsExibido=$_.Metrics.FpsExibido; FpsApresentacao=$_.Metrics.FpsApresentacao
            Baixo1Pct=$_.Metrics.Low1; Baixo01Pct=$_.Metrics.Low01; P95ms=$_.Metrics.P95ms; P99ms=$_.Metrics.P99ms
            DescartesPct=$_.Metrics.PctDescartados; Trav100PorMin=$_.Metrics.Trav100PorMin; Trav250PorMin=$_.Metrics.Trav250PorMin }
    } | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
}
Get-Item -LiteralPath $ReportPath
