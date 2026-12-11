# Notas de otimização RDNA 2 (RX 6600)

Referência de hardware e do ponto onde cada característica toca o código da base `v1.3.1-amd-rc.4`. As especificações vêm da [página da RX 6600 na AMD](https://www.amd.com/en/products/graphics/desktops/radeon/6000-series/amd-radeon-rx-6600.html). Os efeitos são **hipóteses** até serem medidos ([BENCHMARKS.md](BENCHMARKS.md)).
Revisão 2 (2026-12-11): ajustado conforme a revisão do Codex no PR #1.

## Hardware

| Item | RX 6600 | Implicação (hipótese) |
|---|---|---|
| Arquitetura | RDNA 2 (Navi 23), 28 CUs | — |
| VRAM | 8 GB GDDR6, barramento de 128 bits | banda limitada; passar do budget tende a sair caro |
| Infinity Cache | 32 MB | alvos menores tendem a caber melhor, mas o tamanho do cache **sozinho não demonstra** a taxa de acerto nem garante que 1080p caiba no budget. Só medição (por exemplo, Radeon GPU Profiler) responde |
| PCIe | 4.0 x8 | numa plataforma PCIe 3.0 (o Ryzen 5 5500 é PCIe 3.0), ~7,9 GB/s por sentido |
| Wave | wave32 e wave64 | o host informa wave máximo 64. A divisão wave64 → 2×wave32 do tradutor só acontece com `host_uses_wave32()` (`crates/larp-shader/src/emit/lower.rs:2680-2690`, ramos em `:3042-3057` e `:3122-3139`), isto é, com host de 32 lanes ou `LARP_HOST_MAX_WAVE=32` (`crates/larp-gpu/src/host.rs:3213-3221`). **Na RX 6600, por padrão, os programas wave64 do console continuam wave64** |
| LDS | 64 KB por WGP | as barreiras de grupo para LDS dividida (`split_lds`) só aparecem no ramo wave32 acima |
| Ray tracing | Ray Accelerators de 1ª geração | — |
| FP16 | packed math | PR upstream #759 (aberto) |

## Onde o código já trata AMD / RDNA 2

| Tema | Onde | Comentário |
|---|---|---|
| Granularidade de 256 KiB por buffer commitado | `crates/larp-gpu/src/cardmem.rs:284-316` | RX 6600 XT: ~430 MB a menos (`docs/environment-variables.md:187`) |
| Residência WDDM | `crates/larp-gpu/src/residency.rs:99`, `:108-128` | padrões gerais sob suas condições; alias pool em `HIGH` abaixo de 10 GiB |
| Orçamento de streaming | `crates/larp-gpu/src/pager.rs:168-188` | 1/3 do menor valor entre o budget do processo e a memória física, alinhado para baixo a 64 KiB; só reduz |
| Índice de heap uniforme | `LARP_HEAP_FIRST_LANE` (`docs/environment-variables.md:202`) | bug de driver RDNA 2/3/4 |
| Quads vivos após discard | `LARP_NO_LIVE_QUADS` (`:200`) | confirmado em RX 6600 |
| Coerência L0 | `LARP_COHERENT_VIEWS` (`:201`) | — |
| VGPRs | `LARP_LOOP_EXIT`, `LARP_JOIN_EDGES` (`:198-199`) | medidos em RX 7900 XT, não em RDNA 2 |
| Compilador do driver | `crates/larp-gpu/src/pipeline/make.rs:2351-2389` | **padrão** AMD com teto de 8 workers (#208); `LARP_PRELOAD_THREADS` sobrescreve; com 16 GB o padrão é 4 |
| Root signatures AMD | `4f8d3968` (#5401) | — |
| Shader de vidro | `LARP_AMD_GLASS_PREPASS` (`:131`) | pulado em AMD |
| ReBAR/SAM | `host.rs:18103-18162` | `GPU_UPLOAD` só é usado quando o runtime anuncia suporte (`host.rs:18119-18132`). Ter o ReBAR ligado na BIOS é condição necessária, mas não suficiente. Conferir a linha `card memory the CPU maps` no `play.log` |
| Descriptor heaps | `crates/larp-gpu/src/descriptor/host.rs:276` | 1.000.000 de views portáveis; os shaders de substituição têm variantes de 1.000.000 e 2.097.152 |

## Investigação recomendada (sem mudar código)

1. Saída ≤ 1080p e perfil Series S como **ensaio** (P0.3), um fator por vez.
2. FSR automático vs `LARP_FSR_VERSION=3.1`, validados por `runs=` no `play.log` (P0.2). O FSR 4.1.2 tem suporte oficial nas RX 6000 ([GPUOpen](https://gpuopen.com/learn/amd-fsr-sdk-2-4-rx-6000-ryzen-apus/)); a questão é o custo nesta placa.
3. `upscaler_sharpening` 0,2–0,4 para a nitidez.
4. Registrar ReBAR/SAM, PCIe e a linha `card memory the CPU maps`.
5. Frame generation só depois de a base estar estável (a tabela do upstream não a propõe para 8 GB).
6. Medir os toggles de sombras RT individualmente.

## O que não fazer

- Forçar wave32 globalmente: o fork ChekWL relata que não ajudou, e muda a chave de cache.
- Aumentar `stream_budget` acima do automático em 8 GB (`docs/recommended-settings.md:55`).
- Subir `LARP_PRELOAD_THREADS` acima de 8 em AMD (#208).
- OptiScaler junto com o larp: a referência do upstream (`docs/recommended-settings.md:56`) cita crashes por device removal logo após carregar em Radeon e flicker preto quando o OptiScaler roda junto com a **geração de quadros** do próprio larp.
