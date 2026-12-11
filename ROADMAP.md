# ROADMAP — Larp RDNA2 Edition

Base: `v1.3.1-amd-rc.4` (`2554c234`). Hardware-alvo: RX 6600 8 GB, 16 GB de RAM, Windows 11 (a máquina da Missão 1 tem Ryzen 5 5500).
Evidências: [docs/rdna2/TECHNICAL_AUDIT.md](docs/rdna2/TECHNICAL_AUDIT.md). Medição: [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md).

Revisão 2 (2026-12-11): ajustado conforme a revisão do Codex no PR #1. Revisão 3 (2026-12-11): P0.1b (reprodução off × FSR), uma referência aquecida por braço no P0.2 e Agility 1.620 como configuração do ensaio.

**Estado (2026-12-11):**
- **Fase 0 integrada.** O [PR #1](https://github.com/L0rdyy/larp-rdna2/pull/1) entrou em `develop` no merge `2bf881a8`. A ressalva da rodada 4 foi corrigida em `a30773bd`.
- **Build de referência:** concluída (P0.1).
- **Bancada em P:** pacote da RC4 conferido, com Agility 1.620.2, FSR SDK 2.4.0 e PresentMon 2.3.1. Scripts de cenários e relatório validados em modo de plano e com dados sintéticos. A primeira captura real fica com o mantenedor. [Preparação e comandos](docs/rdna2/RC4_BENCH_AUTOMATION.md)
- **Medições:** nenhuma ainda.
- **Próxima fase:** Fase 1, conforme [docs/rdna2/PHASE1_PROPOSAL.md](docs/rdna2/PHASE1_PROPOSAL.md).
  - **Etapa A:** [roteiro e piloto](docs/rdna2/STAGE_A_RUNBOOK.md) a partir do [Draft PR #2](https://github.com/L0rdyy/larp-rdna2/pull/2). O piloto em C compara `r0`, `base` e `fsr31` com FG desligada, mede FPS exibido e pacing e relaciona o CSV com o `play.log` em UTC. A captura depende da autorização para executar. Os cenários completos cobrem P0.1b–P0.4.
  - **Etapa B:** experimentos de código em `exp/*`, priorizando VRAM, RAM, streaming e estabilidade, só para as hipóteses que a etapa A confirmar.

Regras para todos os itens:
- Nenhum benefício aqui foi medido. Um item só sai de "proposto" com benchmark A/B na RX 6600 e revisão independente ([AGENTS-RDNA2.md](AGENTS-RDNA2.md)).
- Uma mudança por branch/PR. Mudanças só para AMD ficam atrás de `is_amd()` (`crates/larp-gpu/src/host.rs:17890`). Não tocar no escopo de blobs do PR #376 (`crates/larp-gpu/src/pipeline/blobs/tests.rs:252`).
- Mudar o tradutor ou os shaders é Cache: FULL e precisa ser anunciado.

Prioridades: **P0** diagnóstico e reprodução, que bloqueiam o resto; **P1** memória de vídeo em 8 GB, condicionada ao P0; **P2** atribuição de CPU/RAM e experimentos derivados; **P3** mudanças grandes ou de ganho incerto; **P4** documentação e acompanhamento do upstream.

---

## P0 — Build, linha de base e diagnóstico dos 7–8 FPS

### P0.1 Build reproduzível da base — **feito em 2026-12-11**
- **Resultado**: `cargo build --release --locked -p larp` da tag base, sem alterações, exit 0, em 161 s. SHA-256 do `larp.exe`: `0d6f00101b8894d278f3053086c03633c3acb26ab3324b5d0e95881f41543e0a`. Detalhes em [BUILD_GUIDE](docs/rdna2/BUILD_GUIDE.md).
- **Próximo**: criar saves isolados e referências de cache em `P:\larp-bench`. Na primeira execução, conferir `runs=` e a ausência de `D3D12 runtime: asking Windows ...`. Depois, rodar os cenários sem FG e consolidar o relatório.

### P0.1b Reproduzir o sintoma: upscaler do layer off × FSR
- **Justificativa**: o diagnóstico nasceu da queda para 7–8 FPS ao ligar o upscaling. Os ensaios P0.2–P0.4 mantêm o FSR ligado em todos os braços, então nenhum deles reproduz esse contraste.
- **Ensaio**: [BENCHMARKS §6.1](docs/rdna2/BENCHMARKS.md). Braço R0 com `upscaler = off` (fica o upscaler do título, que renderiza a **dois terços** da saída, `crates/larp-game/src/settings.rs:399-405`; não é resolução nativa). Braço R1 com `upscaler = fsr`, validado por `runs=`. Mesmo save, perfil, saída, FG desligada e cap; resolução interna efetiva registrada nos dois; uma referência de cache aquecida por braço.
- **Saída**: verificar a magnitude de 7–8 FPS no R1 e se o intervalo de FPS exibido de R1 fica abaixo do de R0. Os ensaios P0.2–P0.4 investigam as hipóteses levantadas pelo contraste.
- **Riscos**: nenhum (medição).

### P0.2 Validar qual FSR roda e quanto custa (H2), sem mudar código
- **Justificativa**: a versão é decidida na criação do contexto (`crates/larp-gpu/src/fsr.rs:260-346`). `LARP_FSR_VERSION` (`fsr.rs:278-296`) aceita o nome exato ou um prefixo seguido de ponto e é ignorada sem aviso se a versão não estiver listada. O relato ChekWL (RX 6600, 5600X, 32 GB, SDK 2.4.0) é indício, não prova, e a AMD declara suporte a FSR 4.1.2 nas RX 6000.
- **Ensaio**: runtime do FSR fixo (versão e SHA-256 das DLLs); braço A sem a variável; braço B com `LARP_FSR_VERSION=3.1`. Cada braço é validado pela linha `the title's upscaler context made ... runs=<provider>` (`fsr.rs:330-344`); `runs=?` torna a rodada inconclusiva, e o mesmo `runs=` nos dois braços torna o A/B de versões inconclusivo. Perfil, saída, escala e FG ficam iguais nos dois braços. `LARP_FSR_VERSION` entra na identidade do manifesto warm (`crates/larp-gpu/src/pipeline/manifest.rs:54-98,587-603`): prepare **uma referência de cache aquecida por braço**, com o mesmo procedimento, ou desligue o manifesto nos dois (`LARP_WARM_MANIFEST=0`), e confira o estado do manifesto no `play.log` ([BENCHMARKS §3](docs/rdna2/BENCHMARKS.md)).
- **Benefício esperado**: saber se a versão do FSR explica parte da queda.
- **Riscos**: nenhum no código.
- **Rollback**: remover a variável, o que devolve a seleção automática.

### P0.3 Testar a pressão de memória (H1), um fator por vez
- **Justificativa**: o código prevê o colapso acima do budget (`cardmem.rs:5-9`). O #4650 (RTX 3070 Ti, Proton, Series S, 1080p, upscaling nos dois braços, orçamento manual, uma sessão por condição) comparou a **prioridade do alias pool**, que a RC4 já liga por padrão (`residency.rs:108-128`). Não comparou o custo do upscaling.
- **Ensaio**: FSR, versão, escala e FG fixos. Variar um fator por vez: saída (720p → 1080p), depois perfil (Series S → X). Registrar a série temporal da linha `card memory` (`host.rs:2262-2269`) e da linha periódica de fps/ms/CPU/GPU (`host.rs:15227-15241`). O uso compartilhado sozinho não identifica despejo: o que se procura é uso próprio no budget junto com tempo de GPU e frametime crescendo. `--card-budget` menor é um ensaio à parte, porque muda as decisões do layer e o orçamento automático de streaming (`pager.rs:168-188,229-235`).
- **Riscos**: nenhum (medição).

### P0.4 Atribuir o teto de 20–30 FPS (CPU, GPU, esperas ou pacing)
- **Justificativa**: `docs/recommended-settings.md:30` reúne relatos de que "the processor is the limit", mas isso ainda não foi verificado na RX 6600.
- **Ensaio**: cenários B e C de BENCHMARKS sem FG e sem cap acima do título. Registrar da linha periódica: ms preparando (CPU), ms na GPU, draws por frame, draws descartados por pipeline em construção (`host.rs:15227-15241`); PresentMon (frametime, frames do app vs gerados); atividade de PSO e DirectStorage.
- **Saída**: decidir se P2 (CPU) vem antes de P1 (memória).

## P1 — Memória de vídeo em 8 GB (condicionada ao P0)

### P1.1 Perfil RX 6600 validado
- **Evidência**: [profiles/rx6600-8gb.example.ini](profiles/rx6600-8gb.example.ini) (proposto, não lido pelo programa); linha de 8 GB em `docs/recommended-settings.md:37`.
- **Testes**: cenários A–E com o perfil vs o padrão. **Rollback**: não usar o arquivo.

### P1.2 Descartar o heap reserva sob pressão (só se o P0.3 mostrar despejo)
- **Justificativa**: o pool já devolve heaps vazios excedentes e guarda um reserva por tipo (`crates/larp-gpu/src/heaps.rs:292-306`). Falta descartar esse reserva quando o uso passa do budget. O #2712 foi fechado sem merge; o Trinity tem uma porta opt-in (`4bbb60a`).
- **Antes de propor código**: medir quantos bytes os reservas ocupam acima do budget e quanto custa realocá-los (hitches).
- **Riscos**: churn de heaps; uma variável de ambiente nova exige plano para virar padrão ou ser removida.
- **Testes**: cenário E; teste unitário da política. **Rollback**: revert.

### P1.3 Versão de FSR por placa (só com evidência do P0.2)
- **Justificativa**: só se o P0.2 mostrar, **por versão e por placa**, que uma versão é pior na RX 6600. Uma guarda geral para RDNA 1/2 extrapolaria o teste: não fazer.
- **Forma provável**: documentar a recomendação no perfil, no lugar de mudar o padrão. Mudança de código só com dados de mais placas.
- **Rollback**: remover a variável / revert.

## P2 — CPU e RAM (depois do P0.4)

### P2.1 Perfil de CPU em áreas movimentadas
- Cenário C com `tools/frame-report` e Tracy (perfil `tracy`, só para localizar; FPS sempre medido no release). Workers de PSO (`pipeline/make.rs:2411-2426`) e de DirectStorage (`crates/larp-hle/src/modules/dstorage.rs:556-575`) registrados.

### P2.2 Experimento: build Zen 3 (`-C target-cpu=znver3`, LTO "fat", 1 codegen unit)
- Ideia do fork ChekWL (`969ef65`); o release atual usa `lto = "thin"` (`Cargo.toml`). Só faz sentido se o P2.1 mostrar CPU limitante. Risco: o binário não roda antes de Zen 3. Teste: A/B no cenário C, mesmo commit.

### P2.3 Experimento: workers sensíveis à folga de commit
- Ideias: aura `65180c8`; upstream `agent/memory-capped-preload-presets` (`e843821d`) e `agent/dstorage-available-ram` (`09e19aca`). Só se os cenários A ou E mostrarem pressão de commit. Teste: commit e travamentos.

## P3 — Mudanças grandes ou de ganho incerto

- **P3.1 FP16 nativo** (PR upstream #759, aberto; porta Trinity `a862c2f`): precisão, Cache: FULL, impacto em wave32/wave64.
- **P3.2 Fence de UAV em escritas `global_*`** (`agent/flat-uav-barrier`, `e60de8a5`): correção de corretude. Precisa reproduzir o artefato antes; Cache: FULL.
- **P3.3 Deduplicação de barreiras** (`zeref/gpu-barriers-dedup-kept`): validar com Debug Layer/GBV.
- **P3.4 LOD dinâmico** (ideia `LARP_DYN_LOD` do aura, `cbdfc09`): só depois de medir o custo dos draws e a perda visual.
- **P3.5 Sombras RT**: medir os toggles `rt_*` (`crates/larp-game/src/settings.rs:797-805`). Desligar o RT inteiro depende da implementação: o ChekWL teve imagem preta e o Trinity renderiza com outra implementação. Nenhum dos dois prova que isso funcione ou não na RC4.
- **P3.6 Custo de `state.after_foreign` após o FSR** (`fsr.rs:493`): medir antes de mexer.

## P4 — Documentação e acompanhamento

- **P4.1** Documentar `LARP_FSR_VERSION` (falta em `docs/environment-variables.md`), com a regra de correspondência e a validação por `runs=`.
- **P4.2** Script de coleta que só lê o `play.log` (versão/provider do FSR, orçamento de streaming, `card memory`, linha periódica) para preencher BENCHMARKS.
- **P4.3** Acompanhar `agent/residency-low-vram-default` (`2c83d1b6`): não muda o padrão numa RX 6600 que reporta ≥7 GiB e não exige retradução.
- **P4.4** Sincronizar o `main` do fork e revisar semanalmente as branches `agent/*` de memória.
- **P4.5** Guia em português da RX 6600 a partir do perfil validado em P1.1.

### Evidência para decidir a ordem dos experimentos

| Frente | O que observar na etapa A | Comparação a retomar depois da medição |
|---|---|---|
| Upscaling | A2/A3, FPS sem FG, escala e `runs=` efetivo | O pin de FSR do ChekWL já pode ser ensaiado com o override da RC4 |
| VRAM e streaming | A4 em C/D, `LOCAL`/budget, `NON_LOCAL`, recusas do pager e P99 | Reclaim do heap reserva do Trinity exige medir bytes recuperáveis. O backoff do aura e o limite de leituras do iceboerg00 dependem de evidência de pressão ou contenção |
| RAM de 16 GB | A5 em A/D/E, folga de commit do sistema, commit do processo e atividade de PSO/DirectStorage | Workers condicionados à folga de commit do aura só entram se houver pressão coincidente com a atividade dos workers |
| CPU/GPU e pacing | A5, preparação da CPU, espera pela GPU no log, `MsGPUBusy`, 1% low e P99 do mesmo trecho | Comparar o pacing do aura com `crates/larp-gpu/src/frame.rs` se os dados indicarem irregularidade de apresentação |

Os SHAs, a sobreposição com a RC4 e as diferenças de hardware dos relatos estão em [FORK_COMPARISON.md](docs/rdna2/FORK_COMPARISON.md).
