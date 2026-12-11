# Auditoria técnica — base `v1.3.1-amd-rc.4` (`2554c234`)

Escopo: leitura do código-fonte do upstream na tag base, sem executar nada contra o jogo. Todas as referências `arquivo:linha` são da tag `v1.3.1-amd-rc.4`. Onde algo é **hipótese**, está marcado como tal. Nenhum número de desempenho aqui foi medido por este fork: os números citados vêm do próprio upstream (documentação, comentários, mensagens de commit) ou de forks, com a fonte indicada.

Hardware-alvo: RX 6600 (RDNA 2, 28 CUs, 8 GB GDDR6 em barramento de 128 bits, 32 MB de Infinity Cache, interface **PCIe 4.0 x8**), 16 GB de RAM, Windows 11. A máquina da Missão 1 tem **Ryzen 5 5500** (Zen 3 "Cezanne", 6 núcleos/12 threads, 16 MB de L3, **só PCIe 3.0**). Se essa for a CPU-alvo, a RX 6600 roda em **PCIe 3.0 x8** (~7,9 GB/s por sentido). Isso importa para tudo o que transborda da VRAM ou é enviado à placa todo frame.

Sintomas relatados (1.3.1 AMD RC2): 21–29 FPS a 720p sem upscaling; 7–8 FPS com upscaling; quedas em áreas movimentadas; travamentos com muitos NPCs/veículos/efeitos; baixa nitidez.

---

## 0. Resumo executivo

1. **O teto de ~20–30 FPS é, segundo o próprio upstream, de CPU.** `docs/recommended-settings.md:30` diz que o jogo roda "about 20 to 30 frames a second on every card, from an RTX 2070 to an RTX 4090, and the processor is the limit", e que o modo do upscaler e o tamanho da saída "barely move the frame rate". Os 21–29 FPS a 720p da RX 6600 cabem nesse padrão. Reduzir resolução não vai tirar a RX 6600 desse teto: o ganho vem de CPU (submissão, tradução, locks), não de GPU.
2. **Os 7–8 FPS com upscaling não combinam com um teto de CPU. Combinam com VRAM esgotada ou com um upscaler caro demais para RDNA 2.** Há três hipóteses com evidência no código ou na documentação (detalhes na §10):
   - **H1, transbordo de VRAM e paginação via PCIe.** Saída maior (por exemplo, 4K do perfil Series X) mais os recursos do FSR em resolução de saída passam do orçamento WDDM de uma placa de 8 GB. O upstream documenta a mesma assinatura: 25,9 → 7,7 FPS com espera de GPU de 98 ms numa placa de 8 GB (`docs/environment-variables.md:204`, issue #4650), e "Series X at 4K on 8-12 GB cards gives 2 to 12 fps" (`crates/larp-hle/src/settings/recommend.rs:260`).
   - **H2, FSR 4 escolhido em RDNA 2.** `crates/larp-gpu/src/fsr.rs:8-9` e `:166-170` usam a versão de upscaler **mais nova** que o runtime oferecer. O fork ChekWL/larp-amd (branch `rx6600`, `docs/rx6600.md`) relata que, sem `LARP_FSR_VERSION=3`, o larp escolhe FSR 4.x numa RX 6600. O override `LARP_FSR_VERSION` existe (`fsr.rs:278-296`), mas **não está documentado** em `docs/environment-variables.md`, que só traz `LARP_FSR_FG_VERSION`.
   - **H3, renderização interna maior do que se imagina.** Com o upscaler do próprio título (sem FSR/DLSS do larp), o jogo renderiza a 2/3 da saída. No fork ChekWL isso deixou a RX 6600 limitada por GPU, a ~10 FPS.
3. **A RX 6600 está bem coberta pelas proteções de memória que o upstream já tem**: corte automático do orçamento de streaming para 1/3 da VRAM em placas com menos de 10 GiB (`pager.rs:170-188`), empacotamento de cópias pequenas em AMD com menos de 10 GB (`cardmem.rs:290-316`, medido numa RX 6600 XT: ~430 MB a menos), prioridades de residência WDDM e do alias pool (`residency.rs`). O risco não é falta de mecanismo. É configuração (Series X, 4K, orçamento manual) ou um FSR inadequado empurrando a placa para fora desses limites.
4. **Correções de estabilidade AMD já estão na base** (`LARP_NO_LIVE_QUADS`, `LARP_HEAP_FIRST_LANE`, `LARP_COHERENT_VIEWS`, limite de 8 workers de PSO em AMD). Vários forks antigos (iceboerg00, ChekWL, Trinity) trazem versões anteriores dessas mesmas correções. Não há motivo para importá-las.

---

## 1. Gerenciamento e residência de VRAM; perfis series-s / series-x

| Ponto | Onde | O que faz |
|---|---|---|
| Perfil do console | `crates/larp-gpu/src/console.rs:9-27` | `Console::{SeriesX (padrão), SeriesS}`. `title_memory()` informa ao título 10 GiB + 3,5 GiB (X) ou 7.776 MiB (S). O título dimensiona orçamentos **pelo tipo de console**, não pela placa do PC (`console.rs:20-21`). |
| Orçamento de VRAM do layer | `crates/larp-gpu/src/cardmem.rs:1-41` | Lê budget/uso do WDDM uma vez por frame. Meta = budget − max(budget/16, 256 MiB) (`cardmem.rs:116-121`). Classes de pool: cache (descartado primeiro), "pode ir para RAM", demanda do título, obrigatório. |
| Crescimento dos heaps de textura | `cardmem.rs:242-246` (`may_grow`) | Só cresce se `used + crescido + bytes <= target`. |
| Cópias na VRAM vs RAM | `cardmem.rs:254-261` (`may_place`) | Uma cópia de memória do título vai para a VRAM só se o uso ficar abaixo de 4/5 do budget. |
| Alias pool compartilhado | `cardmem.rs:268-287`, `SHARE_UNDER = 10 GiB` em `:318-322` | Em placas com budget abaixo de 10 GiB, as cópias host do alias pool compartilham memória. O comentário cita 9,4–9,7 GB usados sem isso no perfil Series S. |
| Empacotar cópias pequenas | `cardmem.rs:290-316` | AMD, Windows, budget abaixo de 10 GiB: cópias de até 192 KiB, quatro por heap de 256 KiB (o driver AMD reserva ≥256 KiB por buffer commitado). Doc: `docs/environment-variables.md:187` (RX 6600 XT, ~430 MB a menos). |
| Prioridades WDDM | `crates/larp-gpu/src/residency.rs:99` (`enabled`), `:124` (`alias_pool`), `:141` (`for_texture_flags`), `:188` (`SetResidencyPriority`) | RT/DSV/FG em `HIGH`; UAV "elevado"; texturas streamadas em `NORMAL`; upload/readback em `LOW`. Alias pool em `HIGH` abaixo de 10 GiB. Doc `environment-variables.md:197,204`. |
| Consulta de memória | `crates/larp-gpu/src/host.rs:17849-17852`, `:17974-17977` (`QueryVideoMemoryInfo` LOCAL/NON_LOCAL); `host.rs:17882` (`adapter_memory`) | — |
| Memória da placa mapeável pela CPU | `host.rs:18103-18162` | Usa `D3D12_HEAP_TYPE_GPU_UPLOAD` quando o runtime oferece (ReBAR/SAM). |

**Leitura para a RX 6600:** o perfil Series S dá ao título orçamentos menores. A tabela do upstream recomenda Series S em 8 GB com confiança alta (`docs/recommended-settings.md:37`), e Series X em 8–12 GB dá "2 to 12 fps" (`recommend.rs:260`). **Ponto de verificação**: confirmar no `play.log` do usuário qual perfil foi usado nos testes de 7–8 FPS.

## 2. Streaming de texturas e modelos (pager, DirectStorage)

| Ponto | Onde | O que faz |
|---|---|---|
| Alocador de streaming | `crates/larp-gpu/src/pager.rs:1-80` (doc do módulo) | Substitui o pager do título. Uma arena de memória "write-watched" com buddy allocator para blocos de 64 KiB e páginas pequenas de 4 KiB. Mantém o contador `g_mem_stream_pool_used` do título e recusa o que não cabe no orçamento (`g_mem_stream_starved`). |
| Orçamento automático | `pager.rs:170-188` (`auto_stream_budget`), `:212-250` (`lower_budget`) | Abaixo de 10 GiB físicos: orçamento = min(budget do processo, VRAM física)/3, alinhado a 64 KiB. Os 10 orçamentos por categoria caem na mesma proporção. Só **reduz**. Teste: `pager.rs:1308-1310`. Para 8 GB, ≈2,7 GB. |
| Aviso de orçamento manual baixo | commit `1bbec0a4` (#4414), entre RC2 e RC4 | Avisa uma vez quando um `--stream-budget` manual deixa o streaming sem memória. |
| Nível de detalhe de textura | `cardmem.rs:208` (`ask_texture_drop`) | "Texture detail" pede níveis de mip mais grossos ao título. |
| DirectStorage (HLE) | `crates/larp-hle/src/modules/dstorage.rs:1` (módulo), `:556-575` (`memory_cap`), `:611` (`LARP_DSTORAGE_WORKERS`) | Workers de descompressão limitados pela RAM: **4 com ≤16 GiB** (16 GB físicos aparecem como 15). Prioridade `BELOW_NORMAL`. |
| Correções RC2→RC4 | `45a1509f` (retém `IDStorageFile` em leituras enfileiradas), `0f50bf7b` (para de guardar resultados decodificados antes do disco encher), `f9d8aeef` (preserva prioridade realtime) | Estabilidade. |

Itens pedidos que **não estão na base** (existem só em branches `agent/*` do upstream, não mescladas em `main` em 2026-12-11):
- `agent/dstorage-available-ram-20261208` (`09e19aca`): limita os workers pela RAM **disponível**, não pela instalada.
- `agent/dstorage-stats-reservoir-20261208` (`20c17f75`): reservatório que limita a memória das amostras de espera.
- `agent/stream-budget-6gb-cap-20261208` (`acae2aad`): limite para placas de 6 GiB (não afeta 8 GB).

## 3. Alocação e fragmentação

- **D3D12MA** (AMD D3D12 Memory Allocator), compilado de `crates/larp-gpu/d3d12ma/` por `crates/larp-gpu/build.rs` e usado em `src/texheap.rs`.
- Heaps próprios com free-list (`crates/larp-gpu/src/heaps.rs`; refatorado em `ef2136e5`). Arena de streaming com buddy allocator (`pager.rs`). Slabs de cópias (`ownedslab.rs`, `copyheaps.rs`).
- A granularidade de 256 KiB do driver AMD para buffers commitados é o principal desperdício conhecido em AMD, e já é tratada (`cardmem.rs:290-316`).
- Não encontrei, na base, uma devolução ativa de heaps vazios quando a memória passa do budget. O PR upstream #2712 ("reclaim idle VRAM/RAM pools under DXGI over-budget pressure") está **fechado sem merge**. O fork Trinity portou só a parte dos pools como opt-in (`4bbb60a`, `LARP_OVERBUDGET_RECLAIM=1`). Candidato a P1.

## 4. Pressão de RAM e paginação (16 GB)

- O "commit" do larp é RAM em uso **mais** VRAM em uso (`16d1e928`, `18b3472a`: as linhas de memória passaram a registrar o commit do processo e do sistema).
- Pausas por folga de commit: pipelines mantidos residentes pausam abaixo de 4 GiB de folga (`docs/environment-variables.md:139,150`). `LARP_KEEP_GRAPHICS_PIPELINES` só deve ser ligado com 64 GB (`:151`).
- Piso de RAM livre para cópias-sombra na placa: `LARP_HOST_RAM_FLOOR_MB=768` (`:163`). A branch `agent/host-ram-floor-auto-20261208` (`75d3ed4b`) escala esse piso, mas não está mesclada.
- Workers de PSO: com 16 GB o padrão é **4** (`crates/larp-gpu/src/pipeline/make.rs:2411-2426`, `memory_cap`), ~0,5 GB cada (`environment-variables.md:133`).
- **Risco para 16 GB**: com VRAM transbordando para a memória compartilhada (NON_LOCAL), a RAM do sistema também é consumida. A paginação de RAM (arquivo de paginação) se soma à paginação de VRAM via PCIe. O fork aura (`65180c8`) faz os workers extras esperarem quando o commit livre fica abaixo de 2 GiB. A ideia vale o estudo (P2).

## 5. Tradução e compilação de shaders

- Tradução GFX10 (ISA do console) → DXIL: `crates/larp-shader/` (lowering em `src/emit/lower.rs`). Registro de fontes para a chave de cache: `crates/larp-shader/src/lib.rs:68` (`sources()`).
- Wave size: `lower.rs:3030-3040`. Programas wave64 do console rodam em waves de 32 quando o código entre lanes fica dentro de metades de 32 lanes; caso contrário declaram `WaveSize(64)`. Em RDNA 2 os dois tamanhos existem; o host lê `WaveLaneCountMin/Max` e aceita o override `LARP_HOST_MAX_WAVE` (`crates/larp-gpu/src/host.rs:3213-3221`). O fork ChekWL relata que wave32 forçado **não ajudou** na RX 6000.
- Cache de traduções em disco, chaveado pelo conteúdo, pelo BLAKE3 das fontes do tradutor e pelas regras por hash: `crates/larp-gpu/src/shader_cache.rs:1-10`.
- Shaders de substituição (`shaders/replace/*.hlsl`), compilados na build por dxc (`apps/larp/build.rs`) com `-O3 -HV 2021 -Qstrip_reflect -Qstrip_debug` e perfis `*_6_6`. Há variantes para heap de 1.000.000 e de 2.097.152 descritores, e uma variante `-Od` para NVIDIA. Em runtime: `crates/larp-gpu/src/shader_replace.rs`, `LARP_SHADER_REPLACE` (`environment-variables.md:181`).
- Correções AMD na base (todas fazem parte da chave de cache): `LARP_NO_LIVE_QUADS` (padrão `all` em AMD; confirmado em RX 6600, `environment-variables.md:200`), `LARP_HEAP_FIRST_LANE` (`:202`), `LARP_COHERENT_VIEWS` (`:201`), `LARP_LOOP_EXIT` e `LARP_JOIN_EDGES` (menos VGPRs em AMD, `:198-199`), `LARP_DEFER_DISCARDS` (experimental RDNA 2, opt-in, `:183`).
- Não está na base: `agent/flat-uav-barrier-20261207` (`e60de8a5`), que adiciona fence de UAV em `s_barrier` para escritas `global_*` FLAT. É correção de corretude que muda a chave de cache (Cache: FULL).
- FP16 nativo (SM 6.2): PR upstream #759 **aberto**. O fork Trinity portou como opt-in (`a862c2f`, ~1.500 linhas) e liga por padrão no seu launcher 1.4.0. Em RDNA 2, FP16 empacotado (2×FP16 por ALU) pode ajudar em shaders limitados por ALU, mas a mudança é grande e afeta a chave de cache. P3, só com benchmark.

## 6. Pipeline D3D12, PSO e cache de pipelines

- Criação de PSO: `crates/larp-gpu/src/pipeline/make.rs`. Workers: `make.rs:2351-2389` (`worker_count`), com **limite de 8 em AMD** por crashes do compilador do driver (`amdxc64`, #208).
- Cache de blobs por adaptador, driver e PIX (**invariante do PR #376**): `crates/larp-gpu/src/pipeline/blobs.rs:3` (formato), `:267` e `:801` (`GetCachedBlob`). Teste obrigatório: `crates/larp-gpu/src/pipeline/blobs/tests.rs:252` (`legacy_windows_blobs_are_ignored_and_incomplete_identity_reuses_only_memory`). **Não mexer na chave de escopo.**
- Manifesto "warm" e pipelines desenhados (`drawn-pipelines.txt`), mantidos residentes por padrão (`environment-variables.md:150`).
- Correções RC2→RC4: `1243a7b0` (workers não compilam o mesmo shader novo duas vezes), `15e1720e` (sync de escritas do cache), `fa933920`/`ee28f114`/`b2469b0b` (manifesto warm), **`4f8d3968` (root signatures específicas para AMD: constantes primeiro e negação de estágios não usados)**.
- Hitch de primeiro uso: um pipeline que falta é criado na thread de draw ou desenhado com fallback (`LARP_QUAD_VARIANT_WAIT`, `environment-variables.md:139`). Com cache frio, os travamentos ao chegar em áreas novas são esperados. O protocolo de benchmark separa cache frio de cache aquecido.

## 7. Sincronização CPU–GPU (fences, barreiras)

- Fences: `crates/larp-gpu/src/fence.rs:179-202` (espera com `SetEventOnCompletion`), `:183` (`wait_null_event_with`).
- Barreiras: o layer usa **Enhanced Barriers** para as texturas do título (`crates/larp-gpu/src/barriers.rs`). `title_transition` fica em `barriers.rs:1088` e é usado pelo FSR para tirar e devolver recursos dos estados que o runtime exige (`fsr.rs:440-490`).
- Correção RC2→RC4: `86ae4598` (RT: valida `PERFORM_UPDATE` e acrescenta barreiras UAV de sobreposição dentro do batch).
- Branch `agent/flat-uav-barrier`: ver §5.
- Em AMD, barreiras desnecessárias drenam o pipeline da GPU. A branch `zeref/gpu-barriers-dedup-kept` (no fork e no upstream) deduplica barreiras. Não auditada a fundo. P3.

## 8. Threads e contenção

- Muitas estruturas globais com `Mutex`/`RwLock`, por exemplo `PLACED_TEXTURES` (`resource::texture_at`; opt-in `LARP_TEXTURE_AT_CACHE`, `environment-variables.md:210`, sem ganho consistente medido) e os locks do heap de descritores (`tools/descriptor_locks.rs`).
- O contexto FSR é usado sob um `Mutex` (`fsr.rs:181`). Custo baixo, uma chamada por frame.
- O tracing usa `larp_tracy::zone!`, sem custo quando o recurso `tracy` está desligado.
- Vários forks (Trinity, iceboerg00, zeref/*) trazem PRs de "lock-free"/"zero-alloc". **AGENTS.md (upstream) recusa micro-otimizações sem medição**, e o fork deve seguir a mesma regra.
- Com 6 núcleos/12 threads (Ryzen 5 5500) disputados por título, layer, 4 workers de PSO e 4 de DirectStorage, a contenção de CPU é suspeita principal nas "regiões movimentadas" (muitos NPCs e veículos, portanto mais draws). **Hipótese, a medir** com `LARP_CARD_TIMES`, `tools/frame-report` e Tracy.

## 9. LOD e distância de renderização

- O título tem a sua própria escala de LOD. O larp a "segura" contra mudanças ao vivo do título (`crates/larp-hle/src/settings.rs:921` `lod_hold`; corrigido em `68ea643b`).
- Não há LOD dinâmico na base. O fork aura tem `LARP_DYN_LOD` (`cbdfc09`), que reduz a distância de detalhe pelo frame mediano, com mínimo de 0,5. Pode atacar diretamente o custo de CPU em áreas cheias. P2 experimental.

## 10. FSR / XeSS / DLSS — por que upscaling derruba para 7–8 FPS

Caminho do código:
- O título chama FidelityFX por 4 imports de `amd_fidelityfx_loader_xbox.dll`. O larp troca os quatro (`crates/larp-gpu/src/dlss.rs:1-45`). **O título só escolhe o caminho FidelityFX no Series S**; o larp desvia essa escolha (`dlss.rs:13-15`).
- Upscaler padrão: DLSS se houver, senão FSR se houver `fsr\amd_fidelityfx_loader_dx12.dll` (`environment-variables.md:77,97`), senão o do título (TAA2).
- Resolução interna: `dlss.rs:321-328` (`render_size`), escala padrão **0,5 ("performance")** (`dlss.rs:101` `ASKED_SCALE = 0x3F00_0000`; `environment-variables.md:78`), arredondada à grade de 16 px (`dlss.rs:120`).
- Dispatch FSR: `crates/larp-gpu/src/fsr.rs:418-500`. Transições de estado de/para os estados do título em volta do dispatch (`:440-490`) e `state.after_foreign(list)` (`:493`), que obriga a reatar root signature e heaps depois do runtime. **Não há cópia extra de recurso no caminho**: `dlss.rs:1537-1570` passa os recursos host diretamente. Entradas aliasadas podem gerar cópia via `crate::texture::alias`.
- Versão do FSR: o runtime escolhe a **mais nova** (`fsr.rs:8-9`, `:166-170`). `LARP_FSR_VERSION` sobrescreve (`fsr.rs:278-296`), mas não está em `docs/environment-variables.md`.

Hipóteses (em ordem de prioridade para testar):

| # | Hipótese | Evidência | Como confirmar |
|---|---|---|---|
| H1 | VRAM transborda com upscaling (saída maior + recursos do FSR em resolução de saída) e o WDDM move o alias pool ou alvos para a RAM, o que significa ler via PCIe 3.0 x8. | `environment-variables.md:204` (#4650: 25,9 → 7,7 FPS, espera de GPU de 98 ms, 8 GB); `recommend.rs:260` (Series X 4K em 8–12 GB: 2–12 FPS); `cardmem.rs:5-9` (frames de segundos quando o budget estoura). | `play.log`: linhas de memória (uso vs budget, NON_LOCAL), `LARP_CARD_TIMES`. Repetir com `--console series-s`, saída 1080p e `card_budget` mais baixo. |
| H2 | FSR 4 (upscaler ML pensado para RDNA 4) escolhido numa RX 6600. | `fsr.rs:166-170`; `docs/rx6600.md` do fork ChekWL ("Without it, larp picks FSR 4.x"). | `play.log`: versão do FSR. Repetir com `LARP_FSR_VERSION=3.1`. |
| H3 | Combinação errada: upscaler ligado com saída 1440p/4K e escala "quality"/"native", que dá resolução interna maior do que os 720p "sem upscaling". | `dlss.rs:321-328`; tabela de escalas em `environment-variables.md:78`. | Registrar saída e escala exatas em cada teste. |
| H4 | Frame generation ligada junto (custo adicional, pacing). | `docs/recommended-settings.md:37` (8 GB: "2 reports of a lower base rate with it"). | Testar FG off/on separadamente. |

**XeSS**: a base não tem XeSS como upscaler. O fork aura acrescenta XeSS FG (`xefg.rs`, `121aaad`), que depende de DLL da Intel.

**Nitidez baixa**: `LARP_SHARPENING` é `off` por padrão (`environment-variables.md:79`). O FSR recebe `sharpness` de `crate::sharpen::strength()` (`fsr.rs:465-467`). Com a escala padrão "performance" (0,5) a 1080p, a resolução interna é 960×540 (arredondada à grade de 16), o que explica parte da falta de nitidez. Ligar o sharpening do RCAS é barato.

## 11. Frame pacing, latência e frame generation

- Pacing pelo cap do título: `crates/larp-gpu/src/frame.rs:67` (`paced`). Correções em `8a3e1714` e `f93e8f74`.
- Swap chain `FLIP_DISCARD` (`host.rs:17611`), tearing quando suportado (`host.rs:14685-14690`, `:17548-17556`).
- Anti-Lag 2: `LARP_ANTILAG2` (`environment-variables.md:174`), desligado durante FG.
- Frame generation: FSR FG (`fsrfg.rs`), DLSS-G (`dlssfg.rs`), MVFG próprio em qualquer placa (`mvfg.rs:1-12`). Ritmo pelo primeiro frame gerado (`LARP_FG_PACE_MADE`, `environment-variables.md:88`). Com base abaixo de ~30 FPS, a FG aumenta a latência e o custo de GPU e VRAM. A tabela do upstream não recomenda FG em 8 GB.

## 12. Ray tracing e alternativas

- `crates/larp-gpu/src/rt.rs`, `bvh.rs`. Opções do título: `rt_directional_shadows`, `rt_local_shadows`, `rt_lod_light_shadows`, `rt_dynamic_shadows` (`crates/larp-game/src/settings.rs:797-805`) e `global_illumination_quality` (`:752`).
- Segundo o fork ChekWL, a iluminação **exige** ray queries: desligar o RT inteiro deixa a imagem preta. Os toggles por recurso (sombras RT) são o caminho viável. O fork Trinity mediu numa RX 6650 XT: 34,2 FPS (p99 31,6 ms) com RT off contra 30,8 FPS (p99 35,9 ms) com RT on (`354ae05`, número do fork, não deste).

## 13. Gargalos RDNA 2 (RX 6600)

Ver [RDNA2_OPTIMIZATION.md](RDNA2_OPTIMIZATION.md). Resumo: 32 MB de Infinity Cache cobre bem alvos de 1080p, mas pouco de 1440p/4K, e a banda da GDDR6 de 128 bits é baixa. Em PCIe 3.0 x8, qualquer transbordo de VRAM sai caro. Os descriptor heaps são grandes (1.000.000 de views portáveis, `crates/larp-gpu/src/descriptor/host.rs:276`). Escalarizar o índice de heap (`HEAP_FIRST_LANE`) é necessário por um bug do driver.

## 14. Sobrecarga de diagnóstico, overlay e log

- `LARP_CARD_TIMES` (timestamps de GPU por zona, `crates/larp-gpu/src/cardzones.rs:3,66,123`) tem custo próprio, documentado em `3ae8a839` (#4183). Desligar para medir FPS e ligar só em rodadas de diagnóstico.
- `LARP_D3D12_DRED`: marca cada draw. O fork ChekWL relata de 4.000 a 11.000 marcadores por frame. **Nunca medir desempenho com DRED ligado.**
- Build `diagnostics` (perfil `diag`): mais checagens. Medir só com `--release`.
- `LARP_LOG` em nível alto custa CPU. Overlay F9: o fork Trinity trocou a varredura do working set por `private_bytes` (`4e0cbe9`). Verificar se a base ainda faz a varredura antes de importar.

## 15. Driver AMD

- Driver na máquina da Missão 1: 32.0.21045.29003 (2026-11-16).
- Notas de release da AMD consultadas: 26.10.1, 26.11.2 e 26.12.1 (fontes abaixo). Nenhuma traz correção D3D12 específica para este caso. A 26.11.2 corrige escrita excessiva em disco ocioso em RX 5000/6000 no Windows 10; a 26.12.1 cobre Polaris/Vega.
  - https://www.amd.com/en/resources/support-articles/release-notes/RN-RAD-WIN-26-12-1-POLARIS-VEGA.html
  - https://www.amd.com/en/resources/support-articles/release-notes/RN-RAD-WIN-26-11-2.html
  - https://www.amd.com/en/resources/support-articles/release-notes/RN-RAD-WIN-26-10-1.html
- Os problemas de driver conhecidos pelo upstream são: crashes do `amdxc64` sob compilação paralela (#208, limite de 8 workers), page faults no heap de views (`HEAP_FIRST_LANE`, #151/#636), device removal com quads vivos (#353/#430) e o shader de vidro `cad3ecfdcdcf2a7d` pulado em AMD (`environment-variables.md:131`).

## 16. Histórico RC2 → RC4

`git log v1.3.1-amd-rc.2..v1.3.1-amd-rc.4`: 307 commits (incluindo merges), 145 arquivos, +15.406/−1.178. Relevantes para AMD e memória:

| Commit | Assunto |
|---|---|
| `4f8d3968` | perf(gpu): root signatures AMD (constantes primeiro, estágios não usados negados) (#5401) |
| `c64d77b3` | placa NVIDIA que o DXVK reporta com vendor id AMD não é tratada como AMD |
| `89776198` | alias pool do título recebe o máximo de páginas que a contagem comporta (#4585) |
| `1bbec0a4` | aviso quando um orçamento de streaming manual deixa o streaming sem memória (#4414) |
| `fcacd683` | docs: deixa de recomendar `stream_budget` baixo para 6 GB |
| `8f49177b` | amostra a folga de commit em conclusões guardadas de pipeline (#4499) |
| `da95d17e` | libera snapshot obsoleto de span de heap (#4726) |
| `549b0dfc` | cache de spans publicados de `heap_buffers` |
| `0605797f` | mips: deduplica a retirada de buffers de upload |
| `1243a7b0` | workers de pipeline não compilam o mesmo shader duas vezes (#4434) |
| `86ae4598` | RT: barreiras UAV dentro do batch (#5464) |
| `45a1509f`, `0f50bf7b`, `f9d8aeef`, `be926498` | estabilidade do DirectStorage |
| `9334f419`, `27deb6d0`, `14f5212c` | só Wine/Proton |

Branches `agent/*` do upstream que tocam memória, streaming ou barreiras (nenhuma em `main` nem na RC4 em 2026-12-11): `dstorage-available-ram`, `dstorage-stats-reservoir`, `flat-uav-barrier`, `host-ram-floor-auto`, `memory-capped-preload-presets`, `residency-low-vram-default` (liga prioridades só com ≥7 GiB, portanto **não muda nada para a RX 6600 de 8 GB**), `stream-budget-6gb-cap`, `spare-state-pool-cap`, `streamed-inline-chunks`, `uma-shared-memory-budget`, `mips-kept-queue`, `memory-hotpath`, `session-memory-hotpath`, `memory-pressure-sampler` (ferramenta de medição, útil para o protocolo).

## 17. Código sensível

Busca por palavras-chave (`decrypt`, `aes`, `drm`, `denuvo`, `xvd`, `cik`) em `crates/` e `apps/` na base: nenhuma rotina de descriptografia ou de contorno de proteção encontrada. As ocorrências de "XCRD" são o nome da API DirectStorage do console. Não houve análise além dessa busca. O layer faz *hooks* e patches de memória do executável do título em tempo de execução (por exemplo, o orçamento em `pager.rs:212-250`, os hooks em `apps/larp/src/hooks.rs`). É compatibilidade, não contorno de proteção, mas o fork não deve estender essa área para nada além de compatibilidade e desempenho.
