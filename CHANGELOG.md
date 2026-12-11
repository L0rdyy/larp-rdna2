# CHANGELOG — Larp RDNA2 Edition

Mudanças deste fork em relação à base upstream. Formato inspirado em [Keep a Changelog](https://keepachangelog.com/). As mudanças do upstream estão nas release notes do próprio upstream.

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
- A build release da base não foi possível nesta máquina (sem MSVC/Windows SDK/dxc). Ver `docs/rdna2/BUILD_GUIDE.md`.
