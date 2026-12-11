# CHANGELOG — Larp RDNA2 Edition

Mudanças deste fork em relação à base upstream. Formato inspirado em [Keep a Changelog](https://keepachangelog.com/). As mudanças do upstream estão nas release notes do próprio upstream.

## [Não lançado] — Missão 1b e revisão 2 do PR #1 (2026-12-11)

### Build e testes (nenhum código alterado)
- Instalados com autorização, em P: e a partir de fontes oficiais da Microsoft com assinatura e hash conferidos: VS 2022 Build Tools (MSVC 14.44.35207), Windows SDK 10.0.26100.9457 (dxc 1.9.2602.17) e o dxc 1.10.2611 do GitHub, como alternativa não usada. Cerca de 582 MB ficaram inevitavelmente no C:. PATH e variáveis globais não foram alterados.
- `cargo build --release --locked -p larp` da tag base sem alterações: exit 0, 161 s, um aviso informativo do linker. `larp.exe` SHA-256 `0d6f00101b8894d278f3053086c03633c3acb26ab3324b5d0e95881f41543e0a`.
- `cargo test --workspace --locked --no-fail-fast`: 1.547 aprovados, 1 falhou (`larp-shader` `med3_bit2_matches_baseline...`, teste de GPU do caminho NVIDIA-only executado na RX 6600), 58 ignorados. Registrado, sem correção. O binário não foi executado.

### Alterado (revisão 2, pontos P0–P4 da revisão do PR #1)
- `TECHNICAL_AUDIT.md`: a escolha de FSR passa a ser validada por `runs=` (`fsr.rs:324-346`), sem guarda geral para RDNA 1/2. A pressão de memória fica separada do custo de upscaling, com o contexto do #4650. O teto de CPU passa a ser hipótese. Distinção entre as métricas de commit (`16d1e928` × `18b3472a`). Referências de linha corrigidas (`dlss.rs:124-127`, 960×544, `cardmem.rs:263-282`, `lower.rs:3042-3057,3122-3139`, `heaps.rs:292-306`). Fórmula exata do `pager`. Resultados de RT tratados como específicos de cada fork.
- `ROADMAP.md`: P0 refeito (build concluída, `runs=`, um fator por vez, atribuição do teto). P1.2 condicionado ao P0. P1.3 exige evidência por versão e placa. P1.4 dividido: o fence de UAV vai para P3 e o limiar de residência para P4. O LOD dinâmico vai para P3.
- `BENCHMARKS.md`: identidade da build (SHA do fonte e hash do exe, não `--version`), versão e comando fixos do PresentMon, swap chain, janela útil, fórmulas de 1%/0,1% low, frames do aplicativo × gerados, `MsGPUBusy` ≠ espera de GPU, cache de PSO, mesmo save, rodadas inválidas, marcador alternativo para o cenário A, `tools/measure/ANALYZE.md`.
- `profiles/rx6600-8gb.example.ini`: `upscaler_sharpening`. Console e orçamentos movidos para `menu_style.ini`, F10 ou CLI, com aviso de reiniciar.
- `BUILD_GUIDE.md`: versões, hashes, ocupação no C:, Developer PowerShell e vcvars, `DXC`, `LARP_SHADER_REPLACE` para a build fora da worktree, resultados. Jobs do DXC (padrão 4, até 16) e contagem do lockfile (98 pacotes no total, 87 do registro).
- `FORK_COMPARISON.md`: método (`--no-merges`, grafo local para o aura), SHAs das pontas e do `upstream/main` com hora de coleta, GPL-3.0 (API) × GPL-3.0-or-later (`Cargo.toml`).
- `RDNA2_OPTIMIZATION.md`: Infinity Cache sem promessa de taxa de acerto, wave split condicionado a `host_uses_wave32()`, condição do GPU_UPLOAD, OptiScaler × geração de quadros.
- `README.md`/`AGENTS.md`: data da alteração na nota do topo.
- `HANDOFF.md`: ferramentas, estado da build e próximos passos.

## [Não lançado] — Missão 1 (2026-12-11)

### Base
- Fixada em `v1.3.1-amd-rc.4` (`2554c234e05ef6e748407c03727e47ebd8eebe6f`). Branch `develop` criada a partir dela.
- Branches experimentais vazias: `exp/streaming-budget`, `exp/upscaler-path`, `exp/pso-cache`, `exp/cpu-draw-submission`.

### Adicionado (só documentação; nenhum código alterado)
- `README-RDNA2.md` e link no topo do `README.md`.
- `AGENTS-RDNA2.md` (governança) e uma nota no topo do `AGENTS.md`.
- `HANDOFF.md`, `ROADMAP.md`, `CHANGELOG.md`.
- `docs/rdna2/`: `TECHNICAL_AUDIT.md`, `FORK_COMPARISON.md`, `ARCHITECTURE.md`, `RDNA2_OPTIMIZATION.md`, `BENCHMARKS.md`, `BUILD_GUIDE.md`.
- `profiles/rx6600-8gb.example.ini`: perfil experimental **proposto**, não lido pelo programa.

### Conhecido
- A build release da base não foi possível nesta máquina (sem MSVC/Windows SDK/dxc). Resolvido na Missão 1b (acima).
