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
    Assert-True 'gerado aviso de PresentMode' ($g.Avisos -like '*PresentMode mudou*')

    # --- 4. --date_time com recorte por horário UTC (Z), independente do fuso da máquina ---
    $base = [DateTimeOffset]::Parse('2026-12-11T12:00:00Z', $Inv).LocalDateTime
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add(($Header -f 'TimeInDateTime'))
    for ($i = 1; $i -le 5; $i++) {
        $ti = $base.AddMilliseconds(100 * $i)
        $stamp = $ti.ToString('yyyy-M-d H:mm:ss', $Inv) + '.' + ($ti.Millisecond * 1000000).ToString('000000000', $Inv)
        $lines.Add((Format-Row 'Composed: Flip' $stamp '100.0' '100.0' '1.0'))
    }
    $dt = Join-Path $Tmp 'datetime.csv'
    [System.IO.File]::WriteAllLines($dt, $lines)
    $d = & $Script $dt -Until '2026-12-11T12:00:00.350Z'
    Assert-Near 'date_time Linhas' $d.Linhas 3 0
    Assert-Near 'date_time NExibido' $d.NExibido 2 0
    Assert-Near 'date_time FpsExibido' $d.FpsExibido 10
    Assert-Near 'date_time JanelaS' $d.JanelaS 0.25

    # --- 5. Esquema --v2_metrics é recusado ---
    $v2 = Join-Path $Tmp 'v2.csv'
    [System.IO.File]::WriteAllLines($v2, @('Application,ProcessID,SwapChainAddress,PresentMode,AllowsTearing,CPUStartTime,FrameTime,DisplayedTime', 'larp.exe,1,0x1,Composed: Flip,0,0,16,16'))
    $threw = $false
    try { & $Script $v2 | Out-Null } catch { $threw = $_.Exception.Message -like '*v2_metrics*' }
    Assert-True 'v2_metrics recusado' $threw

    # --- 6. -OutCsv com ponto decimal e -Summary ---
    $out = Join-Path $Tmp 'saida.csv'
    & $Script $Fixture -OutCsv $out | Out-Null
    Assert-True 'OutCsv com ponto decimal' ((Get-Content -Raw $out) -match '"19\.0476"')
    Copy-Item $Fixture (Join-Path $Tmp '2026-01-01_A1_B_base_r1.csv')
    Copy-Item $Fixture (Join-Path $Tmp '2026-01-01_A1_B_base_r2.csv')
    $s = & $Script (Join-Path $Tmp '2026-01-01_A1_B_base_r*.csv') -Summary
    Assert-Near 'Summary Tentativas' $s.Tentativas 2 0
    Assert-Near 'Summary FpsExibido (mediana)' $s.FpsExibido (1000.0 * 9 / 590)
    Assert-Near 'Summary FpsExibidoMin' $s.FpsExibidoMin (1000.0 * 9 / 590)
    Assert-Near 'Summary FpsExibidoMax' $s.FpsExibidoMax (1000.0 * 9 / 590)

    # --- 7. O script não inicia processos ---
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
