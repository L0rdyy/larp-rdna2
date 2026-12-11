$ErrorActionPreference = 'Stop'
# Reproduz o ExitCode nulo do Windows PowerShell 5.1 com processos fictícios e confere a correção no script.
# Não inicia o jogo, o larp.exe nem o PresentMon.
$root = Join-Path ([IO.Path]::GetTempPath()) ('rc4-exitcode-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
$failures = 0
function Assert-That([bool]$Condition, [string]$Message) {
    if ($Condition) { Write-Host "ok   $Message" } else { Write-Host "FAIL $Message"; $script:failures++ }
}
function Start-Fake([int]$Code, [switch]$CacheHandle) {
    # Mesmo padrão do launcher em Invoke-RC4Benchmark.ps1.
    $p = Start-Process -FilePath 'powershell.exe' -ArgumentList "-NoProfile -NonInteractive -Command exit $Code" -NoNewWindow -PassThru -RedirectStandardError (Join-Path $root "err-$Code.txt") -RedirectStandardOutput (Join-Path $root "out-$Code.txt")
    if ($CacheHandle) { $null = $p.Handle }
    $p.WaitForExit()
    $p.ExitCode
}
try {
    foreach ($code in 5, 0) {
        $raw = Start-Fake $code
        if ($PSVersionTable.PSVersion.Major -le 5) {
            Assert-That ($null -eq $raw) "PS 5.1 sem handle em cache: exit $code vira ExitCode nulo (bug reproduzido)"
        } else {
            Write-Host "info PowerShell $($PSVersionTable.PSVersion): exit $code sem handle devolveu [$raw]"
        }
        $fixed = Start-Fake $code -CacheHandle
        Assert-That ($fixed -is [int] -and $fixed -eq $code) "com handle em cache: exit $code devolve $code"
    }
    # O PresentMon usa -WindowStyle Hidden sem -NoNewWindow/-Redirect (ShellExecute), que preserva o handle.
    $pm = Start-Process -FilePath 'powershell.exe' -ArgumentList '-NoProfile -NonInteractive -Command exit 7' -PassThru -WindowStyle Hidden
    Assert-That ($pm.WaitForExit(30000) -and $pm.ExitCode -eq 7) 'padrão do PresentMon (WindowStyle Hidden) devolve o código sem ajuste'

    # Um ExitCode nulo nunca pode ser lido como sucesso nas condições do script.
    $meta = @{ ExitCode = $null }
    Assert-That (-not ($meta.ExitCode -eq 0)) 'ExitCode nulo não satisfaz -eq 0'

    $scriptPath = Join-Path $PSScriptRoot '..\Invoke-RC4Benchmark.ps1'
    $lines = @(Get-Content -LiteralPath $scriptPath -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
    $start = [array]::FindIndex([string[]]$lines, [Predicate[string]]{ param($l) $l -like '$launcher = Start-Process*-NoNewWindow*-PassThru*' })
    Assert-That ($start -ge 0 -and $lines[$start + 1] -eq '$launcherHandle = $launcher.Handle') 'script faz cache do handle logo após o Start-Process do launcher'
    $read = [array]::IndexOf([string[]]$lines, '$meta.ExitCode=$launcher.ExitCode')
    $guard = [array]::FindIndex([string[]]$lines, [Predicate[string]]{ param($l) $l -like 'if ($null -eq $meta.ExitCode) { throw*' })
    $firstSave = [array]::FindIndex([string[]]$lines, [Predicate[string]]{ param($l) $l -like 'if ($Mode -eq ''Seed'' -and $meta.ExitCode -eq 0)*' })
    Assert-That ($read -ge 0 -and $guard -gt $read -and $guard -lt $firstSave) 'script trata ExitCode nulo como erro explícito antes de salvar referências'
    $preserve = [array]::FindIndex([string[]]$lines, [Predicate[string]]{ param($l) $l -like 'Copy-Tree $data (Join-Path $out*' })
    $reset = [array]::IndexOf([string[]]$lines, 'Reset-Work $data')
    Assert-That ($preserve -ge 0 -and $preserve -lt $reset) 'Seed preserva work\data antes do Reset-Work'

    # Copy-Tree, usado na preservação, copia saves aninhados sem perder arquivos.
    $ast = [Management.Automation.Language.Parser]::ParseFile((Resolve-Path $scriptPath), [ref]$null, [ref]$null)
    foreach ($name in 'Assert-NoLink','Assert-Tree','Copy-Tree') {
        $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
        . ([scriptblock]::Create($fn.Extent.Text))
    }
    $src = Join-Path $root 'data\0123abcd\saves'
    New-Item -ItemType Directory -Path $src | Out-Null
    'save' | Set-Content -LiteralPath (Join-Path $src 'slot1.sav')
    $dst = Join-Path $root 'preparation\Seed-x\work-data-anterior'
    Copy-Tree (Join-Path $root 'data') $dst
    Assert-That (Test-Path -LiteralPath (Join-Path $dst '0123abcd\saves\slot1.sav')) 'Copy-Tree preserva os saves da sessão anterior'
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
if ($failures) { throw "$failures verificação(ões) falharam." }
Write-Host 'Test-RC4LauncherExitCode: todas as verificações passaram.'
exit 0
