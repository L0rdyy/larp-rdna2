# Primeira sessão de benchmark da RC4

Esta sessão é iniciada pelo mantenedor na RX 6600. Use somente sua cópia legítima e autorizada, fora de `P:\larp-bench`. A comparação usa o cenário C, com Series S, mesmo save, trajeto, driver, cap 240 e **geração de quadros desligada** em todos os braços.

Na RC4, desligar o upscaler do layer mantém o upscaler interno do título, que renderiza a dois terços da resolução de saída. Os dois braços pedidos como “sem upscaling” medem essa condição. O teste mede FPS sem quadros gerados. [Configuração original da RC4](https://github.com/L0rdyy/larp-rdna2/blob/2554c234/crates/larp-game/src/settings.rs#L399-L405)

| Ordem | Braço | Saída | Upscaler do layer |
|---|---|---|---|
| 1 | `720p-r0` | 1280×720 | Desligado |
| 2 | `r0` | 1920×1080 | Desligado |
| 3 | `base` | 1920×1080 | FSR automático |
| 4 | `fsr31` | 1920×1080 | FSR 3.1, se confirmado no aquecimento |

## 1. Conferir a bancada

Abra o **Windows PowerShell** normal. Rode um comando de cada vez e use a mesma janela durante a sessão. Se já houver uma política corporativa que bloqueia scripts, consulte a política do computador de destino. O escopo `Process` vale até fechar a janela. [Políticas de execução do PowerShell](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-5.1)

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
```

```powershell
Set-Location -LiteralPath 'P:\larp-bench\scripts'
```

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Plan -Scenario C -Arm 720p-r0
```

Confira `Package = verified`, `Resolution = 1280x720`, `Upscaler = off`, `FrameGeneration = off` e `Seconds = 120`. Esse comando apenas lê e verifica arquivos. Se a configuração divergir, pare antes de `Seed`: o script instalado precisa incluir o braço novo.

## 2. Criar o save isolado

Indique o caminho quando o PowerShell pedir. Cole o caminho completo, sem aspas.

```powershell
$GameExe = Read-Host 'Caminho completo do executável da sua cópia legítima'
```

Quando estiver pronto para **iniciar o jogo**, execute:

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Seed -GameExe $GameExe
```

Crie um save no começo de uma área movimentada. Defina um trajeto de **65 s a pé + 60 s de carro** e anote os pontos de início, troca e fim. Saia pelo menu para o script salvar a referência. Se já houver uma referência de saves criada para esta sessão, pule o `Seed`. Se um `Seed` anterior terminou sem salvar a referência, o próximo copia o conteúdo antigo de `work\data` para `work-data-anterior`, dentro da nova pasta em `P:\larp-bench\preparation`, antes de limpá-lo.

## 3. Aquecer cada braço e medir

Ao aquecer, carregue o mesmo save, percorra uma vez o trajeto C e saia pelo menu. Pule o aquecimento de um braço somente se você já preparou sua referência com este mesmo save e configuração. Na medição, carregue novamente o save, pressione **Alt+Shift+F11** no primeiro passo e siga o percurso inteiro. Há **5 s de estabilização + 120 s de captura**. Saia pelo menu depois dos 125 s. O UAC de `-ElevateCapture` eleva apenas o PresentMon.

**720p, upscaler do layer desligado**

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Warmup -Scenario C -Arm 720p-r0 -GameExe $GameExe
```

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Run -Scenario C -Arm 720p-r0 -Experiment A0 -Attempt 1 -ElevateCapture -GameExe $GameExe
```

**1080p, upscaler do layer desligado**

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Warmup -Scenario C -Arm r0 -GameExe $GameExe
```

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Run -Scenario C -Arm r0 -Experiment A0 -Attempt 1 -ElevateCapture -GameExe $GameExe
```

**1080p, FSR automático**

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Warmup -Scenario C -Arm base -GameExe $GameExe
```

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Run -Scenario C -Arm base -Experiment A0 -Attempt 1 -ElevateCapture -GameExe $GameExe
```

**1080p, FSR 3.1**

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Warmup -Scenario C -Arm fsr31 -GameExe $GameExe
```

Só meça se o aquecimento salvar a referência e o `play.log` confirmar `runs=3.1.x` em vez de apenas `requested=3.1`. Se o FSR automático já usou o mesmo provider, registre isso. Nesse caso, o par não mede diferença entre versões. Se a confirmação falhar, preserve o log e pule o braço.

```powershell
.\Invoke-RC4Benchmark.ps1 -Mode Run -Scenario C -Arm fsr31 -Experiment A0 -Attempt 1 -ElevateCapture -GameExe $GameExe
```

## 4. Guardar dados e registrar validade

- Abra a pasta que o script indicar em `P:\larp-bench\runs`. Guarde o **CSV bruto do PresentMon, `play.log`, `stdout.txt`, `run.json` e `capture-arguments.txt`**, inclusive quando houver erro ou crash. Não edite os arquivos brutos. Guarde observações fora deles.
- Depois de conferir trajeto, manifesto e provider, troque apenas `review.txt` para `sim` ou `nao`. Registre a tentativa inválida e seu motivo antes de repetir. Incremente `-Attempt` dentro de cada braço. `-Attempt 1` é só a primeira passagem. Complete três válidas por braço para comparar faixas de resultados.
- Para consolidar preliminarmente os dados em arquivos separados, execute o comando abaixo. Preserve os brutos para reanalisar após a revisão independente. Ele não inicia a RC4 nem altera as capturas.

```powershell
.\Export-RC4Report.ps1
```

O relatório mostra FPS exibido, 1% low, P99 e indicadores de memória e streaming. Compare primeiro 720p-r0 × r0, depois r0 × base e, se houver providers distintos e confirmados, base × fsr31. Registre nitidez, pop-in e travamentos junto do horário aproximado.
