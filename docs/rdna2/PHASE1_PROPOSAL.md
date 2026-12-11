# Proposta de implementação — Fase 1 (VRAM, RAM, streaming e estabilidade)

Base: `v1.3.1-amd-rc.4` (`2554c234`). Data: 2026-12-11. Status: **proposta**, nada implementado e **nenhum número medido**.
Toda referência `arquivo:linha` é da RC4. Os benefícios são descritos sem números, porque nenhum foi medido. Esta proposta não muda código: é o plano que cada `exp/*` seguirá.

## 0. Regras que valem para todos os itens

- **Ordem obrigatória:** etapa A (medições, sem código) antes da etapa B (código). Cada item da etapa B tem uma **condição de entrada** tirada da etapa A. Se a condição não se cumprir, o item não começa.
- **Uma mudança por branch/PR** (`exp/*` → PR para `develop`), sempre com revisão independente ([AGENTS-RDNA2.md](../../AGENTS-RDNA2.md)).
- **Gating:** comportamento só para AMD fica atrás de `is_amd()` (`crates/larp-gpu/src/host.rs:17890`). Comportamento para placas pequenas segue o padrão já usado na RC4 (budget abaixo de 10 GiB, como `share_pool`, `crates/larp-gpu/src/cardmem.rs:268`). Exceção: o orçamento automático de streaming classifica a placa pela **memória dedicada física** (< 10 GiB, `crates/larp-gpu/src/pager.rs:168-187`), não pelo budget do processo, e esse gate é preservado (B1).
- **Invariantes do upstream:** não tocar no escopo de blobs do PR #376 (`crates/larp-gpu/src/pipeline/blobs/tests.rs:252` precisa passar). Nenhuma variável `LARP_*` nova sem plano de virar padrão ou ser removida.
- **Cache de shaders:** nenhum item desta fase mexe em `crates/larp-shader/`, `shaders/`, `shader_cache.rs` ou nas **chaves de blobs** de pipeline (**Cache: NONE**, `AGENTS.md:12`). Um item que passe a precisar disso sai da Fase 1.
- **Medição:** só pelo protocolo de [BENCHMARKS.md](BENCHMARKS.md), na RX 6600, com build release deste fork. Nunca apresentar números de outra máquina como se fossem desta.

## 1. Máquina-alvo e o que o mantenedor precisa preparar

| Item | Valor |
|---|---|
| CPU / GPU | Ryzen 5 5500 (6C/12T) + Radeon RX 6600 8 GB, driver 32.0.21045.29003 |
| Barramento | PCIe 3.0 x8 (a RX 6600 tem link x8; no PCIe 3.0, o tráfego para a memória compartilhada, quando a VRAM transborda, passa por esse link) |
| RAM / SO | 16 GB (15,9 GB visíveis), Windows 11 Home build 26300 |
| Binário | build de referência `0d6f00101b8894d278f3053086c03633c3acb26ab3324b5d0e95881f41543e0a` ([BUILD_GUIDE](BUILD_GUIDE.md) §4); cada `exp/*` gera o seu, com SHA-256 registrado |

**O mantenedor roda; os agentes não executam o binário.** Antes da primeira sessão:
1. Montar o pacote de teste na configuração do ensaio ([BENCHMARKS](BENCHMARKS.md) §1):
   - `D3D12\D3D12Core.dll` 1.620 ao lado do `larp.exe`, com `LARP_AGILITY` sem valor;
   - runtime do FSR em `fsr\` (versão e SHA-256 de cada DLL);
   - `set LARP_SHADER_REPLACE=P:\larp-build\rc4-src\target\shader-replace`, mais o inventário da pasta;
   - o jogo do próprio usuário, fora do repositório.
2. Instalar o PresentMon 2.3.1 (registrar o SHA-256) e fixar driver, plano de energia, monitor e refresh.
3. Preparar um save por cenário e as pastas de referência aquecidas **por braço** ([BENCHMARKS](BENCHMARKS.md) §3).
4. Confirmar, na primeira execução, que a saída de console não mostra `D3D12 runtime: asking Windows ...` e que o `play.log` traz o commit `2554c234`.

---

## 2. Etapa A — linha de base e ensaios sem mudanças de código (pré-requisito)

Os ensaios usam variáveis de ambiente, F10/`settings.ini` e opções de linha de comando. Roteiro passo a passo para o mantenedor: [STAGE_A_RUNBOOK.md](STAGE_A_RUNBOOK.md).

Nada aqui muda código. Cada ensaio gera os dados que decidem quais itens da etapa B começam.

### A1. Linha de base (cenários A–E, configuração padrão)

- **O que rodar:** o binário de referência, sem variáveis de ajuste, perfil padrão, saída 1080p, upscaler padrão, FG desligada. Cenários A–E com 3 repetições válidas cada (E: 50 min).
- **O que coletar:**
  - CSV do PresentMon e `zip-logs`;
  - do `play.log`:
    - linha periódica fps/ms/CPU/GPU (`host.rs:15227-15241`);
    - `card memory` (`host.rs:2262-2269`). A linha de budget da placa (`cardmem.rs:355`, com target e heaps de textura) faz parte da linha de memória do layer, que é **debug** (`hostmem.rs:400-468`) e não aparece no `play.log` de uma build release (nível máximo info, `crates/larp-core/src/logging.rs:48-52`);
    - commit (`host.rs:2357-2361`);
    - `streamed memory: the title's pool budget lowered ...` (`pager.rs:268`);
    - recusas `streamed memory: N refusals of X MB ... for the title's budget` (`pager.rs:1134-1160`);
    - `runs=` do FSR (`fsr.rs:330-344`);
    - estado do manifesto warm.
- **Saída:** a tabela de BENCHMARKS §8 preenchida para a base. Sem ela, nenhum item da etapa B tem com o que ser comparado.

### A2. P0.1b — reproduzir o sintoma: upscaler do layer off × FSR

- **O que rodar:** [BENCHMARKS](BENCHMARKS.md) §6.1, cenários B e C (e D).
  - **R0:** `upscaler = off` em `settings.ini`/F10. Fica o upscaler do título a 2/3 da saída.
  - **R1:** `upscaler = fsr`.
  - Uma referência aquecida por braço.
- **Validar:** R1 tem `runs=` no `play.log`, R0 mantém o upscaler do título e ambos usam FG desligada.
- **Saída:** registrar separadamente o FPS de R1 na faixa de 7–8 e o contraste direcional R1 abaixo de R0, conforme BENCHMARKS §6.1. Se o contraste ficar inconclusivo ou apontar na outra direção, revise A2 antes de P0.2/P0.3 e da etapa B.

### A3. P0.2 — qual FSR roda (só variável)

- **O que rodar:**
  - braço A sem `LARP_FSR_VERSION`;
  - braço B com `set LARP_FSR_VERSION=3.1`.

  Mesmo runtime FSR, uma referência aquecida por braço (a variável entra na identidade do manifesto), cenários B e C.
- **Validar:** `runs=` diferente entre os braços. Se for igual, ou `?`, o ensaio é inconclusivo.
- **Saída:** se a versão do FSR explica parte da queda. Se explicar, a recomendação vai **para o perfil** (P1.3 do ROADMAP), não para código. Este ensaio não abre item de código nesta fase.

### A4. P0.3 — pressão de memória, um fator por vez (variáveis, F10 e CLI)

- **O que rodar:** FSR, versão, escala e FG fixos. Variar **um** fator por vez, cada um contra a base:
  1. saída 720p × 1080p (`settings.ini`/F10; reiniciar);
  2. perfil Series S × Series X (`--console` ou `menu_style.ini`; reiniciar);
  3. **ensaio separado:** `--card-budget` menor. Ele muda as decisões do layer e, por `cardmem::figures()` (`cardmem.rs:185`), também o orçamento automático de streaming (`pager.rs:180`, `:229`);
  4. **ensaio separado:** `--stream-budget` manual.
- **Coletar:**
  - série temporal da linha `card memory` (a de budget/heaps, `cardmem.rs:355`, só existe em build diagnostics; ver A1);
  - recusas do pager (`pager.rs:1134-1160`) e frametime exibido;
  - tempo de GPU da linha periódica.
- **Saída:** se existe **uso próprio no budget, com recusas ou tempo de GPU subindo**, e em quais fatores. Isso decide B1, B2 e B3.

### A5. P0.4 — atribuição do teto e da pressão de RAM

- **O que rodar:** cenários A, C, D e E da linha de base, sem FG e sem cap acima do título (D porque B5 depende de A5 em D/E).
- **Coletar:**
  - ms preparando (CPU) × ms na GPU × draws descartados por pipeline em construção (`host.rs:15227-15241`);
  - folga de commit (`host.rs:2357-2361`);
  - avisos de pausa por folga de commit dos pipelines retidos (`crates/larp-gpu/src/pipeline/make.rs:449-459`, `:518`; mensagem exata em `:558`) e de retomada ou nova pausa (`:560-568`, mensagem em `:565`).
- **Saída:** se há pressão de **RAM/commit** em A, D ou E. Decide B4 e B5. Se o teto for de CPU de submissão, o trabalho vai para a P2 do ROADMAP, fora desta fase.

### A6. Estabilidade (todas as sessões acima)

- **Registrar:** crashes/tentativas por braço, travamentos com watchdog e device removed.
- **Para cada crash:** repetir **uma vez** numa rodada de diagnóstico separada, com `LARP_D3D12_DRED=1`, e guardar o `zip-logs`.
- **Saída:** a lista de crashes **reproduzíveis**, com log. Decide B6.

---

## 3. Etapa B — experimentos de código (cada um depende da etapa A)

Ordem de prioridade: VRAM → streaming → RAM → estabilidade. Para cada item: branch sugerida, onde mexer, condição de entrada, justificativa, benefício esperado, riscos, cache, testes, aceite e rollback.

### B1. Orçamento automático de streaming para 8 GB

| Campo | Conteúdo |
|---|---|
| Branch sugerida | `exp/streaming-budget` (já existe, vazia) |
| Condição de entrada | A4 mostra **recusas do pager por budget** (`pager.rs:1134-1160`) junto com frametime exibido pior em D/C na base, **ou** mostra que o `--stream-budget` manual muda o resultado no sentido contrário ao orçamento automático |
| Onde mexer | `crates/larp-gpu/src/pager.rs:180` (`auto_stream_budget`: 1/3 do menor entre o budget do processo e a memória física, alinhado a 64 KiB, só reduz); `:229` (`lower_budget`, log em `:268`); teste existente em `:1303`. **Preservar o gate físico** de `auto_stream_budget` (memória dedicada do adaptador < 10 GiB, `pager.rs:168-187`): o budget do processo entra só na fórmula, e uma placa de 16 GiB com budget reduzido continua fora, como testa `pager.rs:1308-1315` |
| Justificativa / evidência | A fração de 1/3 é fixa para qualquer placa abaixo de 10 GiB, e o budget vem de `cardmem::figures()` (`cardmem.rs:185`). Numa placa de 8 GB, se A4 mostrar recusas com a VRAM longe do target, a fração pode estar apertada; se mostrar despejo com VRAM no budget, folgada. **A direção da mudança depende de A4** |
| Forma provável | Primeiro, **sem código**: recomendar um `--stream-budget` no perfil, com base em A4. Código só se a recomendação manual não bastar, por exemplo derivando a fração do target de `cardmem.rs:119` em vez do budget bruto. Atrás do mesmo gate físico (memória dedicada < 10 GiB), não de "budget < 10 GiB"; sem variável nova |
| Benefício esperado | menos recusas de streaming ou menos despejo em direção rápida (D) e área movimentada (C) |
| Riscos / regressões | mais VRAM para streaming tira espaço dos render targets (despejo); menos VRAM causa pop-in e texturas borradas. Pode afetar placas de 6 GiB (`agent/stream-budget-6gb-cap`, `acae2aad`, fora da base) |
| Cache | NONE |
| Testes | unitário: estender `pager.rs:1303` com os casos novos (8 GiB, budget menor que o físico, `--card-budget`), mantendo os casos de placa grande com budget reduzido (`pager.rs:1308-1315`). Protocolo: cenários C, D e E, A/B contra a base, 3 repetições |
| Critério de aceite | a mediana de 1% low ou P99 (série exibida) de C/D melhora além do intervalo; sem piora em B/E; recusas não aumentam; sem novos crashes; inspeção visual sem pop-in novo |
| Rollback | revert do commit (o perfil volta ao padrão) |

### B2. Liberar o heap reserva acima do budget

| Campo | Conteúdo |
|---|---|
| Branch sugerida | `exp/residency-reclaim` (nova) |
| Condição de entrada | A4 mostra uso próprio **acima do target** (`cardmem.rs:119`) por períodos sustentados **e** os heaps de peças contabilizados (`crates/larp-gpu/src/hostmem.rs:204-211`, `heap_of_pieces`/`heap_of_pieces_gone`) têm um reserva vazio relevante nesses momentos. Os totais atuais (`card memory`) só **indicam** pressão. O target não aparece no log: é o budget efetivo menos `max(budget/16, 256 MiB)` (`cardmem.rs:117-121,133`), e o budget efetivo é o menor entre `--card-budget` e o do sistema (`cardmem.rs:95-102`). A linha `card memory, the system's count` (`host.rs:2262-2269`) traz o budget do sistema (WDDM), então, sem `--card-budget`, o target se infere dela por essa conta; com `--card-budget`, use o menor dos dois. Para medir o target diretamente, a telemetria do passo (1) abaixo deve trazê-lo. Antes de mudar a política, é obrigatória evidência **específica dos bytes do reserva vazio**; a linha de memória do layer que traz os heaps é debug e não sai na build release (A1), então o primeiro passo do item é só a telemetria (abaixo) |
| Onde mexer | `crates/larp-gpu/src/heaps.rs:294-310` (`put_back`: hoje libera um heap vazio só se já houver outro vazio do mesmo tipo, ou seja, mantém um reserva por tipo); consultar `cardmem::figures()`/`target` (`cardmem.rs:185`, `:119`) para decidir |
| Justificativa / evidência | auditoria §3: falta descartar o último reserva quando o uso passa do budget. O PR upstream #2712 fazia isso e foi fechado sem merge. O Trinity tem porta opt-in (`4bbb60a`, `LARP_OVERBUDGET_RECLAIM`) |
| Forma provável | (1) telemetria: incluir os bytes de reserva vazios numa linha **info**, visível na build release (por exemplo a de `card memory`, `host.rs:2262-2269`), porque a linha de budget (`cardmem.rs:355`) é debug; sem variável nova. (2) política: com o uso acima do target, `put_back` libera também o reserva; atrás de "budget < 10 GiB" |
| Benefício esperado | menos despejo de recursos do título sob pressão de VRAM |
| Riscos / regressões | churn (liberar e realocar heaps em sequência causa hitches); disputa de lock em `pools()`; liberar fora do lock já é o padrão (`heaps.rs:307-310`) e deve ser mantido |
| Cache | NONE |
| Testes | unitário: a política como função pura (uso, target, reservas → libera ou não), incluindo histerese para não oscilar. Protocolo: cenários D e E (50 min), A/B contra a base; contar hitches > 100 ms |
| Critério de aceite | mediana de P99 em D/E melhora além do intervalo, travamentos por minuto não aumentam, sem novos crashes em E |
| Rollback | revert |

### B3. Limiares de colocação na VRAM (só se B1/B2 não bastarem)

| Campo | Conteúdo |
|---|---|
| Branch sugerida | `exp/vram-placement` (nova) |
| Condição de entrada | A4 mostra que o uso fica **abaixo** do target enquanto cópias vão para a RAM (decisões de `may_place`), ou que o crescimento dos heaps de textura é negado com folga. Os totais atuais só **indicam** pressão: antes de mudar os limiares, é obrigatória evidência **específica dos bytes recusados** por `may_place`/`may_grow` (hoje sem linha própria no log release), obtida primeiro por telemetria, sem variável nova |
| Onde mexer | `crates/larp-gpu/src/cardmem.rs:119` (`target` = budget − max(budget/16, 256 MiB)); `:242` (`may_grow`); `:254` (`may_place`, 4/5 do budget) |
| Justificativa / evidência | limiares fixos para qualquer placa; numa de 8 GB a margem relativa é diferente. Só a medição A4 diz se estão folgados ou apertados |
| Benefício esperado | menos tráfego pelo PCIe 3.0 x8 para cópias que caberiam na VRAM, ou menos despejo, conforme o lado que A4 indicar |
| Riscos / regressões | colocar mais na VRAM aproxima do budget e pode **causar** o colapso que se quer evitar (`cardmem.rs:5-9`) |
| Cache | NONE |
| Testes | unitário: `may_place`/`may_grow` com budgets de 8 GiB nos limites. Protocolo: B, C, D e E |
| Critério de aceite | igual a B1, mais a série `card memory` sem passar do budget com mais frequência que na base |
| Rollback | revert |

### B4. Workers de PSO sensíveis à folga de commit

| Campo | Conteúdo |
|---|---|
| Branch sugerida | `exp/pso-cache` (já existe, vazia) |
| Condição de entrada | A5 mostra folga de commit baixa durante o cenário A (partida a frio) ou paginação, com os workers de PSO ativos |
| Onde mexer | `crates/larp-gpu/src/pipeline/make.rs:2411` (`default_workers_for`) e `:2417` (`memory_cap`: 4 workers com 16 GB); amostragem de commit já existente em `make.rs:449-459` e a pausa com histerese em `:482`/`:518` (modelo a seguir) |
| Justificativa / evidência | cada worker custa memória (`docs/environment-variables.md:133`); a RC4 já pausa a retenção de pipelines abaixo de 4 GiB de folga, mas não reduz workers. Ideias: aura `65180c8`; upstream `agent/memory-capped-preload-presets` (`e843821d`) |
| Benefício esperado | menos paginação na partida a frio e em sessões longas com 16 GB |
| Riscos / regressões | partida mais lenta (menos workers); mais draws descartados por pipeline em construção; a pausa precisa de histerese para não oscilar |
| Cache | NONE (não muda a tradução nem os blobs) |
| Testes | unitário: a decisão de workers por folga, com histerese (seguir o padrão de `drawn_commit_paused`). Protocolo: cenário A (tempo até o controle liberado) e E; registrar folga de commit |
| Critério de aceite | sem piora do tempo até o controle liberado além do intervalo; menos tempo com folga abaixo do piso; sem novos crashes |
| Rollback | revert |

### B5. Workers de DirectStorage pela RAM disponível

| Campo | Conteúdo |
|---|---|
| Branch sugerida | `exp/dstorage-ram` (nova) |
| Condição de entrada | A5 mostra pressão de commit em D/E coincidente com leituras de streaming (travamentos em direção rápida) |
| Onde mexer | `crates/larp-hle/src/modules/dstorage.rs:567` (`memory_cap`: limite pela RAM **instalada**, 4 workers com ≤16 GiB) e o comentário em `:554-566` |
| Justificativa / evidência | upstream `agent/dstorage-available-ram-20261208` (`09e19aca`, fora da base) limita pela RAM **disponível**. Porta pequena e isolada |
| Benefício esperado | menos paginação durante streaming intenso com 16 GB |
| Riscos / regressões | menos workers deixam a descompressão mais lenta e aumentam o pop-in. Conflito de merge com o upstream se a branch dele entrar |
| Cache | NONE |
| Testes | unitário: o cálculo do limite com RAM disponível baixa e alta. Protocolo: D e E |
| Critério de aceite | travamentos por minuto em D/E não aumentam e a folga de commit melhora; sem pop-in novo na inspeção visual |
| Rollback | revert; se o upstream mesclar a própria versão, descartar a porta |

### B6. Estabilidade: só correções de crashes reproduzidos

| Campo | Conteúdo |
|---|---|
| Branch sugerida | `exp/stability-<sintoma>` (uma por crash) |
| Condição de entrada | A6 produz um crash **reproduzível** com `zip-logs` e, se for device removed, DRED |
| Onde mexer | definido pelo log. Antes de abrir branch: procurar no upstream (issue `#2714`, backlog de PRs `#4765`/`#4766`) um conserto já existente e preferir portá-lo |
| Justificativa / evidência | AGENTS.md: nada de correções às cegas. Sem reprodução, não há item |
| Benefício esperado | menos crashes por tentativa |
| Riscos / regressões | conforme a correção; mudanças só para AMD atrás de `is_amd()` |
| Cache | NONE, salvo se a correção for no tradutor, nos shaders, no cache de shaders ou nas chaves de blobs (aí sai da Fase 1) |
| Testes | teste de regressão do caso corrigido (obrigatório pelo AGENTS.md); protocolo: o cenário que crashava, até a taxa de crashes/tentativas ficar comparável |
| Critério de aceite | o crash não se repete no número de tentativas que antes o reproduzia; sem regressão de FPS nos cenários B–D |
| Rollback | revert |

---

## 4. Fora da Fase 1 (e por quê)

- **Versão de FSR por placa (P1.3):** se A3 mostrar diferença, vai para o perfil. Código só com dados de mais placas.
- **CPU de submissão, Zen 3, LOD dinâmico (P2/P3):** dependem de A5 apontar CPU. Esta fase é de memória e estabilidade.
- **FP16, fence de UAV, barreiras (P3):** Cache: FULL ou correção de corretude sem reprodução.
- **Teste de GPU `med3`:** não é alterado nesta fase. Falha registrada em [BUILD_GUIDE](BUILD_GUIDE.md) §4.

## 5. Entregáveis por item da etapa B

1. Uma branch `exp/*` a partir de `develop`, com um commit funcional, mais testes.
2. Build release com SHA-256 registrado e `cargo test --workspace --locked --no-fail-fast`, com a falha `med3` conhecida e nenhuma falha nova.
3. Tabela A/B de BENCHMARKS §8 preenchida pelo mantenedor na RX 6600, com a base de A1 como controle.
4. PR para `develop` com custo líquido (linhas, variáveis novas: nenhuma, trabalho novo em hot path), revisão do Codex e decisão pelo critério de aceite. Se o critério falhar, o PR é fechado e a branch fica registrada como resultado negativo.
