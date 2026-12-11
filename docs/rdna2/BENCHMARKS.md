# Protocolo de benchmark — RX 6600 (8 GB) / 16 GB RAM

Objetivo: A/B reproduzível. **Nenhum número foi medido ainda**; a tabela no fim está vazia de propósito.
Revisão 2 (2026-12-11): endurecido conforme a revisão do Codex no PR #1. Revisão 3 (2026-12-11): uma referência aquecida por braço (manifesto warm), métricas do PresentMon 2.3.1 corrigidas, janelas de captura definidas e o par de reprodução upscaling off × FSR. Revisão 4 (2026-12-11): frames exibidos classificados por `MsUntilDisplayed` (o esquema padrão do 2.3.1 não tem `DisplayedTime`), relógio comum para o recorte do cenário A, driver na identidade do manifesto só em NVIDIA e `runs=` igual nos dois braços tratado como inconclusivo. Ajuste pós-rodada 4 (2026-12-11): o intervalo do primeiro frame exibido da janela fica fora das métricas de exibição, mesmo quando numérico.

## 1. Identidade da build e do ambiente (registrar em toda sessão)

| Item | Como obter | Por quê |
|---|---|---|
| SHA do fonte | `git rev-parse HEAD` da worktree compilada | `larp.exe --version` mostra a versão do **pacote** (`clap` `version`, `apps/larp/src/main.rs:64-69`), não identifica o commit |
| SHA-256 do `larp.exe` | `Get-FileHash -Algorithm SHA256` | identidade do binário |
| Commit embutido | primeira linha do `play.log` (`LARP_COMMIT_BUILT`, com `-dirty` se o fonte tinha alterações) | confere com o SHA do fonte |
| Toolchain | rustc, MSVC, Windows SDK, dxc (versões em [BUILD_GUIDE.md](BUILD_GUIDE.md)) | — |
| Shaders de substituição | `LARP_SHADER_REPLACE` usado, a linha do `play.log` com a pasta escolhida e o **inventário da árvore inteira** (comando abaixo) | o runtime lê `<hash>.<stage>.dxil`, os `.views` e `.interface` ao lado deles e as pastas de variantes `heap-2097152`, `nvidia-od` e `nvidia-od/heap-2097152` (`crates/larp-gpu/src/shader_replace.rs:28-42,229,480-521`). A escolha da pasta depende do layout (`shader_replace.rs:400-444`). Na build de referência são 247 arquivos (176 `.dxil`, 64 `.views`, 7 `.interface`) |
| Agility SDK | a configuração **do ensaio** é `D3D12\D3D12Core.dll` **1.620** ao lado do `larp.exe`, com `LARP_AGILITY` sem valor. Registre a versão do arquivo e o SHA-256 | a RC4 pede 620 (`apps/larp/src/agility.rs:24`), mas `choose` (`agility.rs:26-51`) usa o runtime do Windows se a DLL faltar ou não for do Agility, e pede a versão da DLL se ela não for 1.620. Nesses casos o processo escreve no stderr `D3D12 runtime: asking Windows for SDK version <v> (<motivo>)`; com 1.620 não escreve nada. Uma rodada com essa linha não está na configuração do ensaio |
| Runtime do FSR | versão e SHA-256 de cada DLL em `fsr\` | H2 depende disso |
| Versão do jogo | a que o `play.log` identifica | — |
| Driver AMD, Windows (build), CPU, RAM (velocidade, XMP/EXPO), ReBAR/SAM, PCIe (geração e lanes, via GPU-Z) | — | — |
| Opções **efetivas** | `settings.ini`, `menu_style.ini`, variáveis `LARP_*`, argumentos de linha de comando; confirmar no `play.log` | console, orçamentos e resolução exigem reinício |
| Cap de FPS | `frame_rate` / `LARP_FRAME_RATE` / o do título | um cap esconde o limite real |

Inventário dos shaders de substituição (PowerShell): lista cada caminho relativo com seu SHA-256 e depois calcula o hash da lista.

```powershell
$root = (Resolve-Path $env:LARP_SHADER_REPLACE).Path
Get-ChildItem $root -Recurse -File | Sort-Object FullName | ForEach-Object {
  "{0}  {1}" -f (Get-FileHash $_.FullName -Algorithm SHA256).Hash, $_.FullName.Substring($root.Length + 1).Replace('\','/')
} | Set-Content -Encoding utf8 shader-replace.sha256.txt
Get-FileHash shader-replace.sha256.txt -Algorithm SHA256
```

## 2. Regras

1. Só binários compilados deste fork em **release**. Nunca `diag`/`diagnostics`, nunca binários de terceiros.
2. Cópia legítima do jogo do próprio usuário, fora do repositório.
3. Ao medir FPS: `LARP_D3D12_DRED`, `LARP_D3D12_DEBUG`, `LARP_CARD_TIMES` e Tracy **desligados**. Rodadas de diagnóstico são separadas e não entram na tabela de FPS.
4. Driver, Windows, plano de energia, monitor e refresh sempre iguais. Overlays desligados, exceto a ferramenta de captura.
5. A/B na mesma sessão de máquina, alternado (A, B, A, B, A, B), **3 repetições válidas** por braço. Reportar a mediana e o intervalo (mín–máx).
6. **Um fator por vez** entre A e B. O resto fica idêntico e registrado.
7. **Rodada inválida** (registrar e repetir, sem descartar em silêncio): alt-tab, captura sem o processo certo, janela útil incompleta, aviso de streaming sem memória fora do esperado, cache no estado errado (§3), Agility fora da configuração (§1).
8. **Crash, travamento com watchdog ou device removed** invalidam a rodada **para as métricas de FPS**, mas **contam como resultado de estabilidade** do braço: registre "crashes / tentativas" por braço (§8). Um braço que crasha mais é pior, mesmo que as rodadas que sobreviveram tenham FPS melhor.

## 3. Estado do cache

- **Frio**: `LARP_CACHE_DIR` **e** `LARP_PIPELINE_CACHE_DIR` novos e vazios. O cache de pipelines pode ficar em outro caminho (`docs/environment-variables.md:143`).
- **Aquecido, com uma referência por braço**: o manifesto warm (`warm-manifest-v1.bin`, ao lado dos blobs) tem uma identidade. Ela é calculada a partir do executável, dos shaders de substituição, da versão do driver **só em NVIDIA** (`nvidia_driver_version()`, `manifest.rs:463-474`, `host.rs:17944-17964`; numa AMD esse campo fica vazio, por isso mantenha o driver AMD fixo e registrado, §1), dos módulos D3D12, do **caminho da pasta** e de toda variável `LARP_*`/`VKD3D_*` fora das listas de runtime (`crates/larp-gpu/src/pipeline/manifest.rs:54-98,454-476,587-603`).
  - **`LARP_FSR_VERSION` não está nessas listas, então entra na identidade.** Copiar a mesma pasta aquecida para um braço com outro valor dessa variável invalida o manifesto desse braço.
  - Nesse caso o arranque volta a descrever todos os pipelines e reescreve o manifesto, e os braços deixam de ser comparáveis no cenário A e nos primeiros minutos de B–E.

  Por isso:
  1. Prepare **uma pasta de referência por braço**. Aqueça todas com o **mesmo procedimento** (mesma build, mesmo save, mesmo trajeto e duração de aquecimento), cada uma com as variáveis **do seu braço**. Restaure sempre **no mesmo caminho** em que foi aquecida, porque o caminho também entra na identidade.
  2. Alternativa: desligar o manifesto nos **dois** braços do ensaio (`LARP_WARM_MANIFEST=0`). Essa variável está na lista de runtime e não muda a identidade. Registre a escolha.
  3. Opções de `settings.ini`, como `upscaler`, não são variáveis `LARP_*` e não entram na identidade. Mesmo assim, use uma referência por braço sempre que os braços desenharem conjuntos diferentes de pipelines (por exemplo, upscaler off × FSR).
  4. **Confira no `play.log`, a cada tentativa**, o estado do manifesto:

     | Linha no `play.log` | Significado |
     |---|---|
     | `pipeline warm manifest: loaded, ...` com `entries=<n>` (`manifest.rs:210`) | o esperado no cache aquecido |
     | `pipeline warm manifest: made under another build, driver or another setting ...; not used, written anew` (`manifest.rs:214-218`) | tentativa **inválida** |
     | `pipeline warm manifest: off (LARP_WARM_MANIFEST)` (`manifest.rs:182`) | válido só na alternativa 2 |
- Restaure **o mesmo save** (fora do repositório) antes de cada tentativa.

## 4. Captura (PresentMon)

- **Ferramenta**: **PresentMon console 2.3.1** ([manual da versão](https://github.com/GameTechDev/PresentMon/blob/v2.3.1/README-ConsoleApplication.md)). Registre o SHA-256 do executável. Trocar de versão exige refazer a linha de base, porque nomes e definições de colunas mudam entre versões. Comando fixo:
  `PresentMon-2.3.1-x64.exe --process_name larp.exe --output_file <arq>.csv --delay <d> --timed <s> --date_time --terminate_after_timed`
  Os valores de `<d>` e `<s>` vêm da tabela de cenários (§6). Registre a linha exata usada. O [roteiro da etapa A](STAGE_A_RUNBOOK.md) §3 acrescenta `--hotkey ALT+SHIFT+F11` em B–E (inicia a captura sem alt-tab; o arquivo ganha o sufixo `-1`) e `--session_name LarpBench --stop_existing_session` (uma sessão ETW com nome próprio, para não encerrar a de outra coleta); as demais opções ficam iguais.
- **Esquema do CSV**: use o esquema **padrão** do 2.3.1 e **não** passe `--v2_metrics`. Sem essa opção, o CSV traz `MsBetweenPresents`, `MsBetweenDisplayChange`, `MsUntilDisplayed`, `MsGPUBusy`, `AllowsTearing`, `PresentMode` e `SwapChainAddress`, mas **não** `DisplayedTime` ([cabeçalhos emitidos](https://github.com/GameTechDev/PresentMon/blob/v2.3.1/PresentMon/CsvOutput.cpp#L270-L326)). Com `--v2_metrics`, `DisplayedTime` aparece, mas os dois intervalos usados aqui somem. O CSV escreve `NA` em `MsUntilDisplayed` quando o frame não tem horário de exibição, e em `MsBetweenDisplayChange` quando o intervalo é zero ([valores](https://github.com/GameTechDev/PresentMon/blob/v2.3.1/PresentMon/CsvOutput.cpp#L429-L476)). **Frame exibido** = `MsUntilDisplayed` numérico. Não use `--no_track_display` nem `--no_track_gpu`, que removem essas colunas.
- **Frames do app × gerados**: `--track_frame_type` (opção beta) acrescenta a coluna `FrameType`. Ela **depende de instrumentação da aplicação ou do driver** com o provider Intel-PresentMon, e nada garante que o larp ou o runtime FSR/FG emitam essa instrumentação.
  - **FG desligada** (todos os ensaios do P0): todos os frames são do app; não use `--track_frame_type`.
  - **FG ligada**: rode uma vez com `--track_frame_type`. Se a coluna vier vazia, constante ou incoerente com a taxa esperada, **registre "app/gerado: indisponível"** e reporte só a taxa exibida. Não estime a separação.
- **Processo e swap chain**: filtrar por `larp.exe`. Se houver mais de uma swap chain (`SwapChainAddress`), usar a de maior número de presents e registrar o endereço. Registre também `PresentMode` e `AllowsTearing`, e invalide a rodada se o modo mudar no meio da janela.
- **Janela útil** (§6): a duração da tabela é a **janela medida**. Em B–E, os 5 s de estabilização são **adicionais**: `--delay 5` os descarta a partir do início do trajeto, e `--timed` é igual à duração da tabela.
- **Relógio comum**: registre o offset UTC da máquina de captura junto ao CSV. O analisador converte o primeiro e o último `TimeInDateTime` da swap chain selecionada em UTC. Em B–E, use esse intervalo observado para conferir as amostras de compilação no `play.log`. Em A, use o marcador de controle liberado para recortar o CSV.
- **Fórmulas**: todas em **milissegundos**, a unidade das colunas do CSV, e sempre as mesmas. `N` é o número de intervalos válidos na janela e `Σms` é a soma deles.

  | Métrica | Fórmula / série | Observação |
  |---|---|---|
  | **FPS de apresentação** | `1000 × N / Σms(MsBetweenPresents)` | ritmo das chamadas a `Present`, **inclusive frames não exibidos**. É métrica de CPU/submissão, não de pacing visível |
  | **FPS exibido** | `1000 × N_exib / Σms(MsBetweenDisplayChange)`, com `N_exib` = linhas exibidas na janela cujo `MsBetweenDisplayChange` é numérico, **excluída a primeira linha exibida da janela** | só linhas exibidas (`MsUntilDisplayed` ≠ `NA`); mesma série do pacing |
  | **Pacing na tela** | percentis e travamentos sobre os valores **numéricos** de `MsBetweenDisplayChange` das linhas exibidas | o **primeiro frame exibido da janela** fica fora do FPS exibido e dos percentis **mesmo quando o intervalo dele for numérico**. O PresentMon mede esse intervalo desde a última exibição conhecida da swap chain ([`OutputThread.cpp:428-450`](https://github.com/GameTechDev/PresentMon/blob/v2.3.1/PresentMon/OutputThread.cpp#L428-L450)), então, depois do `--delay` ou de um recorte, ele começou antes da janela. O frame continua classificado como exibido por `MsUntilDisplayed` e **não** conta como descarte |
  | **Frames descartados** | linhas com `MsUntilDisplayed = NA` / total de linhas, em % | — |
  | **1% low** | `1000 / média(os 1% maiores intervalos)` | sobre a série exibida; declare a série usada |
  | **0,1% low** | igual, com os 0,1% maiores | reporte também `N`: janelas curtas têm poucas amostras |
  | **P95 / P99** | percentis da série exibida, em ms | — |
  | **Travamentos** | intervalos exibidos > 100 ms e > 250 ms, por minuto de janela útil | — |
- **Convenções de cálculo** (as de `tools/rdna2/analyze-presentmon.ps1`, para reproduzir os números): 1% e 0,1% low = `1000 / média` dos `k` maiores intervalos da série exibida, com `k = max(1, ⌈N × 0,01⌉)` e `k = max(1, ⌈N × 0,001⌉)`; P95/P99 por posição mais próxima (*nearest-rank*), o elemento `⌈p/100 × N⌉` da série em ordem crescente, sem interpolação; travamentos por minuto = contagem / (janela em s / 60). Só o `NA` escrito pelo PresentMon conta como descarte: célula vazia, texto, `NaN` ou infinito tornam o arquivo inválido, com a posição do erro.
- **GPU**: `MsGPUBusy` mede o tempo de trabalho ativo da GPU. **Não é a "espera pela GPU"** que o upstream registra (#4650). A espera e o tempo de preparação vêm da linha periódica do `play.log` (§5).

## 5. Telemetria do próprio larp (`play.log`)

| Linha | Onde no código | Uso |
|---|---|---|
| `<fps> fps, <ms> ms/frame (<cpu> ms preparing: copies ...; <gpu> ms on the GPU; ...), <draws> draws/frame; dropped per frame: <n> without a host pipeline (<m> being made) ...` | `crates/larp-gpu/src/host.rs:15227-15241` | atribuição CPU × GPU, pipelines faltando |
| `card memory, the system's count: the card's own in use X MB of a budget of Y MB, the PC's shared with the card in use Z MB of W MB` | `host.rs:2262-2269` | pressão de VRAM. A memória compartilhada inclui uploads normais e, sozinha, não indica despejo |
| commit do processo e do sistema | `host.rs:2357-2361` (`commit_fields`) | pressão de RAM (campos do Windows, `18b3472a`) |
| `<nome>: the title's upscaler context made ... runs=<provider>` | `crates/larp-gpu/src/fsr.rs:330-344` | **versão efetiva do FSR**; `runs=?` = inconclusivo |
| `FSR: overriding upscaler version (LARP_FSR_VERSION)` | `fsr.rs:287` | só registra o que foi **pedido** |
| `pipeline warm manifest: ...` | `crates/larp-gpu/src/pipeline/manifest.rs:182,210,214-218` | estado do cache aquecido (§3) |
| `streamed memory: the title's pool budget lowered from N MB to M MB` | `crates/larp-gpu/src/pager.rs` (`lower_budget`) | orçamento de streaming efetivo |

Ferramentas do repositório (precisam de Python): `tools/measure` (manual: `tools/measure/ANALYZE.md`), `tools/frame-report`, `tools/queue-report`.

## 6. Cenários

Descreva os trajetos em texto (pontos de referência), sempre com o mesmo save.

| ID | Cenário | Janela medida | `--delay` / `--timed` | Estressa |
|---|---|---|---|---|
| A | **Partida a frio**, até o controle liberado | do lançamento do `larp.exe` até a linha `pipelines: every queued one is made, the title gets its input`. **Marcador alternativo**, se essa linha não aparecer: o primeiro frame em que o personagem responde ao comando, anotado com o horário do `play.log`. A métrica principal é o **tempo até o marcador**, tirado dos horários do `play.log`; o CSV serve só para o pacing até ali | `--delay 0` e `--timed` maior que o pior caso esperado. Para cortar o CSV no marcador, os relógios precisam ser comparáveis: use `--date_time` (no esquema padrão, a coluna de tempo vira `TimeInDateTime`, horário local com precisão de ns) e normalize o fuso antes de comparar com o `play.log`, ou registre um marco comum visível nos dois. Sem isso, não corte: o pacing de A fica fora do relatório | PSO, RAM, CPU |
| B | **Parado**, câmera fixa | 60 s | `--delay 5 --timed 60` | linha de base GPU |
| C | **Área movimentada**, a pé + carro, trânsito e pedestres | 120 s | `--delay 5 --timed 120` | CPU (draws), streaming |
| D | **Direção rápida** por região não visitada na sessão | 90 s | `--delay 5 --timed 90` | streaming, DirectStorage, VRAM |
| E | **Sessão longa** com roteiro fixo | **50 min**, igual em todas as rodadas | `--delay 5 --timed 3000` | vazamentos, fragmentação, paginação |

### 6.1 Par de reprodução: upscaler do layer off × FSR (antes dos ensaios de causa)

Os ensaios P0.2–P0.4 mantêm o FSR ligado em todos os braços. Este par vem antes: ele **reproduz o sintoma** que motivou o diagnóstico (a queda para 7–8 FPS ao ligar o upscaling). Os ensaios seguintes **atribuem a causa**.

| | Braço R0 | Braço R1 |
|---|---|---|
| `upscaler` (`settings.ini`/F10) | `off`: fica o upscaler **do título**, que renderiza a **dois terços** da saída (`crates/larp-game/src/settings.rs:399-405`). Isso **não é resolução nativa** | `fsr` |
| Resolução interna efetiva | 2/3 da saída (1080p → cerca de 1280×720) | `render_size` com a escala usada (0,5 a 1080p → 960×544, `dlss.rs:321-328`) |
| Igual nos dois braços | mesmo save, perfil (`console`), saída, FG **desligada**, cap, opções do título, mesmo runtime FSR presente | — |
| Validação | `play.log` **sem** contexto de FSR | `runs=<provider>` presente (`fsr.rs:330-344`) |

Registre a resolução interna efetiva de cada braço. A diferença de resolução interna faz parte do contraste e limita a atribuição da causa. Verifique primeiro a **magnitude** (FPS exibido de R1 na faixa de 7–8 FPS) e depois a **queda ao ligar** (intervalo do FPS exibido de R1 inteiro abaixo do de R0 na leitura descritiva). Sobreposição deixa o contraste inconclusivo. Diferenças de pacing são achados separados. Preserve console, saída, cap, escala e runtime originais quando conhecidos e mantenha FG desligada. Se o relato original usava FG ligada, reproduza essa condição em um ensaio separado. Use uma referência aquecida por braço (§3). Comece com B e C e acrescente D se a hipótese de memória estiver em jogo.

### 6.2 Ensaios do ROADMAP P0

- **P0.2**: FSR automático × `LARP_FSR_VERSION=3.1`, validado por `runs=`, **com uma referência aquecida por braço**. Se os dois braços registrarem **o mesmo `runs=`**, o A/B de versões é **inconclusivo**, mesmo que o valor seja conhecido: a variável não mudou o que rodou. O braço pinado precisa mostrar `runs=` com a versão 3.1.x; o `selected=` da linha do override só confirma o pedido.
- **P0.3**: um fator de pressão por vez; `--card-budget` em ensaio separado.
- **P0.4**: atribuição do teto.

## 7. Procedimento por tentativa

1. Restaurar o save e a referência de cache **do braço** (§3), no caminho em que ela foi aquecida.
2. Reiniciar o PC na primeira tentativa da sessão e esperar 2 min ocioso. Nas seguintes, fechar o jogo e esperar 30 s.
3. Iniciar a captura:
   - Cenário A: iniciar o PresentMon e, em seguida, o `larp.exe`.
   - Cenários B–E: carregar o save e então iniciar o trajeto e o PresentMon juntos. O `--delay 5` descarta a estabilização.
4. Executar o trajeto até o fim da captura (`--terminate_after_timed`).
5. Conferir no `play.log` o estado do manifesto e o `runs=` (se houver FSR), e na saída de console (stderr) a ausência da linha `D3D12 runtime: asking Windows ...`. Marcar a validade.
6. Rodar `larp.exe zip-logs` e guardar o zip, o CSV e uma nota de validade da rodada, fora do repositório. Revisar os caminhos antes de compartilhar.

## 8. Tabela de resultados (preencher na RX 6600)

| Data | SHA fonte / SHA-256 exe | Cache (referência do braço; estado do manifesto) | Cenário | Fator variado | Console | Saída / resolução interna | Upscaler/escala/`runs=` | FG (app/gerado ou "indisponível") | Cap | FPS apresentação | FPS exibido | % descartados | 1% low | 0,1% low (N) | P95 ms | P99 ms | Travam. >100 ms/min | ms CPU / ms GPU (`play.log`) | VRAM própria/budget; compart. (MB) | Commit proc./sist. | Crashes/tentativas | Válida? | Obs. |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| | | | A | | | | | | | | | | | | | | | | | | | | |
| | | | B | | | | | | | | | | | | | | | | | | | | |
| | | | C | | | | | | | | | | | | | | | | | | | | |
| | | | D | | | | | | | | | | | | | | | | | | | | |
| | | | E | | | | | | | | | | | | | | | | | | | | |

## 9. Critério de aceitação de uma otimização

- A mediana de 1% low ou de P99 (série exibida) melhora além do intervalo entre repetições nos cenários afetados, **sem** piorar outro cenário além do intervalo.
- Não aumenta a taxa de crashes por tentativa, não surgem travamentos novos e não aparecem artefatos (inspeção visual em B–D).
- Resultado repetido numa segunda sessão ou por um segundo revisor ([AGENTS-RDNA2.md](../../AGENTS-RDNA2.md)).
