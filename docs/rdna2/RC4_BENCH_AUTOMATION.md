# Bancada automatizada da RC4

A bancada em `P:\larp-bench` usa a build `2554c234` e seus 247 shaders de substituição. O manifesto `package.sha256.csv` lista os binários permitidos. `shader-replace.sha256.txt` identifica cada shader. Os avisos originais ficam em `licenses\`. Nenhum arquivo do jogo faz parte do pacote.

## Dependências verificadas

| Componente | Versão e evidência | Termos guardados |
|---|---|---|
| Agility SDK x64 | Pacote **1.620.2**. SHA-512 confere com o catálogo do NuGet. `D3D12Core.dll` e `d3d12SDKLayers.dll` têm versão `1.620.2.0.20261106.5` e assinatura válida da Microsoft. [NuGet oficial](https://www.nuget.org/packages/Microsoft.Direct3D.D3D12/1.620.2) | Termos de software da Microsoft e `LICENSE-CODE.txt` do pacote |
| AMD FSR DX12 | **FSR SDK 2.4.0** no commit `7539ae8b`. Loader `2.3.0.4555`, upscaler `4.1.2.4555` e biblioteca de FG `4.0.2.4555`, com assinaturas válidas da AMD. Os três Git blobs conferem com a árvore oficial. A biblioteca de FG está no pacote para reproduzir o layout verificado. Todos os cenários mantêm FG desligada. [Release oficial](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases/tag/v2.4.0) · [Suporte a RX 6000 e FSR 3.1.6](https://gpuopen.com/learn/amd-fsr-sdk-2-4-rx-6000-ryzen-apus/) | Termos de distribuição binária da AMD e avisos de terceiros |
| PresentMon Console x64 | **2.3.1**, binário avulso de 421.312 bytes, assinatura válida da Intel e SHA-256 igual ao digest da release. [Ativo oficial](https://github.com/GameTechDev/PresentMon/releases/tag/v2.3.1) | MIT, com aviso de copyright da Intel |
| Build RC4 | SHA-256 `0d6f00101b8894d278f3053086c03633c3acb26ab3324b5d0e95881f41543e0a`. A cópia dos shaders confere arquivo a arquivo com a saída original | GPL-3.0-or-later do projeto |

A compatibilidade acima é documental e estática. A bancada ainda precisa confirmar `runs=` no primeiro teste e a ausência de fallback do Agility. O SHA-256 do executável identifica a build original, e não comprova o desempenho.

## Uso no PowerShell

Para a primeira sessão, use o [checklist dos quatro braços](RC4_FIRST_SESSION.md). Execute a partir de `P:\larp-bench\scripts`. Os exemplos abrem um PowerShell 5.1 novo por comando. `RemoteSigned` no processo foi suficiente para os scripts locais conferidos, sem mudar a política do usuário ou do computador. Os exemplos anteriores usavam `Bypass` porque a política padrão efetiva era `Restricted`. Se o computador já permitir scripts locais, omita a opção. Substitua `P:\MinhaCopia\jogo.exe` pelo executável da sua cópia legítima, fora da bancada. [Políticas do PowerShell](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-5.1)

1. **Conferir sem executar.** `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Invoke-RC4Benchmark.ps1 -Scenario C -Arm base`
2. **Criar saves isolados**, quando for iniciar pessoalmente a bancada. `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Invoke-RC4Benchmark.ps1 -Mode Seed -GameExe 'P:\MinhaCopia\jogo.exe'`
3. **Aquecer o braço.** `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Invoke-RC4Benchmark.ps1 -Mode Warmup -Scenario C -Arm base -GameExe 'P:\MinhaCopia\jogo.exe'`
4. **Medir uma tentativa.** `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Invoke-RC4Benchmark.ps1 -Mode Run -Scenario C -Arm base -Experiment A0 -Attempt 1 -ElevateCapture -GameExe 'P:\MinhaCopia\jogo.exe'`
5. **Consolidar.** `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Export-RC4Report.ps1`

- No `Seed`, crie os saves C, D e E e saia normalmente. O script salva somente os saves criados em `work\data` como referência. `Warmup` usa um cache novo para cada braço e salva a referência após o encerramento. Faça o mesmo percurso ao aquecer braços comparados. Para repetir um aquecimento, preserve a referência anterior movendo-a para fora de `ref\`.
- `Run` usa `-Scenario A`, `B`, `C`, `D` ou `E`. A usa cache frio e começa a capturar sem atalho. B–E restauram o cache do braço e começam com **Alt+Shift+F11**, seguido de 5 s de estabilização. Use `-ElevateCapture` para elevar apenas o PresentMon quando o usuário não tem acesso à sessão ETW. A opção apresenta o UAC sem mudar grupos ou políticas do Windows.
- Mantenha ensaio, cenário e percurso comparáveis e incremente `-Attempt`, inclusive para tentativas inválidas. O script rejeita sobrescrita de resultados. Os braços são `base`, `r0`, `fsr31`, `720p`, `720p-r0`, `seriesx`, `card6144` e `stream3072`. Os defaults desta automação são Series S, saída 1080p, FSR automático e cap 240, com as diferenças do braço. Use o roteiro completo para reproduzir condições originais diferentes desses defaults. [Matriz e durações](RC4_BENCH_QUICKSTART.md)
- `work\data` e `work\cache-<braço>` são áreas descartáveis da bancada. A restauração verifica links e atua apenas nesses destinos. O cache ativo mantém o mesmo caminho no aquecimento e na medição. As variáveis da RC4 são isoladas no processo, e `LARP_DATA_DIR`, `LARP_CACHE_DIR` e `LARP_PIPELINE_CACHE_DIR` apontam para a bancada.
- Cada tentativa fica em `runs\<data>_<ensaio>_<cenário>_<braço>_r<n>`, com CSV, `play.log`, stdout e `run.json`. Após conferir trajeto, modo de apresentação, configuração, sintomas visuais e qualidade da tentativa, escreva apenas `sim` ou `nao` no `review.txt`. O relatório cruza essa marca com a validade do CSV, o runtime efetivo, o estado da captura, os marcadores de compilação e o código de saída.
- Em A, se o marcador automático faltar, registre o instante UTC do primeiro controle liberado em `control-utc.txt`, no diretório da tentativa, no formato ISO 8601 com `Z` no fim.
- O relatório compartilhável `P:\larp-bench\relatorio.md` e o CSV derivado gerado quando houver capturas analisáveis contêm métricas derivadas. Guarde os dados brutos localmente. Se um diagnóstico precisar de log ou zip, revise o conteúdo antes de enviar.

Os modos `Seed`, `Warmup` e `Run` iniciam o jogo ao serem chamados pelo mantenedor. A validação desta entrega usou apenas `Plan`, verificação de arquivos e testes sintéticos. A captura ETW ao vivo e o primeiro lançamento ficam para o mantenedor.
