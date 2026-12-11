$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ('rc4-report-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try {
    $start = [datetime]::ParseExact('2026-01-01 09:00:00','yyyy-MM-dd HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)
    $header = 'Application,SwapChainAddress,PresentMode,AllowsTearing,TimeInDateTime,MsBetweenPresents,MsBetweenDisplayChange,MsUntilDisplayed'
    $data = @($header) + @(for ($i=0; $i -le 1200; $i++) {
        $time=$start.AddMilliseconds(50 * $i).ToString('yyyy-MM-dd HH:mm:ss.fffffff')
        "larp.exe,0x1,Composed: Flip,0,$time,50,50,1"
    })
    foreach ($n in 1..5) {
        $arm = if ($n -ge 4) { '720p-r0' } else { 'base' }
        $stem = "2026-01-01_A0_B_${arm}_r$n"
        $dir = Join-Path $root $stem
        New-Item -ItemType Directory -Path $dir | Out-Null
        @{
            Mode='Run'; Scenario='B'; Arm=$arm; Experiment='A0'; Stem=$stem; Offset='-03:00'
            StartUtc='2026-01-01T12:00:00Z'; FrameGeneration='off'; ExitCode=0; CaptureExit=0
        } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $dir 'run.json') -Encoding UTF8
        [IO.File]::WriteAllLines((Join-Path $dir "$stem-1.csv"), [string[]]$data)
        $review = if ($n -eq 3) { 'pendente' } else { 'sim' }
        Set-Content -LiteralPath (Join-Path $dir 'review.txt') -Value $review
        $log = @(
            '2026-01-01T11:59:59Z INFO pipeline warm manifest: loaded',
            "2026-01-01T12:00:30Z INFO card memory: the card's own in use 6100 MB of a budget of 7000 MB, the PC's shared with the card in use 800 MB of a budget of 8100 MB",
            '2026-01-01T12:00:30Z INFO memory: process commit 5900 MB; system commit 11200 of 21000 MB'
        )
        if ($n -ne 4) { $log += '2026-01-01T11:59:59Z INFO fsr: the title context made runs=4.1.2' }
        if ($n -eq 2) { $log += '2026-01-01T12:00:17Z INFO 20 fps (2 being made)' }
        $log | Set-Content -LiteralPath (Join-Path $dir 'play.log') -Encoding UTF8
    }
    $captures = @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.csv')
    $original = $captures | Get-FileHash | ForEach-Object Hash
    $report = Join-Path $root 'report.md'
    & (Join-Path $PSScriptRoot '..\Export-RC4Report.ps1') -RunsPath $root -ReportPath $report | Out-Null
    $text = Get-Content -Raw -Encoding UTF8 -LiteralPath $report
    if ($text -notmatch '\| A0/B/base \| 1/3 \| 0 \| 20 \[20.*20\] \| 20 \| 50 \|') { throw 'Resumo mediano ou filtro de validade divergente.' }
    if ($text -notmatch '\| A0/B/720p-r0 \| 1/2 \| 0 \| 20' -or $text -notmatch 'contexto FSR com upscaler do layer desligado') { throw 'Validade do braço 720p-r0 divergente.' }
    $current = $captures | Get-FileHash | ForEach-Object Hash
    if (Compare-Object $original $current) { throw 'Relatorio modificou uma captura bruta.' }
    if ($text -notmatch 'compila..o durante a janela' -or $text -notmatch 'validade manual pendente') { throw 'Motivos de exclusao ausentes.' }
    if ($text -notmatch '\| 4\.1\.2 \| . \| 6100 \| 800 \| 5900/11200 \|') { throw 'Telemetria de memoria divergente.' }
    Write-Host 'OK: resumo, janelas UTC, validade manual e memoria.'
} finally {
    $resolved = (Get-Item -LiteralPath $root).FullName
    if ($resolved -eq [IO.Path]::GetFullPath($root)) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}
