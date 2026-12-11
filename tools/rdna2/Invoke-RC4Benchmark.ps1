[CmdletBinding()]
param(
    [ValidateSet('Plan','Seed','Warmup','Run')][string]$Mode = 'Plan',
    [ValidateSet('A','B','C','D','E')][string]$Scenario = 'C',
    [ValidateSet('base','r0','fsr31','720p','720p-r0','seriesx','card6144','stream3072')][string]$Arm = 'base',
    [ValidatePattern('^A[0-6]$')][string]$Experiment = 'A0',
    [ValidateRange(1,999)][int]$Attempt = 1,
    [string]$GameExe,
    [switch]$ElevateCapture
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$bench = 'P:\larp-bench'
$work = Join-Path $bench 'work'
$reference = Join-Path $bench 'ref'
$exe = Join-Path $bench 'pkg\bin\larp.exe'
$shaders = Join-Path $bench 'pkg\bin\shader-replace'
$presentMon = Join-Path $bench 'tools\PresentMon-2.3.1-x64.exe'
$data = Join-Path $work 'data'
$cache = Join-Path $work "cache-$Arm"
$dataRef = Join-Path $reference 'data'
$cacheRef = Join-Path $reference "cache-$Arm"
$console = if ($Arm -eq 'seriesx') { 'series-x' } else { 'series-s' }
$resolution = if ($Arm -in @('720p','720p-r0')) { '1280x720' } else { '1920x1080' }
$upscaler = if ($Arm -in @('r0','720p-r0')) { 'off' } else { 'fsr' }
$provider = if ($Arm -eq 'fsr31') { '3.1' } else { '' }
$seconds = @{ A=3600; B=60; C=120; D=90; E=3000 }[$Scenario]

function Assert-NoLink([string]$Path) {
    $current = [IO.Path]::GetFullPath($Path)
    while ($current) {
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Link no caminho: $current" }
        }
        $current = [IO.Path]::GetDirectoryName($current)
    }
}

function Assert-Tree([string]$Path) {
    Assert-NoLink $Path
    if (Test-Path -LiteralPath $Path -PathType Container) {
        $link = Get-ChildItem -LiteralPath $Path -Recurse -Force -Attributes ReparsePoint -ErrorAction Stop | Select-Object -First 1
        if ($link) { throw "Link na árvore: $($link.FullName)" }
    }
}

function Reset-Work([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path)
    if ($full -ne $data -and $full -ne $cache) { throw "Diretório de trabalho inesperado: $full" }
    Assert-Tree $full
    if (Test-Path -LiteralPath $full) { Remove-Item -LiteralPath $full -Recurse -Force }
    New-Item -ItemType Directory -Path $full | Out-Null
}

function Copy-Tree([string]$Source, [string]$Target) {
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw "Referência ausente: $Source" }
    Assert-Tree $Source
    Assert-Tree $Target
    robocopy.exe $Source $Target /E /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Falha na cópia de $Source (robocopy $LASTEXITCODE)" }
}

function Save-Reference([string]$Source, [string]$Destination, [string]$Subfolder) {
    $pending = Join-Path $reference ('pending-' + [guid]::NewGuid().ToString('N'))
    $target = if ($Subfolder) { Join-Path $pending $Subfolder } else { $pending }
    Copy-Tree $Source $target
    [IO.Directory]::Move($pending, $Destination)
}

function Test-Package {
    $expected = @{
        'pkg\bin\larp.exe'='0D6F00101B8894D278F3053086C03633C3ACB26AB3324B5D0E95881F41543E0A'
        'pkg\bin\D3D12\D3D12Core.dll'='70A6D47D335B4A15180544C01A35B84474522A369DC582D85FE057313A3AEAA0'
        'pkg\bin\D3D12\d3d12SDKLayers.dll'='3140822F550003D322B0A0681E0C40AF7364C561296A1D7EEB96B3258C9CD32D'
        'pkg\bin\fsr\amd_fidelityfx_loader_dx12.dll'='E2191D3C0828BE45EB8AFFD4E3EC0378F2293ADC345B772A7170EDCF3B021ECB'
        'pkg\bin\fsr\amd_fidelityfx_upscaler_dx12.dll'='AAD4FCCCCB29084A655F9A4F9F613BD22C8C03FB4A0F8840148CC6543B4CCACE'
        'pkg\bin\fsr\amd_fidelityfx_framegeneration_dx12.dll'='E6843252F58B0341A0D80F6A20BC0D840643EE95BC48C22CAC08745344577BB6'
        'tools\PresentMon-2.3.1-x64.exe'='364E5D98D4D134BD54DD25C22ED2CA2F4883F8BC3ED6502BEE0C151E3436D30C'
    }
    Assert-Tree (Join-Path $bench 'pkg')
    foreach ($relative in $expected.Keys) {
        $file = Join-Path $bench $relative
        Assert-NoLink $file
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expected[$relative]) {
            throw "SHA-256 divergente: $relative"
        }
    }
    foreach ($binary in Get-ChildItem -LiteralPath (Join-Path $bench 'pkg') -File -Recurse |
        Where-Object { $_.Extension -in @('.dll','.exe') }) {
        if (-not $expected.ContainsKey($binary.FullName.Substring($bench.Length + 1))) { throw "Binário extra: $($binary.Name)" }
    }
    $shaderFiles = @(Get-ChildItem -LiteralPath $shaders -Recurse -File | Sort-Object FullName)
    $inventoryPath = Join-Path $bench 'shader-replace.sha256.txt'
    Assert-NoLink $inventoryPath
    if ((Get-FileHash -LiteralPath $inventoryPath).Hash -ne '84B775C7703E03008940EC00AA01145E97B0C0943B4BE17F3BA7DEAB9908ED78') { throw 'Inventário de shaders alterado.' }
    $expectedShaders = Get-Content -LiteralPath $inventoryPath
    $actualShaders = $shaderFiles | ForEach-Object {
        (Get-FileHash -LiteralPath $_.FullName).Hash + '  ' + $_.FullName.Substring($shaders.Length + 1)
    }
    if ($shaderFiles.Count -ne 247 -or @(Compare-Object $expectedShaders $actualShaders).Count) {
        throw 'Inventário dos shaders diverge da cópia RC4 verificada.'
    }
}

function Join-Arguments([string[]]$Values) {
    ($Values | ForEach-Object { '"' + $_ + '"' }) -join ' '
}

Test-Package
[pscustomobject]@{ Mode=$Mode; Scenario=$Scenario; Arm=$Arm; Resolution=$resolution; Console=$console
    Upscaler=$upscaler; ProviderRequested=$provider; FrameGeneration='off'; Seconds=$seconds; Package='verified' }
if ($Mode -eq 'Plan') { return }

if (-not $GameExe) { throw 'Informe -GameExe com o caminho local da sua cópia legítima.' }
$game = Get-Item -LiteralPath $GameExe
if ($game.PSIsContainer -or $game.Extension -ne '.exe' -or $game.FullName.StartsWith("$bench\", [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use o executável do jogo fora da pasta de bancada.'
}
if ($game.Name -ieq 'larp.exe') { throw 'GameExe deve apontar para o título, não para o larp.' }

Assert-NoLink $work
Assert-NoLink $reference
New-Item -ItemType Directory -Force -Path $work,$reference | Out-Null
$lockPath = Join-Path $work 'benchmark.lock'
Assert-NoLink $lockPath
try { $lock = [IO.File]::Open($lockPath, 'OpenOrCreate','ReadWrite','None') }
catch [IO.IOException] { throw 'Já existe uma execução usando esta bancada.' }
$pm = $null
$session = $null
$launcher = $null
try {
    if (Get-Process -Name 'larp' -ErrorAction SilentlyContinue) { throw 'Feche a instância de larp já em execução.' }
    if ($Mode -eq 'Seed' -and (Test-Path -LiteralPath $dataRef)) { throw "Já existe referência de saves: $dataRef" }
    if ($Mode -eq 'Warmup' -and (Test-Path -LiteralPath $cacheRef)) { throw "Já existe referência aquecida: $cacheRef" }
    if ($Mode -ne 'Seed' -and -not (Test-Path -LiteralPath $dataRef -PathType Container)) { throw 'Prepare uma referência com -Mode Seed.' }
    Assert-Tree $cacheRef
    if ($Mode -eq 'Run' -and $Scenario -ne 'A' -and
        -not (Get-ChildItem -LiteralPath $cacheRef -Recurse -File -Filter 'warm-manifest-v1.bin' -ErrorAction SilentlyContinue | Select-Object -First 1)) {
        throw 'Prepare a referência do braço com -Mode Warmup.'
    }

    $stem = '{0}_{1}_{2}_{3}_r{4}' -f (Get-Date -Format 'yyyy-MM-dd'),$Experiment,$Scenario,$Arm,$Attempt
    $parent = if ($Mode -eq 'Run') { Join-Path $bench 'runs' } else { Join-Path $bench 'preparation' }
    $name = if ($Mode -eq 'Run') { $stem } else { "$Mode-$Arm-$([guid]::NewGuid().ToString('N'))" }
    $out = Join-Path $parent $name
    Assert-NoLink $out
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    New-Item -ItemType Directory -Path $out | Out-Null

    if ($Mode -eq 'Seed') {
        # Valida links antes de sondar, para nunca enumerar o alvo de uma junction.
        Assert-Tree $data
        if ((Test-Path -LiteralPath $data -PathType Container) -and (Get-ChildItem -LiteralPath $data -Force | Select-Object -First 1)) {
            # Seed anterior sem referência salva: preserva work\data antes de limpá-lo.
            Copy-Tree $data (Join-Path $out 'work-data-anterior')
            Write-Host "Conteúdo anterior de work\data preservado em $(Join-Path $out 'work-data-anterior')"
        }
    }
    Reset-Work $data
    Reset-Work $cache
    if ($Mode -ne 'Seed') { Copy-Tree $dataRef $data }
    if ($Mode -eq 'Run' -and $Scenario -ne 'A') { Copy-Tree $cacheRef $cache }
    Get-ChildItem -LiteralPath $data -Directory | ForEach-Object {
        @('[picture]',"resolution = $resolution","upscaler = $upscaler",'frame_generation = off','frame_rate = 240') |
            Set-Content -LiteralPath (Join-Path $_.FullName 'settings.ini') -Encoding ASCII
    }

    $meta = [ordered]@{ Mode=$Mode; Scenario=$Scenario; Arm=$Arm; Experiment=$Experiment; Attempt=$Attempt
        Stem=$stem; Offset=(Get-Date).ToString('zzz'); StartUtc=''; ExitCode=$null; CaptureExit=$null
        Resolution=$resolution; Console=$console; RequestedProvider=$provider; FrameGeneration='off'; Cap=240
        Cache=if ($Mode -eq 'Run' -and $Scenario -ne 'A') { 'warm' } else { 'cold' } }
    $metaPath = Join-Path $out 'run.json'
    $meta | ConvertTo-Json | Set-Content -LiteralPath $metaPath -Encoding UTF8
    if ($Mode -eq 'Run') {
        $session = 'LarpBench-' + [guid]::NewGuid().ToString('N')
        $capture = @('--process_name','larp.exe','--output_file',(Join-Path $out "$stem.csv"),
            '--date_time','--timed',"$seconds",'--terminate_after_timed','--terminate_on_proc_exit','--session_name',$session)
        if ($Scenario -ne 'A') { $capture += @('--delay','5','--hotkey','ALT+SHIFT+F11') }
        $capture | Set-Content -LiteralPath (Join-Path $out 'capture-arguments.txt') -Encoding UTF8
        $pmArgs = @{ FilePath=$presentMon; ArgumentList=(Join-Arguments $capture); PassThru=$true; WindowStyle='Hidden' }
        if ($ElevateCapture) { $pmArgs.Verb='RunAs' }
        $pm = Start-Process @pmArgs
        if ($pm.WaitForExit(1500)) { throw "PresentMon encerrou antes do jogo (código $($pm.ExitCode)). Confira privilégios da captura." }
    }

    $envSettings = @{
        LARP_DATA_DIR=$data; LARP_CACHE_DIR=$cache; LARP_PIPELINE_CACHE_DIR=(Join-Path $cache 'pipelines')
        LARP_SHADER_REPLACE=$shaders; LARP_DISPLAY_MODE='borderless'; LARP_FRAME_GENERATION='off'
        LARP_RESOLUTION=$resolution; LARP_UPSCALER=$upscaler; LARP_FRAME_RATE='240'; NO_COLOR='1'
        TEMP=(Join-Path $work 'tmp'); TMP=(Join-Path $work 'tmp')
    }
    Assert-NoLink $envSettings.TEMP
    New-Item -ItemType Directory -Force -Path $envSettings.TEMP | Out-Null
    if ($provider) { $envSettings.LARP_FSR_VERSION=$provider }
    $runArgs = @('run',$game.FullName,'--console',$console,'--execute')
    if ($Arm -eq 'card6144') { $runArgs += @('--card-budget','6144') }
    if ($Arm -eq 'stream3072') { $runArgs += @('--stream-budget','3072') }
    $meta.StartUtc = [datetime]::UtcNow.ToString('o')
    $envBefore = @{}
    Get-ChildItem Env: | Where-Object { $_.Name -match '^(LARP_|DARNER_|VKD3D_|RUST_LOG$|NO_COLOR$|TEMP$|TMP$)' } |
        ForEach-Object { $envBefore[$_.Name]=$_.Value; Remove-Item -LiteralPath "Env:$($_.Name)" }
    try {
        foreach ($key in $envSettings.Keys) { Set-Item -LiteralPath "Env:$key" -Value $envSettings[$key] }
        $launcher = Start-Process -FilePath $exe -ArgumentList (Join-Arguments $runArgs) -WorkingDirectory (Join-Path $bench 'pkg') -NoNewWindow -PassThru -RedirectStandardError (Join-Path $out 'play.log') -RedirectStandardOutput (Join-Path $out 'stdout.txt')
        # PS 5.1: com -NoNewWindow/-Redirect*, ExitCode fica nulo se o handle não for aberto antes do fim do processo.
        $launcherHandle = $launcher.Handle
    } finally {
        foreach ($key in $envSettings.Keys) { Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue }
        foreach ($key in $envBefore.Keys) { Set-Item -LiteralPath "Env:$key" -Value $envBefore[$key] }
    }
    if ($Mode -eq 'Seed') { Write-Host 'Crie os saves de bancada e saia pelo menu.' }
    if ($Mode -eq 'Warmup') { Write-Host 'Carregue o save e percorra o trajeto fixo antes de sair pelo menu.' }
    if ($Mode -eq 'Run' -and $Scenario -ne 'A') { Write-Host 'No início do trajeto, pressione Alt+Shift+F11 e aguarde a duração do cenário mais 5 s antes de sair.' }
    $launcher.WaitForExit()
    $meta.ExitCode=$launcher.ExitCode
    if ($pm -and $pm.WaitForExit(10000)) { $meta.CaptureExit=$pm.ExitCode }
    $meta | ConvertTo-Json | Set-Content -LiteralPath $metaPath -Encoding UTF8
    if ($null -eq $meta.ExitCode) { throw "larp.exe encerrou sem código de saída legível; sessão inválida. Consulte $out." }

    if ($Mode -eq 'Seed' -and $meta.ExitCode -eq 0) {
        $titles = @(Get-ChildItem -LiteralPath $data -Directory | Where-Object {
            $_.Name -match '^[0-9a-f]{8}$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'saves') -PathType Container)
        })
        if ($titles.Count -ne 1) { throw 'Salve ao menos uma vez dentro do jogo de bancada antes de sair.' }
        $saves = Join-Path $titles[0].FullName 'saves'
        Assert-Tree $saves
        if (-not (Get-ChildItem -LiteralPath $saves -Recurse -File -Force | Select-Object -First 1)) {
            throw 'A pasta isolada de saves ficou vazia.'
        }
        Save-Reference $saves $dataRef "$($titles[0].Name)\saves"
    }
    if ($Mode -eq 'Warmup' -and $meta.ExitCode -eq 0) {
        if ($Arm -eq 'fsr31') {
            $runs = @(Select-String -LiteralPath (Join-Path $out 'play.log') -Pattern '\bruns="?(?<provider>[0-9][0-9.]*|\?)' -AllMatches |
                ForEach-Object { $_.Matches } | ForEach-Object { $_.Groups['provider'].Value } | Sort-Object -Unique)
            if ($runs.Count -ne 1 -or $runs[0] -notmatch '^3\.1\.') {
                throw "FSR 3.1.x efetivo não confirmado. Consulte $out antes de tentar medir este braço."
            }
        }
        if (-not (Get-ChildItem -LiteralPath $cache -Recurse -File -Filter 'warm-manifest-v1.bin' | Select-Object -First 1)) {
            throw 'A sessão terminou sem manifesto warm.'
        }
        Save-Reference $cache $cacheRef
    }
    if ($Mode -eq 'Run') {
        'pendente' | Set-Content -LiteralPath (Join-Path $out 'review.txt') -Encoding ASCII
    }
    Write-Host "Arquivos da sessão em $out"
} finally {
    try {
        if ($pm -and -not $pm.HasExited) {
            $stop = @{FilePath=$presentMon; ArgumentList=(Join-Arguments @('--session_name',$session,'--terminate_existing_session')); WindowStyle='Hidden'}
            if ($ElevateCapture) { $stop.Verb='RunAs' }
            Start-Process @stop
        }
    } finally { $lock.Dispose() }
}
