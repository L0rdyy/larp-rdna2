# Arquitetura (visão do fork RDNA2)

Complementa o [`docs/architecture.md`](../architecture.md) do upstream (mapa de crates), com o foco no que importa para desempenho numa RX 6600. Referências na tag `v1.3.1-amd-rc.4`.

## Fluxo de um frame

```text
título (executável do jogo, carregado por larp-loader)
  │  chamadas de API do console (HLE: larp-hle)
  ├─► DirectStorage (larp-hle/src/modules/dstorage.rs) ──► arena de streaming (larp-gpu/src/pager.rs)
  ├─► memória (xmem) ─────────────────────────────────────► regiões write-watched (larp-gpu/src/watch.rs, regions.rs)
  └─► API gráfica do console ─► larp-gpu
        ├─ recursos e cópias-sombra (resource.rs, shadow.rs, pieces.rs, mips.rs, texheap.rs ← D3D12MA)
        ├─ descritores (descriptor.rs, descriptor/host.rs; 1.000.000 views portáveis)
        ├─ gravação de draws/dispatches (draw.rs, list.rs, passrec.rs, barriers.rs ← Enhanced Barriers)
        ├─ pipelines (pipeline/make.rs workers; pipeline/blobs.rs cache por adaptador/driver)
        │     └─ shaders: larp-shader (GFX10 → DXIL) + cache em disco (shader_cache.rs) + substituições (shader_replace.rs)
        ├─ upscaler: dlss.rs (detour do FidelityFX do título) → fsr.rs/ffx.rs (runtime AMD) | DLSS (NGX)
        ├─ frame generation: fsrfg.rs | dlssfg.rs | mvfg.rs
        ├─ filas e fences (queue.rs, queues.rs, fence.rs)
        └─ apresentação e pacing (host.rs swap chain FLIP_DISCARD; frame.rs; reflex.rs; antilag.rs)
memória da placa: cardmem.rs (budget/meta), hostmem.rs (contas), residency.rs (prioridades WDDM)
```

## Onde cada sintoma provavelmente nasce (hipóteses)

| Sintoma | Subsistemas suspeitos | Primeira medição |
|---|---|---|
| 21–29 FPS estáveis a 720p | CPU: gravação de draws (`draw.rs`, `list.rs`), cópias-sombra (`shadow.rs`), threads do título | Tracy / `tools/frame-report`; GPU busy ≪ frametime |
| 7–8 FPS com upscaling | VRAM (`cardmem.rs`, `residency.rs`), versão do FSR (`fsr.rs:166-170`) | linhas de memória e versão do FSR no `play.log` |
| Quedas em áreas movimentadas | CPU (mais draws), streaming (`pager.rs`, DirectStorage) | cenário C vs B |
| Travamentos com muitos NPCs/veículos/efeitos | PSO não compilado (cache frio), streaming, despejo de VRAM | cenário A/C com cache frio vs aquecido; travamentos >100 ms |
| Baixa nitidez | resolução interna (`dlss.rs:321-328`, escala padrão 0,5), sharpening desligado | comparar escalas e `LARP_SHARPENING` |

## Invariantes do upstream que o fork mantém

- Escopo de blobs do PR #376 (`crates/larp-gpu/src/pipeline/blobs.rs`, teste `blobs/tests.rs:252`).
- Workarounds só para AMD atrás de `is_amd()` (`crates/larp-gpu/src/host.rs:17890`); só para Wine atrás de `on_wine()` (`host.rs:14338`).
- Módulo novo em `crates/larp-shader/src/` registrado em `larp_shader::sources()` (`crates/larp-shader/src/lib.rs:68`).
