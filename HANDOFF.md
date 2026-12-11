# HANDOFF — Larp RDNA2 Edition

Documento de passagem de trabalho. Quem pegar este fork em outra máquina deve conseguir continuar só com este arquivo.

Última atualização: 2026-12-11 (Missão 1).

## 1. Base fixada

| Item | Valor |
|---|---|
| Upstream | `https://github.com/larpcity/larp` (GPL-3.0-or-later) |
| Espelho upstream | `git.larpcity.xyz/larpcity/larp` (mesmo SHA para a tag base; o `main` do espelho estava alguns commits atrás do GitHub em 2026-12-11) |
| Fork | `https://github.com/L0rdyy/larp-rdna2` |
| **Tag base** | **`v1.3.1-amd-rc.4`** |
| **SHA base** | **`2554c234e05ef6e748407c03727e47ebd8eebe6f`** |
| Data da tag | pré-release "Windows AMD [Test]" publicada em 2026-12-10 |
| É a versão AMD mais recente? | Sim, em 2026-12-11: `gh release list` e `git ls-remote --tags upstream` não mostram tag AMD mais nova. `upstream/release/amd-v1.3.1` aponta para o mesmo SHA. |

## 2. Branches do fork

| Branch | Origem | Estado | Uso |
|---|---|---|---|
| `main` | espelho do `main` upstream | não mexer além de sincronizar com o upstream | — |
| `develop` | `2554c234` (tag base) | criada na Missão 1 | integração do fork |
| `docs/missao-1-auditoria` | `develop` | PR para `develop` | esta documentação |
| `exp/streaming-budget` | `2554c234` | vazia (= base) | orçamento de streaming e VRAM para 8 GB (ROADMAP P1) |
| `exp/upscaler-path` | `2554c234` | vazia (= base) | caminho FSR em RDNA 2 (ROADMAP P0/P1) |
| `exp/pso-cache` | `2554c234` | vazia (= base) | workers/compilação de PSO com 16 GB de RAM (ROADMAP P2) |
| `exp/cpu-draw-submission` | `2554c234` | vazia (= base) | custo de CPU por draw (ROADMAP P2) |

Regra: nenhuma `exp/*` entra em `develop` sem benchmark na RX 6600 (protocolo em [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md)) e revisão (ver [AGENTS-RDNA2.md](AGENTS-RDNA2.md)).

## 3. Ferramentas (inventário em 2026-12-11)

Máquina usada na Missão 1: Windows 11 Home build 26300, **AMD Ryzen 5 5500**, **AMD Radeon RX 6600** (driver 32.0.21045.29003, data 2026-11-16), 15,9 GB de RAM visíveis. Essa configuração bate com o hardware-alvo (RX 6600 8 GB, 16 GB RAM). Se a máquina de testes for outra, confirme a CPU dela antes de comparar números.

| Ferramenta | Exigido pelo projeto | Situação na máquina da Missão 1 |
|---|---|---|
| rustc/cargo | `rust-toolchain.toml`: canal **1.98.1**, alvo `x86_64-pc-windows-msvc`, componentes `rustfmt`, `clippy`, perfil `minimal` | **Instalado localmente** em `P:\larp-tools` (rustup 1.98.1, LLVM 22.1.8), sem alterar PATH ou variáveis do sistema. Ver [docs/rdna2/BUILD_GUIDE.md](docs/rdna2/BUILD_GUIDE.md). |
| MSVC (`link.exe`, `cl.exe`, `delayimp.lib`) | obrigatório: alvo msvc, `cc` compila D3D12MA e mimalloc; `apps/larp/build.rs` liga com `delayimp.lib` | **Ausente.** Bloqueio da build. |
| Windows SDK 10 (bibliotecas de importação, cabeçalhos D3D12) | obrigatório | **Ausente** (`C:\Program Files (x86)\Windows Kits\10` não existe). |
| dxc | obrigatório: `apps/larp/build.rs` compila `shaders/replace/*.hlsl` (procura `DXC`, depois o Windows Kits, depois o PATH) | **Ausente.** |
| fxc | não usado na build | ausente (irrelevante) |
| Python 3 | só para `tools/measure`, `tools/frame-report`, `tools/queue-report` | **Ausente** (só o alias da Microsoft Store). |
| git, gh | — | presentes (`gh` autenticado como L0rdyy) |
| PresentMon / OCAT | protocolo de benchmark | não verificados/instalados |

Espaço: C: ~9 GB livres. **Tudo vai para P:** (`P:\larp-tools`, `P:\larp-build`, `P:\larp-refs`).

## 4. Bloqueios

1. **Build release bloqueada**: falta MSVC Build Tools + Windows SDK + dxc. O erro exato e o plano estão em [docs/rdna2/BUILD_GUIDE.md](docs/rdna2/BUILD_GUIDE.md). Instalar o Visual Studio Build Tools e o Windows SDK é uma instalação global (precisa de autorização). O instalador do VS aceita `--installPath` em P:, mas parte do SDK e do cache do instalador vai para C:.
2. Nenhuma medição de desempenho foi feita. Não havia jogo nem binário compilado, e é proibido rodar binários pré-compilados da comunidade.

## 5. Onde está cada coisa

- Auditoria técnica com arquivo:linha: [docs/rdna2/TECHNICAL_AUDIT.md](docs/rdna2/TECHNICAL_AUDIT.md)
- Comparação de forks: [docs/rdna2/FORK_COMPARISON.md](docs/rdna2/FORK_COMPARISON.md)
- Roadmap P0–P4: [ROADMAP.md](ROADMAP.md)
- Protocolo de benchmark: [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md)
- Notas RDNA 2: [docs/rdna2/RDNA2_OPTIMIZATION.md](docs/rdna2/RDNA2_OPTIMIZATION.md)
- Arquitetura (resumo do fork): [docs/rdna2/ARCHITECTURE.md](docs/rdna2/ARCHITECTURE.md)
- Perfil experimental: [profiles/rx6600-8gb.example.ini](profiles/rx6600-8gb.example.ini) (não é lido pelo programa)
- Clones de referência (não confiáveis, só leitura): `P:\larp-refs\<dono>_<repo>`
- Worktree da build: `P:\larp-build\rc4-src` (detached na tag base), target em `P:\larp-build\target`, log em `P:\larp-build\build-release.log`

## 6. Próximos passos (em ordem)

1. Destravar a build: obter autorização para instalar o VS 2022 Build Tools (workload "Desktop development with C++" + Windows 11 SDK, que traz dxc em `Windows Kits\10\bin\<versão>\x64\dxc.exe`), de preferência com `--installPath P:\...`. Depois rodar exatamente os comandos de [BUILD_GUIDE](docs/rdna2/BUILD_GUIDE.md) e registrar o tempo e o SHA-256 do `larp.exe`.
2. Rodar `cargo test --workspace` na base (unit tests, sem o jogo).
3. Na RX 6600, com o jogo do próprio usuário (cópia legítima, fora do repositório): capturar a **linha de base** pelo protocolo de BENCHMARKS (cenários A–E), incluindo `play.log` com a versão de FSR escolhida (`upscaler:`/`FSR:`), o orçamento de streaming (`streamed memory: the title's pool budget lowered ...`) e as linhas de memória.
4. Executar o P0 do ROADMAP (diagnóstico do upscaler e da pressão de VRAM). Só depois abrir trabalho de código nas `exp/*`.
5. Manter `main` do fork sincronizado com o upstream (`git fetch upstream && git push origin upstream/main:main`, sem force).
