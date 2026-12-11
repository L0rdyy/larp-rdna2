# Auditoria técnica — base `v1.3.1-amd-rc.4` (`2554c234`)

Escopo: leitura do código-fonte do upstream na tag base. Nada foi executado contra o jogo. Todas as referências `arquivo:linha` são da tag `v1.3.1-amd-rc.4`. O que é **hipótese** está marcado como tal. Nenhum número de desempenho aqui foi medido por este fork: os números citados vêm do upstream (documentação, comentários, mensagens de commit, issues) ou de forks, com a fonte indicada e o contexto em que foram medidos.

Revisão 2 (2026-12-11): corrigida conforme a revisão do Codex no PR #1 (SHA `c1308cc6`). Revisão 3 (2026-12-11): disponibilidade do FSR qualificada (`e74f16ff`).

Hardware-alvo: RX 6600 (RDNA 2, 28 CUs, 8 GB GDDR6 em barramento de 128 bits, 32 MB de Infinity Cache, interface PCIe 4.0 x8; [especificação da AMD](https://www.amd.com/en/products/graphics/desktops/radeon/6000-series/amd-radeon-rx-6600.html)), 16 GB de RAM, Windows 11. A máquina da Missão 1 tem Ryzen 5 5500 (Zen 3 "Cezanne", 6 núcleos/12 threads, 16 MB de L3, só PCIe 3.0). Se essa for a CPU-alvo, a RX 6600 roda em PCIe 3.0 x8, o que encarece tudo o que transborda da VRAM ou é enviado à placa a cada frame.

Sintomas relatados (1.3.1 AMD RC2): 21–29 FPS a 720p sem upscaling; 7–8 FPS com upscaling; quedas em áreas movimentadas; travamentos com muitos NPCs/veículos/efeitos; baixa nitidez.

---

## 0. Resumo executivo

1. **Teto de ~20–30 FPS: hipótese de limite de CPU, a confirmar na RX 6600.** `docs/recommended-settings.md:30` relata que o jogo roda "about 20 to 30 frames a second on every card" e que "the processor is the limit", com base em relatos da comunidade. A faixa de 21–29 FPS a 720p é compatível com esse relato, mas o código não estabelece a causa nesta placa. A atribuição exige medir o tempo de preparação na CPU, o tempo de GPU, as esperas, o cap e a atividade de PSO e DirectStorage. A linha periódica do `play.log` já traz parte disso (`crates/larp-gpu/src/host.rs:15227-15241`).
2. **7–8 FPS com upscaling: três hipóteses independentes, nenhuma confirmada.** Cada uma precisa de um ensaio que varie um único fator (ver §10 e o ROADMAP P0):
   - **H1, pressão de memória e despejo de VRAM.** O código prevê o colapso quando o uso passa do budget (`cardmem.rs:5-9`). O upstream mitigou um caso de despejo do alias pool (`residency.rs:108-128`; issue #4650). O #4650 foi medido em outro contexto (RTX 3070 Ti, Proton, Series S, 1080p, upscaling ligado nos dois braços, orçamento de streaming manual, uma sessão por condição) e comparou a prioridade do alias pool, não o custo do upscaling. A RC4 já liga essa prioridade por padrão.
   - **H2, versão de FSR inadequada para a RX 6600.** A versão é decidida na criação do contexto, e o log registra o provider efetivo em `runs=` (`crates/larp-gpu/src/fsr.rs:324-346`). Um relato de fork (ChekWL, RX 6600 + Ryzen 5 5600X + 32 GB, FidelityFX SDK 2.4.0) diz que o FSR 4.x é escolhido sem `LARP_FSR_VERSION`. Segundo a AMD (GPUOpen), o SDK 2.4 traz suporte oficial a FSR 4.1.2 nas RX 6000. Logo, FSR 4 numa RX 6600 não é um erro em si. O que falta é medir o custo por versão nesta placa.
   - **H3, combinação de saída e escala.** Uma saída maior com escala alta pode dar resolução interna superior aos 720p "sem upscaling" (`dlss.rs:321-328`).
3. **A RC4 já tem proteções de memória que cobrem a RX 6600**: corte automático do orçamento de streaming (`pager.rs:170-188`), empacotamento de cópias pequenas em AMD (`cardmem.rs:290-316`) e prioridades de residência WDDM e do alias pool (`residency.rs`). Antes de propor código novo é preciso medir se, e quando, a placa passa do budget.
4. **As correções de estabilidade AMD já estão na base** (`LARP_NO_LIVE_QUADS`, `LARP_HEAP_FIRST_LANE`, `LARP_COHERENT_VIEWS`, `LARP_COMPILER_GUARD`, limite padrão de 8 workers de PSO em AMD). Os forks antigos trazem versões anteriores dessas mesmas correções.

---

## 1. Gerenciamento e residência de VRAM; perfis series-s / series-x

| Ponto | Onde | O que faz |
|---|---|---|
| Perfil do console | `crates/larp-gpu/src/console.rs:9-27` | `Console::{SeriesX (padrão), SeriesS}`. `title_memory()` informa ao título 10 GiB + 3,5 GiB (X) ou 7.776 MiB (S). O título dimensiona os orçamentos pelo tipo de console, não pela placa do PC (`console.rs:20-21`). |
| Orçamento de VRAM do layer | `crates/larp-gpu/src/cardmem.rs:1-41` | Lê budget e uso do WDDM uma vez por frame. Meta = budget − max(budget/16, 256 MiB) (`cardmem.rs:116-121`). |
| Crescimento dos heaps de textura | `cardmem.rs:242-246` (`may_grow`) | Só cresce se `used + crescido + bytes <= target`. |
| Cópias na VRAM vs RAM | `cardmem.rs:254-261` (`may_place`) | Uma cópia vai para a VRAM só se o uso ficar abaixo de 4/5 do budget. |
| Alias pool compartilhado | `cardmem.rs:263-282` (`share_pool`); `SHARE_UNDER = 10 GiB` em `:318-322` | Cópias host do alias pool compartilham memória em placas com budget abaixo de 10 GiB. |
| Empacotar cópias pequenas | `cardmem.rs:284-316` (`pack_copies`, `packs_on`) | Em AMD, no Windows, com budget abaixo de 10 GiB: cópias de até 192 KiB, quatro por heap de 256 KiB. Medido pelo upstream numa RX 6600 XT: ~430 MB a menos (`docs/environment-variables.md:187`). |
| Prioridades WDDM | `crates/larp-gpu/src/residency.rs:99` (`enabled`), `:108-128` (`alias_pool`, com o histórico #3789/#4650), `:141` (`for_texture_flags`), `:188` (`SetResidencyPriority`) | Padrões gerais sob suas condições (`LARP_RESIDENCY_PRIORITY` ligado; alias pool em `HIGH` em placas sem alias pool próprio, abaixo de 10 GiB). |
| Memória vista pelo sistema | `host.rs:2262-2269` (`card_memory_line`: própria em uso / budget, compartilhada em uso / limite); `host.rs:17849-17852`, `:17974-17977` (`QueryVideoMemoryInfo` LOCAL/NON_LOCAL); `host.rs:17882` (`adapter_memory`) | A memória compartilhada (NON_LOCAL) inclui alocações normais de upload e readback. Sozinha, não identifica despejo. |
| Memória da placa mapeável pela CPU | `host.rs:18103-18162` | `D3D12_HEAP_TYPE_GPU_UPLOAD` só quando o runtime anuncia suporte (`host.rs:18119-18132`, `CheckFeatureSupport` OPTIONS16). |

Leitura para a RX 6600: a tabela do upstream recomenda Series S em 8 GB (`docs/recommended-settings.md:37`). A regra de recomendação cita relatos de Series X em 4K com 8–12 GB a 2–12 FPS (`crates/larp-hle/src/settings/recommend.rs:260`). **Ponto de verificação**: confirmar no `play.log` o perfil, a saída e a escala usados em cada teste de 7–8 FPS.

## 2. Streaming de texturas e modelos (pager, DirectStorage)

| Ponto | Onde | O que faz |
|---|---|---|
| Alocador de streaming | `crates/larp-gpu/src/pager.rs:1-80` (doc do módulo) | Substitui o pager do título. Uma arena write-watched com buddy allocator para blocos de 64 KiB e páginas pequenas de 4 KiB. Mantém o contador do título e recusa o que não cabe no orçamento. |
| Orçamento automático | `pager.rs:168-188` (`auto_stream_budget`), `:212-250` (`lower_budget`; leitura do budget do processo em `:229-235`) | Quando a VRAM física fica abaixo de 10 GiB e não há `--stream-budget`, o orçamento é **um terço do menor valor entre o budget do processo e a memória física, alinhado para baixo a 64 KiB**. Os 10 orçamentos por categoria caem na mesma proporção. O valor **só reduz** o orçamento do título; nunca o aumenta. O budget do processo vem de `cardmem::figures()`, de modo que um `--card-budget` menor também reduz esse orçamento. Teste: `pager.rs:1308-1310`. |
| Aviso de orçamento manual baixo | commit `1bbec0a4` (#4414), entre RC2 e RC4 | Avisa uma vez quando um `--stream-budget` manual deixa o streaming sem memória. |
| Nível de detalhe de textura | `cardmem.rs:208` (`ask_texture_drop`) | A opção "Texture detail" pede níveis de mip mais grossos ao título. |
| DirectStorage (HLE) | `crates/larp-hle/src/modules/dstorage.rs:556-575` (`memory_cap`), `:611` (`LARP_DSTORAGE_WORKERS`) | Workers de descompressão limitados pela RAM instalada: 4 com ≤16 GiB (16 GB físicos aparecem como 15). Prioridade `BELOW_NORMAL`. |
| Correções RC2→RC4 | `45a1509f`, `0f50bf7b`, `f9d8aeef`, `be926498` | Estabilidade. |

Fora da base (branches `agent/*` do upstream, não mescladas em `main` em 2026-12-11; entre parênteses, o commit de implementação e a ponta da branch quando diferem):
- `agent/dstorage-available-ram-20261208` (`09e19aca`): workers limitados pela RAM **disponível**.
- `agent/dstorage-stats-reservoir-20261208` (implementação `20c17f75`; ponta `21b354d9`, que é um teste): limita a memória das amostras de espera.
- `agent/stream-budget-6gb-cap-20261208` (`acae2aad`): limite para placas de 6 GiB; não afeta 8 GB.

## 3. Alocação e fragmentação

- D3D12MA compilado de `crates/larp-gpu/d3d12ma/` (`crates/larp-gpu/build.rs`) e usado em `src/texheap.rs`.
- Heaps próprios com free-list (`crates/larp-gpu/src/heaps.rs`). **O pool já devolve heaps vazios excedentes**: um heap esvaziado é liberado quando já existe outro vazio, de modo que fica um reserva por tipo (`heaps.rs:292-306`, `put_back`).
- O que falta na base é descartar esse **último heap reserva** quando o uso está acima do budget. O PR upstream #2712 (que fazia isso, entre outras coisas) foi fechado sem merge. O fork Trinity portou a parte dos pools como opt-in (`4bbb60a`, `LARP_OVERBUDGET_RECLAIM`). Antes de qualquer porta, é preciso medir quantos bytes isso recupera e quanto custa realocar (ROADMAP P1.2, condicionado ao P0).
- A granularidade de 256 KiB do driver AMD para buffers commitados já é tratada (`cardmem.rs:284-316`).

## 4. Pressão de RAM e paginação (16 GB)

São duas métricas diferentes, que não devem ser confundidas:
- **Conta do próprio layer** (`16d1e928`, docs): o larp descreve o seu "commit" como RAM em uso mais VRAM em uso, pelos pools que ele contabiliza.
- **Campos do Windows** (`18b3472a`): as linhas de memória passaram a registrar o commit do processo (`private_bytes()`) e o commit e o limite do sistema (`system_commit()`). Ver `crates/larp-gpu/src/shadow.rs:1743` e `host.rs:2357-2361` (`commit_fields`).
- O overlay F9 da RC4 já usa `private_bytes()` (`crates/larp-gpu/src/overlay/perf.rs:536-542`), então a mudança `4e0cbe9` do fork Trinity já está coberta.

Pausas por folga de commit: a retenção de variantes de máscara quad pausa abaixo de 4 GiB (`docs/environment-variables.md:139`), assim como a retenção dos pipelines desenhados (`:150`). `LARP_KEEP_GRAPHICS_PIPELINES` só é indicado com 64 GB (`:151`). O piso de RAM livre para cópias-sombra na placa é `LARP_HOST_RAM_FLOOR_MB=768` (`:163`).

Workers de PSO: com 16 GB o padrão é 4 (`crates/larp-gpu/src/pipeline/make.rs:2411-2426`), ~0,5 GB cada (`environment-variables.md:133`).

**Hipótese**: com VRAM transbordando para a memória compartilhada, a RAM do sistema também é consumida, e a paginação de RAM se soma à pressão de VRAM. O fork aura (`65180c8`) suspende os workers extras abaixo de 2 GiB de commit livre. É ideia para estudo, não evidência.

## 5. Tradução e compilação de shaders

- Tradução GFX10 → DXIL em `crates/larp-shader/` (lowering em `src/emit/lower.rs`). Registro de fontes para a chave de cache: `crates/larp-shader/src/lib.rs:68` (`sources()`).
- **Wave size**: o host informa `WaveLaneCountMin/Max`, com override por `LARP_HOST_MAX_WAVE` (`crates/larp-gpu/src/host.rs:3213-3221`). A divisão de um programa wave64 do console em waves de 32 só acontece quando `host_uses_wave32()` é verdadeiro (`lower.rs:2680-2690`): host limitado a 32 lanes (NVIDIA) ou wave32 forçado. Ver o ramo em `lower.rs:3042-3057` e o tratamento de LDS e troca entre metades em `lower.rs:3122-3139`. **Numa RX 6600 (wave máximo 64), esse ramo não é tomado por padrão**, e os programas wave64 do console continuam wave64. O fork ChekWL relata que forçar wave32 não ajudou na RX 6000.
- Cache de traduções em disco: `crates/larp-gpu/src/shader_cache.rs:1-10`.
- Shaders de substituição (`shaders/replace/*.hlsl`), compilados na build pelo dxc (`apps/larp/build.rs`; saída em `<repo>/target/shader-replace`). Em runtime: `crates/larp-gpu/src/shader_replace.rs` (busca de pastas em `:400-444`), `LARP_SHADER_REPLACE` (`environment-variables.md:181`).
- Correções AMD na base (parte da chave de cache): `LARP_NO_LIVE_QUADS` (`environment-variables.md:200`, confirmado em RX 6600), `LARP_HEAP_FIRST_LANE` (`:202`), `LARP_COHERENT_VIEWS` (`:201`), `LARP_LOOP_EXIT` e `LARP_JOIN_EDGES` (`:198-199`, medidos em RX 7900 XT), `LARP_DEFER_DISCARDS` (experimental, `:183`).
- Fora da base: `agent/flat-uav-barrier-20261207` (`e60de8a5`), fence de UAV em `s_barrier` para escritas `global_*`. É correção de corretude, que pede a reprodução de um erro e implica Cache: FULL.
- FP16 nativo: o PR upstream #759 está aberto. O fork Trinity portou como opt-in (`a862c2f`).
- **Teste de GPU que falha nesta máquina (registrado, não alterado)**: `med3_bit2_matches_baseline_for_all_permutations_and_edge_cases` (`larp-shader`) falha no backend de hardware da RX 6600: com entrada NaN e limites `-0`/`+0`, a placa devolve `+0` onde o teste espera `-0`. O teste exercita o caminho `LARP_HOST_FLOAT` bit 2, que em runtime só é ativado em NVIDIA (`crates/larp-gpu/src/host.rs:3281-3292`), então não indica regressão do jogo em AMD. Evidências completas (mensagem, hardware, log `P:\larp-build\test-workspace-nff.log`) em [BUILD_GUIDE §4](BUILD_GUIDE.md).

## 6. Pipeline D3D12, PSO e cache de pipelines

- Criação: `crates/larp-gpu/src/pipeline/make.rs`. Workers em `make.rs:2351-2389`: **o padrão** em AMD é limitado a 8 (crashes do `amdxc64`, #208), e `LARP_PRELOAD_THREADS` sobrescreve esse limite.
- Cache de blobs por adaptador, driver e PIX (invariante do PR #376): `crates/larp-gpu/src/pipeline/blobs.rs:3`, `:267`, `:801`. Teste obrigatório: `blobs/tests.rs:252`.
- São dois mecanismos distintos: o **manifesto warm** dos pipelines compilados (`environment-variables.md:143-145`, `LARP_PIPELINE_CACHE_DIR`) e a **retenção em RAM dos pipelines desenhados** (`drawn-pipelines.txt`, `LARP_KEEP_DRAWN_PIPELINES`, `:150`).
- `LARP_QUAD_VARIANT_WAIT` (`:139`) trata só da **variante de máscara quad** (o fade-in pontilhado) de um pipeline: sem ela, a variante não vista é desenhada com o pipeline base até ficar pronta. Não é a regra geral para qualquer PSO que falte.
- Correções RC2→RC4: `1243a7b0`, `15e1720e`, `fa933920`, `ee28f114`, `b2469b0b` e `4f8d3968` (root signatures AMD).

## 7. Sincronização CPU–GPU

- Fences: `crates/larp-gpu/src/fence.rs:179-202`, `:183`.
- Enhanced Barriers para as texturas do título (`crates/larp-gpu/src/barriers.rs`). `title_transition` (`barriers.rs:1088`) é usado em volta do dispatch do FSR (`fsr.rs:440-490`).
- RC2→RC4: `86ae4598` (barreiras UAV dentro do batch de RT).

## 8. Threads e contenção

- Estruturas globais com `Mutex`/`RwLock`, por exemplo `PLACED_TEXTURES` (opt-in `LARP_TEXTURE_AT_CACHE`, `environment-variables.md:210`, sem ganho consistente medido) e os locks do heap de descritores (`tools/descriptor_locks.rs`).
- O contexto FSR é usado sob um `Mutex` (`fsr.rs:181`).
- **Hipótese**: num Ryzen 5 5500, título, layer, 4 workers de PSO e 4 de DirectStorage disputam 12 threads. Para atribuir a causa: na linha periódica do `play.log` (`host.rs:15227-15241`), comparar o tempo de preparação na CPU, o tempo na GPU, draws por frame e draws descartados por pipeline em construção; depois, Tracy no perfil `tracy`.

## 9. LOD e distância de renderização

- O larp mantém fixa a escala de LOD do título quando o próprio título a altera ao vivo (`crates/larp-hle/src/settings.rs:921`, `lod_hold`).
- Não há LOD dinâmico na base. O fork aura tem `LARP_DYN_LOD` (`cbdfc09`). Fica para P3 até se medir quanto custam os draws e quanto se perde visualmente.

## 10. FSR / DLSS — upscaling e os 7–8 FPS

Caminho do código:
- O título chama FidelityFX por 4 imports, que o larp substitui (`crates/larp-gpu/src/dlss.rs:1-45`). O título só escolhe o caminho FidelityFX no Series S; o larp desvia essa escolha (`dlss.rs:13-15`).
- Upscaler padrão: DLSS se estiver pronto, senão FSR se estiver pronto, senão o do título (`dlss.rs:153-161`, `asked_upscaler`). **Ter o loader `fsr\amd_fidelityfx_loader_dx12.dll` não basta**: o FSR só conta como pronto se o runtime FidelityFX foi preparado **e** lista pelo menos um upscaler para o dispositivo (`fsr.rs:145-159`, `prepare`/`ready`; `dlss.rs:129-135`). Um upscaler pedido que não está pronto deixa o do título, e `status` diz por quê (`environment-variables.md:77,97` descreve o arquivo esperado).
- Resolução interna: `dlss.rs:321-328` (`render_size`), escala padrão 0,5 (`dlss.rs:101`; `environment-variables.md:78`), grade de 16 px (`dlss.rs:124-127`). Com saída de 1080p e escala 0,5, dá **960×544**.
- Dispatch FSR: `fsr.rs:418-500`. Transições em volta do dispatch (`:440-490`) e `state.after_foreign(list)` (`:493`). O layer passa os recursos host diretamente (`dlss.rs:1537-1570`). Entradas aliasadas passam por `crate::texture::alias` (`dlss.rs:1542`), **que pode gerar cópia**. O código do layer não diz nada sobre o que a DLL do FSR faz internamente.
- **Seleção da versão de FSR**: a escolha efetiva acontece em `fsr::create` (`fsr.rs:260-346`). `LARP_FSR_VERSION` (`fsr.rs:278-296`) aceita o nome exato ou um prefixo seguido de ponto entre as versões que o runtime lista. Se não houver correspondência, a variável é **ignorada sem aviso**, e o log de override (`fsr.rs:287`) registra só o que foi pedido. O provider efetivo é consultado logo após a criação (`ffx::provider`, `crates/larp-gpu/src/ffx.rs:349-357`) e aparece no log como `runs=` na linha `"<nome>: the title's upscaler context made"` (`fsr.rs:330-344`). `runs=?` é inconclusivo. `fsr::version` (`fsr.rs:166-170`) só informa o que o último contexto rodou ou, sem contexto, a primeira versão listada. `LARP_FSR_VERSION` não está documentada em `docs/environment-variables.md`, que só traz `LARP_FSR_FG_VERSION`.

Hipóteses (cada ensaio varia **um** fator e fixa os demais):

| # | Hipótese | Evidência | Ensaio |
|---|---|---|---|
| H1 | Pressão de memória: com upscaling, a saída e os recursos levam o uso além do budget, e o WDDM despeja recursos. | Código: `cardmem.rs:5-9`, `residency.rs:108-128`. Contexto do #4650: RTX 3070 Ti/Proton/Series S/1080p, upscaling ligado nos dois braços, orçamento manual, uma sessão por condição; comparava a prioridade do alias pool, que a RC4 já liga por padrão. | Fixar FSR, versão, escala, perfil e FG; variar um fator de pressão por vez (saída 720p→1080p; Series S→X). Cruzar a série temporal da linha `card memory` (`host.rs:2262-2269`) com o tempo de GPU e o frametime da linha periódica (`host.rs:15227-15241`). Baixar `--card-budget` muda as decisões do layer e o orçamento automático de streaming (`pager.rs:168-188,229-235`): é um ensaio à parte. |
| H2 | A versão de FSR escolhida custa caro demais na RX 6600. | `fsr.rs:260-346`; relato ChekWL (SDK 2.4.0, RX 6600, 5600X, 32 GB). A AMD declara suporte a FSR 4.1.2 nas RX 6000 (GPUOpen). | Fixar o pacote do runtime (registrar versão e SHA-256 das DLLs); comparar o automático com `LARP_FSR_VERSION=3.1`; validar cada braço por `runs=`. |
| H3 | Combinação de saída e escala com resolução interna maior que a esperada. | `dlss.rs:321-328`; escalas em `environment-variables.md:78`. | Registrar saída e escala efetivas em cada teste. |
| H4 | Frame generation ligada junto. | `docs/recommended-settings.md:37`. | FG off/on como ensaio separado. |

Nitidez: o sharpening do upscaler (`upscaler_sharpening` / `LARP_SHARPENING`) vem desligado por padrão (`environment-variables.md:79`). O FSR recebe a força de `crate::sharpen::strength()` (`fsr.rs:465-467`).

## 11. Frame pacing, latência e frame generation

- Pacing pelo cap: `crates/larp-gpu/src/frame.rs:67`. Swap chain `FLIP_DISCARD` (`host.rs:17611`), tearing quando suportado (`host.rs:14685-14690`).
- Anti-Lag 2: `LARP_ANTILAG2` (`environment-variables.md:174`).
- FG: `fsrfg.rs`, `dlssfg.rs`, `mvfg.rs`; ritmo pelo primeiro frame gerado (`LARP_FG_PACE_MADE`, `:88`). Na tabela do upstream, FG não é proposta para 8 GB.

## 12. Ray tracing

- `crates/larp-gpu/src/rt.rs`, `bvh.rs`. Opções do título: `rt_directional_shadows`, `rt_local_shadows`, `rt_lod_light_shadows`, `rt_dynamic_shadows` (`crates/larp-game/src/settings.rs:797-805`) e `global_illumination_quality` (`:752`).
- Os resultados com RT desligado valem **para a implementação de cada fork**. No fork ChekWL, o `LARP_RT=off` (`rt.rs`, `969ef65`) deixou a imagem preta. O fork Trinity relata renderizar com RT desligado em outra implementação (`354ae05`; RX 6650 XT: 34,2 FPS / p99 31,6 ms com RT off contra 30,8 / 35,9 com RT on, números do fork). Nada disso prova que desligar o RT inteiro seja impossível, nem que uma porta seja viável na RC4. Os toggles por recurso são o primeiro passo mensurável.

## 13. Gargalos RDNA 2

Ver [RDNA2_OPTIMIZATION.md](RDNA2_OPTIMIZATION.md).

## 14. Sobrecarga de diagnóstico, overlay e log

- `LARP_CARD_TIMES` (`crates/larp-gpu/src/cardzones.rs:3,66,123`) tem custo próprio (`3ae8a839`, #4183).
- `LARP_D3D12_DRED` marca cada draw; o fork ChekWL relata de 4.000 a 11.000 marcadores por frame. Nunca medir FPS com DRED ligado.
- Build `diagnostics` (perfil `diag`): mais checagens. Medir só com release.
- Overlay F9: já usa `private_bytes()` (§4).

## 15. Driver AMD

- Driver na máquina da Missão 1: 32.0.21045.29003 (2026-11-16).
- Notas de release da AMD consultadas (26.10.1, 26.11.2, 26.12.1): nenhuma correção D3D12 específica para este caso.
  - https://www.amd.com/en/resources/support-articles/release-notes/RN-RAD-WIN-26-12-1-POLARIS-VEGA.html
  - https://www.amd.com/en/resources/support-articles/release-notes/RN-RAD-WIN-26-11-2.html
  - https://www.amd.com/en/resources/support-articles/release-notes/RN-RAD-WIN-26-10-1.html
- FSR 4 em RX 6000 (FidelityFX SDK 2.4): https://gpuopen.com/learn/amd-fsr-sdk-2-4-rx-6000-ryzen-apus/
- Problemas de driver conhecidos pelo upstream: #208 (`amdxc64` em compilação paralela), #151/#636 (heap de views), #353/#430 (quads vivos), shader de vidro `cad3ecfdcdcf2a7d` (`environment-variables.md:131`).

## 16. Histórico RC2 → RC4

`git log v1.3.1-amd-rc.2..v1.3.1-amd-rc.4`: 307 commits (incluindo merges), 145 arquivos, +15.406/−1.178. Relevantes:

| Commit | Assunto |
|---|---|
| `4f8d3968` | perf(gpu): root signatures AMD (#5401) |
| `c64d77b3` | placa NVIDIA reportada pelo DXVK com vendor id AMD não é tratada como AMD |
| `89776198` | alias pool com o máximo de páginas que a contagem comporta (#4585) |
| `1bbec0a4` | aviso de orçamento de streaming manual sem memória (#4414) |
| `fcacd683` | docs: deixa de recomendar `stream_budget` baixo para 6 GB |
| `16d1e928` / `18b3472a` | docs da conta de commit do layer / campos de commit do Windows nas linhas de memória |
| `8f49177b` | folga de commit em conclusões guardadas de pipeline (#4499) |
| `da95d17e` | libera snapshot obsoleto de span de heap (#4726) |
| `549b0dfc`, `0605797f`, `1243a7b0` | caches/heaps/mips/workers |
| `86ae4598` | RT: barreiras UAV dentro do batch (#5464) |
| `45a1509f`, `0f50bf7b`, `f9d8aeef`, `be926498` | DirectStorage |
| `9334f419`, `27deb6d0`, `14f5212c` | só Wine/Proton |

Branches `agent/*` de memória, streaming ou barreiras (nenhuma em `main` nem na RC4 em 2026-12-11): `dstorage-available-ram`, `dstorage-stats-reservoir`, `flat-uav-barrier`, `host-ram-floor-auto`, `memory-capped-preload-presets`, `residency-low-vram-default` (`2c83d1b6`: liga as prioridades por padrão só com ≥7 GiB e não muda nada numa RX 6600 que reporta 8 GB), `stream-budget-6gb-cap`, `spare-state-pool-cap`, `streamed-inline-chunks`, `uma-shared-memory-budget`, `mips-kept-queue`, `memory-hotpath`, `session-memory-hotpath`, `memory-pressure-sampler`.

## 17. Código sensível

Busca por palavras-chave (`decrypt`, `aes`, `drm`, `denuvo`, `xvd`, `cik`) em `crates/` e `apps/`: nenhuma rotina de descriptografia ou de contorno de proteção. "XCRD" é o nome da API DirectStorage do console. Não houve análise além dessa busca. O layer faz hooks e patches de memória do executável do título para compatibilidade (por exemplo, `pager.rs:212-250` e `apps/larp/src/hooks.rs`). O fork não deve estender essa área para nada além de compatibilidade e desempenho.
