# Notas de otimização RDNA 2 (RX 6600)

Referência de hardware e de onde cada característica toca o código da base `v1.3.1-amd-rc.4`. As especificações vêm das páginas de produto da AMD. Os efeitos são **hipóteses de trabalho** até serem medidos ([BENCHMARKS.md](BENCHMARKS.md)).

## Hardware

| Item | RX 6600 | Implicação |
|---|---|---|
| Arquitetura | RDNA 2 (Navi 23), 28 CUs / 14 WGPs | — |
| VRAM | 8 GB GDDR6, barramento de 128 bits | banda baixa; transbordo de VRAM é o cenário mais caro |
| Infinity Cache | 32 MB | cobre bem alvos de 1080p e mal 1440p/4K. Saída alta derruba a taxa de acerto e passa a depender da banda da GDDR6 |
| PCIe | 4.0 **x8** | em CPU/placa-mãe PCIe 3.0 (o **Ryzen 5 5500** é PCIe 3.0) fica em ~7,9 GB/s por sentido; uploads e memória NON_LOCAL ficam caros |
| Wave | nativo wave32, suporta wave64 | o tradutor escolhe por shader (`crates/larp-shader/src/emit/lower.rs:3030-3040`); override `LARP_HOST_MAX_WAVE` (`crates/larp-gpu/src/host.rs:3213-3221`) |
| LDS | 64 KB por WGP (modo WGP) | o tradutor põe barreiras de grupo para LDS quando divide uma wave64 do console em duas wave32 (`lower.rs`, `split_lds`) |
| Ray tracing | Ray Accelerators de 1ª geração | RT é caro; a iluminação do título depende de ray queries |
| FP16 | packed math (2×FP16) | PR upstream #759 (aberto); ver ROADMAP P3.1 |

## Onde o código já trata RDNA 2 / AMD

| Tema | Onde | Comentário |
|---|---|---|
| Granularidade de 256 KiB por buffer commitado | `crates/larp-gpu/src/cardmem.rs:290-316` | cópias empacotadas em placas AMD com <10 GB (RX 6600 XT: ~430 MB a menos, `docs/environment-variables.md:187`) |
| Residência WDDM | `crates/larp-gpu/src/residency.rs` | alias pool em `HIGH` abaixo de 10 GiB (#4650) |
| Orçamento de streaming | `crates/larp-gpu/src/pager.rs:170-188` | 1/3 da VRAM abaixo de 10 GiB |
| Índice de heap uniforme | `LARP_HEAP_FIRST_LANE` (`docs/environment-variables.md:202`) | bug de driver RDNA 2/3/4 (page fault no heap de views) |
| Quads vivos após discard | `LARP_NO_LIVE_QUADS` (`:200`) | device removal em AMD, confirmado em RX 6600 |
| Coerência L0 entre CUs de um WGP | `LARP_COHERENT_VIEWS` (`:201`) | `globallycoherent` em compute com `s_barrier` |
| Pressão de VGPR | `LARP_LOOP_EXIT`, `LARP_JOIN_EDGES` (`:198-199`) | medido em RX 7900 XT, não em RDNA 2 |
| Compilador do driver | `crates/larp-gpu/src/pipeline/make.rs:2351-2389` | no máximo 8 workers em AMD (#208); com 16 GB o padrão já é 4 |
| Root signatures AMD | commit `4f8d3968` (#5401), `crates/larp-gpu/src/pipeline/host.rs` | constantes primeiro, estágios não usados negados |
| Shader de vidro | `LARP_AMD_GLASS_PREPASS` (`:131`) | pulado em AMD para evitar crash do `amdxc64` |
| ReBAR/SAM | `host.rs:18103-18162` (`D3D12_HEAP_TYPE_GPU_UPLOAD`) | com ReBAR ativo, o layer usa VRAM mapeável pela CPU. Verificar se o ReBAR está ligado na BIOS (o Ryzen 5 5500 + chipset suporta SAM) |
| Descriptor heaps | `crates/larp-gpu/src/descriptor/host.rs:276` (`PORTABLE_VIEWS = 1_000_000`) | os shaders de substituição têm variantes para 1.000.000 e 2.097.152 (`apps/larp/build.rs`) |

## Recomendações de investigação (sem mudar código)

1. **Saída ≤ 1080p** e perfil **Series S**: mantém os alvos dentro do Infinity Cache e a VRAM abaixo do budget.
2. **FSR 3.1** (`LARP_FSR_VERSION=3.1`) até provar que outra versão compensa em RDNA 2.
3. **Sharpening do FSR** (`LARP_SHARPENING=0.2–0.4`) para a nitidez. Custo baixo.
4. Verificar **ReBAR/SAM** e **PCIe** no GPU-Z e registrar no benchmark.
5. **Sem frame generation** enquanto a base estiver abaixo de ~40 FPS.
6. Medir as sombras RT individualmente (`rt_directional_shadows`, `rt_local_shadows`, `rt_lod_light_shadows`, `rt_dynamic_shadows`).

## O que não fazer

- Não forçar wave32 globalmente (o fork ChekWL relata que não ajudou; muda a chave de cache).
- Não aumentar `stream_budget` acima do automático em 8 GB (`docs/recommended-settings.md:55`: termina em despejo e colapso de FPS).
- Não subir `LARP_PRELOAD_THREADS` acima de 8 em AMD (crashes do `amdxc64`, #208).
- Não usar OptiScaler junto com o FSR do larp (`docs/recommended-settings.md:56`).
