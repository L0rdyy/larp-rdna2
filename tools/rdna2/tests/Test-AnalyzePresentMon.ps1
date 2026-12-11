<#
.SYNOPSIS
    Testes de tools/rdna2/analyze-presentmon.ps1 sobre CSVs sintéticos.

.DESCRIPTION
    Usa o CSV pequeno de fixtures/ (valores esperados calculados à mão,
    abaixo) e gera outros na pasta temporária. Não executa o jogo nem o
    larp.exe. Sai com código 1 se algum teste falhar.

    powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\tests\Test-AnalyzePresentMon.ps1
#>
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$Inv = [System.Globalization.CultureInfo]::InvariantCulture
$Script = Join-Path $PSScriptRoot '..\analyze-presentmon.ps1'
$Fixture = Join-Path $PSScriptRoot 'fixtures\2026-01-01_A1_B_base_r1.csv'
$Tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('analyze-presentmon-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $Tmp | Out-Null
$script:Failures = 0
$script:Checks = 0

function Assert-Near($Name, $Actual, $Expected, [double] $Tol = 0.001) {
    $script:Checks++
    $ok = if ($null -eq $Expected) { $null -eq $Actual } elseif ($null -eq $Actual) { $false } else { [Math]::Abs([double]$Actual - [double]$Expected) -le $Tol }
    if (-not $ok) { $script:Failures++; Write-Host "FALHOU: $Name = $Actual (esperado $Expected)" -ForegroundColor Red }
}
function Assert-True($Name, [bool] $Condition) {
    $script:Checks++
    if (-not $Condition) { $script:Failures++; Write-Host "FALHOU: $Name" -ForegroundColor Red }
}

$Header = 'Application,ProcessID,SwapChainAddress,PresentRuntime,SyncInterval,PresentFlags,AllowsTearing,PresentMode,{0},MsBetweenSimulationStart,MsBetweenPresents,MsBetweenDisplayChange,MsInPresentAPI,MsRenderPresentLatency,MsUntilDisplayed,MsPCLatency,CPUStartTimeInSeconds,MsBetweenAppStart,MsCPUBusy,MsCPUWait,MsGPULatency,MsGPUTime,MsGPUBusy,MsGPUWait,MsAnimationError,AnimationTime,MsAllInputToPhotonLatency,MsClickToPhotonLatency'
function Format-Row([string] $Mode, [string] $Time, [string] $Mbp, [string] $Mbdc, [string] $Until) {
    "larp.exe,1,0x1,DXGI,1,0,0,$Mode,$Time,NA,$Mbp,$Mbdc,0.1,8.0,$Until,NA,0,0,0,0,0,0,0,0,0,0,NA,NA"
}

try {
    # --- 1. Fixture (12 linhas da swap chain 0x1, 2 da 0x2, 1 do dwm.exe) ---
    # MsBetweenPresents: 20,20,20,10,20,120,20,20,300,20,40,20 -> N=12, soma 630.
    # Exibidas: 11 (a 4a não). Sem a 1a exibida (500 ms) e sem a de MsBetweenDisplayChange NA:
    # série 20,20,30,120,20,300,20,40,20 -> N=9, soma 590.
    $r = & $Script $Fixture
    Assert-Near 'fixture Linhas' $r.Linhas 12 0
    Assert-Near 'fixture SwapChains' $r.SwapChains 2 0
    Assert-True 'fixture SwapChain 0x1' ($r.SwapChain -eq '0x1')
    Assert-True 'fixture aviso de swap chains' ($r.Avisos -like '*2 swap chains*')
    Assert-True 'fixture nome' ($r.Ensaio -eq 'A1' -and $r.Cenario -eq 'B' -and $r.Braco -eq 'base' -and $r.Tentativa -eq 1)
    Assert-Near 'fixture FpsApresentacao' $r.FpsApresentacao (1000.0 * 12 / 630)
    Assert-Near 'fixture FpsExibido' $r.FpsExibido (1000.0 * 9 / 590)
    Assert-Near 'fixture NExibido' $r.NExibido 9 0
    Assert-Near 'fixture PctDescartados' $r.PctDescartados (100.0 / 12)
    Assert-Near 'fixture Low1' $r.Low1 (1000.0 / 300)
    Assert-Near 'fixture Low01' $r.Low01 (1000.0 / 300)
    Assert-Near 'fixture P95' $r.P95ms 300
    Assert-Near 'fixture P99' $r.P99ms 300
    Assert-Near 'fixture Trav100' $r.Trav100 2 0
    Assert-Near 'fixture Trav250' $r.Trav250 1 0
    Assert-Near 'fixture JanelaS (cenário B)' $r.JanelaS 60
    Assert-Near 'fixture Trav100PorMin' $r.Trav100PorMin 2
    Assert-Near 'fixture Trav250PorMin' $r.Trav250PorMin 1
    # 0,61 s de captura para uma janela de 60 s: invÃ¡lida por truncamento.
    Assert-True 'fixture captura truncada' ($r.Invalida -like '*captura truncada*' -and -not $r.Erro)

    # --- 2. Recorte por TimeInSeconds: 0,08 a 0,6 s -> linhas de 0,09 a 0,57 s ---
    # MsBetweenPresents 20,120,20,20,300,20 -> N=6, soma 500. Série sem a 1a exibida (30)
    # e sem NA: 120,20,300,20 -> N=4, soma 460. Janela 0,52 s.
    $c = & $Script $Fixture -From 0.08 -Until 0.6
    Assert-Near 'recorte Linhas' $c.Linhas 6 0
    Assert-Near 'recorte FpsApresentacao' $c.FpsApresentacao 12
    Assert-Near 'recorte FpsExibido' $c.FpsExibido (1000.0 * 4 / 460)
    Assert-Near 'recorte PctDescartados' $c.PctDescartados 0
    Assert-Near 'recorte JanelaS' $c.JanelaS 0.52
    Assert-Near 'recorte Trav100PorMin' $c.Trav100PorMin (2 / (0.52 / 60)) 0.01
    Assert-True 'recorte JanelaFonte' ($c.JanelaFonte -eq 'recorte')

    # --- 3. Série 1..200 ms, primeira exibida de 999 ms (fora), PresentMode muda no fim ---
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(($Header -f 'TimeInSeconds'))
    $t = 0.0
    $lines.Add((Format-Row 'Composed: Flip' '0.0' '999.0' '999.0' '1.0'))
    for ($i = 1; $i -le 200; $i++) {
        $t += $i / 1000.0
        $mode = if ($i -eq 200) { 'Hardware: Independent Flip' } else { 'Composed: Flip' }
        $lines.Add((Format-Row $mode $t.ToString('R', $Inv) "$i.0" "$i.0" '1.0'))
    }
    $gen = Join-Path $Tmp '2026-01-01_A1_C_gerado_r1.csv'
    [System.IO.File]::WriteAllLines($gen, $lines)
    $g = & $Script $gen
    Assert-Near 'gerado NExibido' $g.NExibido 200 0
    Assert-Near 'gerado FpsExibido' $g.FpsExibido (1000.0 * 200 / 20100)
    Assert-Near 'gerado Low1 (k=2)' $g.Low1 (1000.0 / 199.5)
    Assert-Near 'gerado Low01 (k=1)' $g.Low01 5
    Assert-Near 'gerado P95 (nearest-rank 190)' $g.P95ms 190
    Assert-Near 'gerado P99 (nearest-rank 198)' $g.P99ms 198
    Assert-Near 'gerado Trav100PorMin (100 em 120 s)' $g.Trav100PorMin 50
    Assert-Near 'gerado Trav250' $g.Trav250 0 0
    Assert-True 'gerado PresentMode invalida' ($g.Invalida -like '*PresentMode mudou*')

    # --- 4. --date_time: o CSV traz o horário local da CAPTURA, sem fuso ---
    # Captura feita em +09:00 (21:00 local = 12:00 UTC), independente do fuso
    # de quem roda o teste: nada aqui usa o horário local do executor.
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(($Header -f 'TimeInDateTime'))
    for ($i = 1; $i -le 5; $i++) {
        $lines.Add((Format-Row 'Composed: Flip' ('2026-12-11 21:00:00.{0}00000000' -f $i) '100.0' '100.0' '1.0'))
    }
    $dt = Join-Path $Tmp 'datetime.csv'
    [System.IO.File]::WriteAllLines($dt, $lines)
    $d = & $Script $dt -Until '2026-12-11T12:00:00.350Z' -CaptureUtcOffset '+09:00'
    Assert-Near 'date_time Linhas (Z, captura +09:00)' $d.Linhas 3 0
    Assert-Near 'date_time NExibido' $d.NExibido 2 0
    Assert-Near 'date_time FpsExibido' $d.FpsExibido 10
    Assert-Near 'date_time JanelaS' $d.JanelaS 0.25
    Assert-True 'date_time limites observados em UTC' (
        $d.PrimeiroPresentUtc -eq '2026-12-11T12:00:00.1000000Z' -and
        $d.UltimoPresentUtc -eq '2026-12-11T12:00:00.3000000Z')
    $d = & $Script $dt -From '2026-12-11 21:00:00.150' -Until '2026-12-11T09:00:00.450-03:00' -CaptureUtcOffset '+09:00'
    Assert-Near 'date_time Linhas (sem fuso e com -03:00)' $d.Linhas 3 0
    Assert-Near 'date_time JanelaS (sem fuso e com -03:00)' $d.JanelaS 0.3
    # Fuso errado: o marcador cai 12 h antes da captura, nenhuma linha.
    $d = & $Script $dt -Until '2026-12-11T12:00:00.350Z' -CaptureUtcOffset '-03:00' 3>$null
    Assert-True 'date_time fuso errado: erro' ($d.Erro -like '*nenhuma linha dentro do recorte*')
    $d = & $Script $dt 3>$null
    Assert-True 'date_time sem -CaptureUtcOffset: erro' ($d.Erro -like '*-CaptureUtcOffset*')
    $threw = $false
    try { & $Script $dt -CaptureUtcOffset '3h' | Out-Null } catch { $threw = $_.Exception.Message -like '*+hh:mm*' }
    Assert-True '-CaptureUtcOffset malformado recusado' $threw
    $threw = $false
    try { & $Script $dt -CaptureUtcOffset '+03:99' | Out-Null } catch { $threw = $_.Exception.Message -like '*+hh:mm*' }
    Assert-True '-CaptureUtcOffset com minutos fora da faixa recusado' $threw

    $negativeOffset = Join-Path $Tmp 'captura -03.csv'
    [IO.File]::WriteAllLines($negativeOffset, @($lines | ForEach-Object { $_.Replace('21:00:00.', '09:00:00.') }))
    $nativeResult = Join-Path $Tmp 'resultado -03.csv'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script $negativeOffset -Until '2026-12-11T12:00:00.350Z' '-CaptureUtcOffset:-03:00' -OutCsv $nativeResult | Out-Null
    Assert-Near 'powershell.exe -File aceita offset negativo' $LASTEXITCODE 0 0
    $nativeRow = Import-Csv -LiteralPath $nativeResult
    Assert-Near 'powershell.exe -File recorta três linhas' $nativeRow.Linhas 3 0
    Assert-True 'powershell.exe -File registra o fim em UTC' ($nativeRow.UltimoPresentUtc -eq '2026-12-11T12:00:00.3000000Z')

    # --- 5. Esquema --v2_metrics é recusado (erro do arquivo, sem abortar) ---
    $v2 = Join-Path $Tmp 'v2.csv'
    [System.IO.File]::WriteAllLines($v2, @('Application,ProcessID,SwapChainAddress,PresentMode,AllowsTearing,CPUStartTime,FrameTime,DisplayedTime', 'larp.exe,1,0x1,Composed: Flip,0,0,16,16'))
    $e = & $Script $v2 3>$null
    Assert-True 'v2_metrics recusado' ($e.Erro -like '*v2_metrics*' -and $null -eq $e.FpsExibido)

    # --- 6. Entrada danificada: erro com arquivo, linha e coluna; o lote continua ---
    $bad = Join-Path $Tmp 'danificados'
    New-Item -ItemType Directory $bad | Out-Null
    function New-Csv([string] $Name, [string[]] $Rows, [string] $Time = 'TimeInSeconds') {
        $all = @(($Header -f $Time)) + $Rows
        [System.IO.File]::WriteAllLines((Join-Path $bad $Name), $all)
    }
    $ok3 = @((Format-Row 'Composed: Flip' '0.1' '100.0' '100.0' '1.0'), (Format-Row 'Composed: Flip' '0.2' '100.0' '100.0' '1.0'), (Format-Row 'Composed: Flip' '0.3' '100.0' '100.0' '1.0'))
    New-Csv 'a_bom.csv' $ok3
    New-Csv 'b_nan.csv' @($ok3[0], (Format-Row 'Composed: Flip' '0.2' '100.0' 'NaN' '1.0'))
    New-Csv 'c_inf.csv' @($ok3[0], (Format-Row 'Composed: Flip' '0.2' 'Infinity' '100.0' '1.0'))
    New-Csv 'd_vazio.csv' @($ok3[0], $ok3[1], (Format-Row 'Composed: Flip' '0.3' '100.0' '100.0' ''))
    New-Csv 'e_texto.csv' @($ok3[0], (Format-Row 'Composed: Flip' '0.2' '1.2.3' '100.0' '1.0'))
    $cut = (Format-Row 'Composed: Flip' '0.3' '100.0' '100.0' '1.0')
    New-Csv 'f_truncado.csv' @($ok3[0], $ok3[1], $cut.Substring(0, $cut.IndexOf(',100.0,')))
    New-Csv 'g_tempo_vazio.csv' @($ok3[0], (Format-Row 'Composed: Flip' '' '100.0' '100.0' '1.0'))
    New-Csv 'h_sem_exibidos.csv' @((Format-Row 'Composed: Flip' '0.1' '100.0' 'NA' 'NA'), (Format-Row 'Composed: Flip' '0.2' '100.0' 'NA' 'NA'))
    $res = @(& $Script (Join-Path $bad '*.csv') 3>$null)
    $by = @{}; foreach ($x in $res) { $by[$x.Arquivo] = $x }
    Assert-Near 'lote: todos os arquivos voltam' $res.Count 8 0
    Assert-True 'lote: arquivo bom medido' (-not $by['a_bom.csv'].Erro -and $by['a_bom.csv'].NExibido -eq 2)
    Assert-True 'NaN: erro com linha e coluna' ($by['b_nan.csv'].Erro -like '*b_nan.csv: linha 3, coluna MsBetweenDisplayChange*não é finito*')
    Assert-True 'infinito: erro com linha e coluna' ($by['c_inf.csv'].Erro -like '*c_inf.csv: linha 3, coluna MsBetweenPresents*não é finito*')
    Assert-True 'MsUntilDisplayed vazio: erro, não descarte' ($by['d_vazio.csv'].Erro -like '*linha 4, coluna MsUntilDisplayed*vazia*' -and $null -eq $by['d_vazio.csv'].PctDescartados)
    Assert-True 'texto malformado: erro com linha e coluna' ($by['e_texto.csv'].Erro -like '*linha 3, coluna MsBetweenPresents*não é número*')
    Assert-True 'linha truncada: erro' ($by['f_truncado.csv'].Erro -like '*linha 4, coluna Ms*vazia*')
    Assert-True 'tempo vazio: erro' ($by['g_tempo_vazio.csv'].Erro -like '*linha 3, coluna TimeInSeconds*vazia*')
    Assert-True 'série vazia: inválida' ($by['h_sem_exibidos.csv'].Invalida -like '*série exibida vazia*' -and $by['h_sem_exibidos.csv'].PctDescartados -eq 100)

    # --- 7. -OutCsv com ponto decimal ---
    $out = Join-Path $Tmp 'saida.csv'
    & $Script $Fixture -OutCsv $out | Out-Null
    Assert-True 'OutCsv com ponto decimal' ((Get-Content -Raw $out) -match '"19\.0476"')

    # --- 8. -Summary só agrega as tentativas válidas das anotações ---
    $sum = Join-Path $Tmp 'resumo'
    New-Item -ItemType Directory $sum | Out-Null
    function New-Steady([string] $Name, [double] $Ms, [double] $Seconds, [string] $LastMode = 'Composed: Flip') {
        $rows = New-Object System.Collections.Generic.List[string]
        $rows.Add(($Header -f 'TimeInSeconds'))
        $n = [int]($Seconds * 1000 / $Ms)
        for ($i = 0; $i -le $n; $i++) {
            $mode = if ($i -eq $n) { $LastMode } else { 'Composed: Flip' }
            $rows.Add((Format-Row $mode ($i * $Ms / 1000).ToString('R', $Inv) $Ms.ToString('R', $Inv) $Ms.ToString('R', $Inv) '1.0'))
        }
        [System.IO.File]::WriteAllLines((Join-Path $sum $Name), $rows)
    }
    New-Steady '2026-01-01_A0_C_base_r1.csv' 100 120
    New-Steady '2026-01-01_A0_C_base_r2.csv' 50 120
    New-Steady '2026-01-01_A0_C_base_r3.csv' 25 120                                  # valida=nao
    New-Steady '2026-01-01_A0_C_base_r4.csv' 25 120 'Hardware: Independent Flip'     # PresentMode muda
    New-Steady '2026-01-01_A0_C_base_r5.csv' 25 60                                   # truncada
    New-Steady '2026-01-01_A0_C_base_r6.csv' 25 120                                  # sem anotação
    $notes = Join-Path $Tmp 'anotacoes.csv'
    [System.IO.File]::WriteAllLines($notes, @(
        'data;hora_inicio;ensaio;cenario;braco;tentativa;arquivo;referencia;manifesto;runs;fsr_pedido;agility_ok;launch_ok;exit_code;crash;valida;motivo;obs',
        '2026-01-01;10:00;A0;C;base;r1;2026-01-01_A0_C_base_r1;base;loaded;x;;sim;sim;0;nao;sim;;',
        '2026-01-01;10:10;A0;C;base;r2;2026-01-01_A0_C_base_r2;base;loaded;x;;sim;sim;0;nao;Sim;;',
        '2026-01-01;10:20;A0;C;base;r3;2026-01-01_A0_C_base_r3;base;loaded;x;;sim;sim;0;nao;nao;alt-tab;',
        '2026-01-01;10:30;A0;C;base;r4;2026-01-01_A0_C_base_r4;base;loaded;x;;sim;sim;0;nao;sim;;',
        '2026-01-01;10:40;A0;C;base;r5;2026-01-01_A0_C_base_r5.csv;base;loaded;x;;sim;sim;0;nao;sim;;'))
    $threw = $false
    try { & $Script (Join-Path $sum '*.csv') -Summary | Out-Null } catch { $threw = $_.Exception.Message -like '*-Anotacoes*' }
    Assert-True 'Summary sem -Anotacoes recusado' $threw
    $s = & $Script (Join-Path $sum '*.csv') -Summary -Anotacoes $notes
    Assert-Near 'Summary Tentativas (só válidas)' $s.Tentativas 2 0
    Assert-True 'Summary Arquivos' ($s.Arquivos -eq '2026-01-01_A0_C_base_r1.csv 2026-01-01_A0_C_base_r2.csv')
    Assert-True 'Summary exclui valida=nao' ($s.Excluidos -like '*base_r3.csv (valida=nao)*')
    Assert-True 'Summary exclui PresentMode' ($s.Excluidos -like '*base_r4.csv (PresentMode mudou*')
    Assert-True 'Summary exclui truncada' ($s.Excluidos -like '*base_r5.csv (captura truncada*')
    Assert-True 'Summary exclui sem anotação' ($s.Excluidos -like '*base_r6.csv (valida=sem anotação)*')
    Assert-True 'Summary avisa n < 3' ($s.Avisos -like 'menos de 3 tentativas válidas (2)*')
    Assert-Near 'Summary FpsExibido (mediana de 10 e 20)' $s.FpsExibido 15
    Assert-Near 'Summary FpsExibidoMin' $s.FpsExibidoMin 10
    Assert-Near 'Summary FpsExibidoMax' $s.FpsExibidoMax 20
    $v = @(& $Script (Join-Path $sum '*_r3.csv') -Anotacoes $notes)
    Assert-True 'coluna Valida por arquivo' ($v[0].Valida -eq 'nao')

    # --- 9. O script não inicia processos ---
    $src = Get-Content -Raw $Script
    Assert-True 'sem Start-Process/Invoke-Expression/Invoke-Item/cmd/rede' (-not ($src -match '(?i)Start-Process|Invoke-Expression|Invoke-Item|\bcmd(\.exe)?\s|Invoke-WebRequest|Invoke-RestMethod|DownloadFile'))
} finally {
    Remove-Item $Tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($script:Failures -gt 0) {
    Write-Host "$($script:Failures) de $($script:Checks) verificações falharam" -ForegroundColor Red
    exit 1
}
Write-Host "OK: $($script:Checks) verificações" -ForegroundColor Green
exit 0
