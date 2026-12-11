# HANDOFF — Larp RDNA2 Edition

Documento de passagem de trabalho. Quem pegar este fork em outra máquina deve conseguir continuar só com este arquivo.

Última atualização: lote da segunda rodada publicado no Draft PR #2 e material de bancada preparado localmente.

## 0. Estado atual: etapa de documentação encerrada

| Rodada do Codex no PR #1 | Cabeça revisada | Resultado | Resposta |
|---|---|---|---|
| 1 | `c1308cc6` | mudanças pedidas (P0–P4: FSR via `runs=`, memória × upscaling, benchmark, perfil, build, procedência) | `e74f16ff` |
| 2 | `e74f16ff` | mudanças pedidas (manifesto warm por braço, métricas e janelas do PresentMon, reprodução off × FSR) | `764c8ffb` |
| 3 | `764c8ffb` | um bloqueio (o esquema padrão do PresentMon 2.3.1 não emite `DisplayedTime`) | `f66508f1` |
| 4 | `f66508f1` | **aprovado com ressalva**, sem bloqueio (intervalo inicial que começou fora da janela) | `a30773bd` |

- **Merge:** a [revisão pontual da cabeça `4950aad4`](https://github.com/L0rdyy/larp-rdna2/pull/1#pullrequestreview-6298681898) confirmou a ressalva em `a30773bd`. O [PR #1](https://github.com/L0rdyy/larp-rdna2/pull/1) entrou em `develop` no merge `2bf881a8`, em 11/12 às 12:34 UTC.
- **Build de referência:** a tag base compila sem alterações. O SHA-256 do `larp.exe` e os resultados dos testes estão no §4 e em [BUILD_GUIDE](docs/rdna2/BUILD_GUIDE.md) §4.
- **Nenhuma medição de desempenho foi feita.** O binário não foi executado.
- **Próxima fase (Fase 1):** [docs/rdna2/PHASE1_PROPOSAL.md](docs/rdna2/PHASE1_PROPOSAL.md).
  - Primeiro vêm as medições de linha de base e os ensaios sem mudanças de código (variáveis de ambiente, F10/`settings.ini` e opções de linha de comando; P0.1b, P0.2, P0.3), executados pelo mantenedor na RX 6600.
  - Depois, os experimentos de código em `exp/*`, priorizando VRAM, RAM, streaming e estabilidade.
- **Retomada da etapa A:** o Claude parou no [Draft PR #2](https://github.com/L0rdyy/larp-rdna2/pull/2), cabeça `296a6176`. As [pendências da rodada 2](https://github.com/L0rdyy/larp-rdna2/pull/2#pullrequestreview-6299435582) foram tratadas em `7e82160e`, `7f1be2c6` e `2c0cef35`, publicados por fast-forward em `origin/docs/fase1-etapa-a`. O PR está em Draft com cabeça `2c0cef35`, aguardando revisão independente do Claude ou Gemini. Na publicação, passaram as 73 verificações sintéticas, o parser dos 19 blocos PowerShell e o `git diff --check`.
- **Material para a bancada:** [guia curto](docs/rdna2/RC4_BENCH_QUICKSTART.md) com a sequência de cenários e a coleta, e [investigação da RC4](docs/rdna2/RC4_DIAGNOSTICS.md) com funções, commits dos forks e condições para avançar. Os dois documentos estão na branch local `docs/rc4-bancada`, baseada na cabeça publicada. A build e os shaders existem em P:. Os caminhos do pacote de bancada, Agility, FSR e PresentMon ainda precisam ser preparados. A captura na RX 6600 cabe ao mantenedor.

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
| `develop` | `2554c234` (tag base) | PR #1 integrado em `2bf881a8` | integração do fork |
| `docs/missao-1-auditoria` | `develop` | PR #1 integrado | documentação da Fase 0 |
| `docs/fase1-etapa-a` | `develop` | remota em `2c0cef35`; worktree original do Claude em `296a6176` | Draft PR #2 |
| `docs/fase1-etapa-a-bradock` | `296a6176` | ponta local `2c0cef35` publicada na branch do Draft por fast-forward | lote autorizado da rodada 2 |
| `docs/rc4-bancada` | `2c0cef35` | local | guia curto, investigação e passagem de trabalho |
| `exp/streaming-budget` | `2554c234` | vazia (= base) | orçamento de streaming e VRAM para 8 GB (ROADMAP P1) |
| `exp/upscaler-path` | `2554c234` | vazia (= base) | caminho FSR em RDNA 2 (ROADMAP P0/P1) |
| `exp/pso-cache` | `2554c234` | vazia (= base) | workers/compilação de PSO com 16 GB de RAM (ROADMAP P2) |
| `exp/cpu-draw-submission` | `2554c234` | vazia (= base) | custo de CPU por draw (ROADMAP P2) |

Regra: nenhuma `exp/*` entra em `develop` sem benchmark na RX 6600 (protocolo em [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md)) e revisão (ver [AGENTS-RDNA2.md](AGENTS-RDNA2.md)).

## 3. Ferramentas (inventário em 2026-12-11)

Máquina usada nas Missões 1 e 1b: Windows 11 Home build 26300, **AMD Ryzen 5 5500**, **AMD Radeon RX 6600** (driver 32.0.21045.29003, data 2026-11-16), 15,9 GB de RAM visíveis. Essa configuração bate com o hardware-alvo (RX 6600 8 GB, 16 GB RAM). Se a máquina de testes for outra, confirme a CPU dela antes de comparar números.

| Ferramenta | Exigido pelo projeto | Situação (2026-12-11) |
|---|---|---|
| rustc/cargo | `rust-toolchain.toml`: canal **1.98.1**, alvo `x86_64-pc-windows-msvc`, componentes `rustfmt`, `clippy`, perfil `minimal` | **Instalado localmente** em `P:\larp-tools` (rustc 1.98.1, LLVM 22.1.8), sem alterar PATH ou variáveis do sistema |
| MSVC (`link.exe`, `cl.exe`, `delayimp.lib`) | obrigatório: alvo msvc; o `cc` compila D3D12MA e mimalloc; `apps/larp/build.rs` liga com `delayimp.lib` | **Instalado** (autorizado): VS 2022 Build Tools em `P:\larp-tools\vsbt`, MSVC **14.44.35207** (`cl` 19.44.35230.0). Ambiente só por sessão (`vcvars64.bat` em cmd ou Developer PowerShell) |
| Windows SDK 10 | obrigatório | **Instalado** (autorizado): **10.0.26100.9457** em `P:\larp-tools\WindowsKits` |
| dxc | obrigatório: `apps/larp/build.rs` compila `shaders/replace/*.hlsl` (procura `DXC`, depois `C:\Program Files (x86)\Windows Kits`, depois o PATH) | **usado o do SDK**, 1.9.2602.17, via `DXC=` na sessão; dxc do GitHub 1.10.2611 em `P:\larp-tools\dxc` (alternativo, não usado) |
| Agility SDK | só em runtime. Configuração do ensaio: `D3D12\D3D12Core.dll` 1.620 (sem ela a RC4 usa o runtime do Windows, `apps/larp/src/agility.rs:26-51`) | não obtido (não foi preciso: o binário não foi executado) |
| fxc | não usado na build | irrelevante |
| Python 3 | só para `tools/measure`, `tools/frame-report`, `tools/queue-report`; **não** exigido pela build | ausente (só o alias da Microsoft Store), não instalado |
| git, gh | — | presentes (`gh` autenticado como L0rdyy) |
| PresentMon / OCAT | protocolo de benchmark | não instalados |

Versões, hashes e assinaturas dos instaladores, além do que ficou no C: (≈ 582 MB: VS Installer, Package Cache do SDK, `C:\Windows\Installer`), estão em [docs/rdna2/BUILD_GUIDE.md](docs/rdna2/BUILD_GUIDE.md) §2. O restante fica em P: (`P:\larp-tools`, `P:\larp-build`, `P:\larp-refs`).

## 4. Estado da build e bloqueios

**Build de referência feita** (2026-12-11): `cargo build --release --locked -p larp` em `2554c234`, exit 0, 161 s. `larp.exe` SHA-256 **`0d6f00101b8894d278f3053086c03633c3acb26ab3324b5d0e95881f41543e0a`** (20.803.072 bytes, em `P:\larp-build\target\release\`). `cargo test --workspace --locked --no-fail-fast`: 1.547 aprovados, **1 falhou**, 58 ignorados. A falha é o teste de GPU `med3_bit2...` do caminho NVIDIA-only `LARP_HOST_FLOAT`, que roda no hardware AMD local; foi registrada e não corrigida. O teste do PR #376 passou. Detalhes em [BUILD_GUIDE](docs/rdna2/BUILD_GUIDE.md) §4.

Bloqueios restantes:
1. **Nenhuma medição de desempenho foi feita.** O binário não foi executado; executá-lo contra o jogo ainda não foi autorizado. Para a linha de base são necessários: o jogo do próprio usuário, a configuração do ensaio com o Agility SDK 1.620 (`D3D12\D3D12Core.dll`; conferir que o stderr não mostra `D3D12 runtime: asking Windows ...`), o runtime do FSR (`fsr\`), o PresentMon e `LARP_SHADER_REPLACE=P:\larp-build\rc4-src\target\shader-replace`, porque o exe não fica na worktree e não acharia a pasta sozinho.
2. A falha de teste local (`med3`) é um problema de portabilidade do teste em GPU AMD. Abrir issue ou PR no upstream é proibido nesta fase; fica registrada para decisão do coordenador.

## 5. Onde está cada coisa

- Auditoria técnica com arquivo:linha: [docs/rdna2/TECHNICAL_AUDIT.md](docs/rdna2/TECHNICAL_AUDIT.md)
- Comparação de forks (instantâneo com SHAs): [docs/rdna2/FORK_COMPARISON.md](docs/rdna2/FORK_COMPARISON.md)
- Roadmap P0–P4: [ROADMAP.md](ROADMAP.md)
- Proposta da Fase 1: [docs/rdna2/PHASE1_PROPOSAL.md](docs/rdna2/PHASE1_PROPOSAL.md)
- Protocolo de benchmark: [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md)
- Roteiro da etapa A (passo a passo para o mantenedor): [docs/rdna2/STAGE_A_RUNBOOK.md](docs/rdna2/STAGE_A_RUNBOOK.md)
- Guia curto da bancada e diagnóstico: [RC4_BENCH_QUICKSTART](docs/rdna2/RC4_BENCH_QUICKSTART.md), [RC4_DIAGNOSTICS](docs/rdna2/RC4_DIAGNOSTICS.md)
- Notas RDNA 2: [docs/rdna2/RDNA2_OPTIMIZATION.md](docs/rdna2/RDNA2_OPTIMIZATION.md)
- Arquitetura (resumo do fork): [docs/rdna2/ARCHITECTURE.md](docs/rdna2/ARCHITECTURE.md)
- Perfil experimental: [profiles/rx6600-8gb.example.ini](profiles/rx6600-8gb.example.ini) (não é lido pelo programa; indica em que arquivo, F10 ou CLI vai cada opção)
- Clones de referência (não confiáveis, só leitura): `P:\larp-refs\<dono>_<repo>`
- Ferramentas: `P:\larp-tools\{rustup,cargo,vsbt,vs-cache,vs-shared,WindowsKits,dxc,dl}`
- Build: worktree `P:\larp-build\rc4-src` (detached na tag base), target `P:\larp-build\target`, script de sessão `P:\larp-build\build-rc4.cmd`, logs `P:\larp-build\build-release.log` (tentativa 1, falha), `build-release-2.log` (sucesso), `test-workspace.log` e `test-workspace-nff.log` (testes) e `winsdk-install.log`

## 6. Próximos passos (em ordem)

1. Claude ou Gemini revisa o Draft PR #2 na cabeça `2c0cef35`. Para reassumir a implementação, confira o estado do PR e do workspace original, que ficou na cabeça anterior. O guia e a análise estão nos commits de `docs/rc4-bancada`, com base na cabeça publicada.
2. Fase 1, etapa A (mantenedor, na RX 6600; plano em [PHASE1_PROPOSAL](docs/rdna2/PHASE1_PROPOSAL.md) §2, passo a passo em [STAGE_A_RUNBOOK](docs/rdna2/STAGE_A_RUNBOOK.md)): executar o `larp.exe` local com o jogo do próprio usuário. Montar o pacote de teste na configuração do ensaio: Agility 1.620 (conferido), runtime FSR, `LARP_SHADER_REPLACE`. Registrar versões e hashes (BENCHMARKS §1).
3. Na RX 6600, capturar a **linha de base** pelo protocolo de BENCHMARKS (cenários A–E), com `play.log` (FSR `runs=`, orçamento de streaming, linhas `card memory` e de commit) e PresentMon.
4. Executar o P0 do ROADMAP (P0.1b, P0.2, P0.3, P0.4). Só depois abrir trabalho de código nas `exp/*`, na ordem da [PHASE1_PROPOSAL](docs/rdna2/PHASE1_PROPOSAL.md) §3, e somente para as hipóteses que as medições confirmarem.
5. Decidir o destino da falha de teste `med3` em GPU AMD (só registrar, ou propor uma correção do teste quando contribuições ao upstream forem autorizadas).
6. Manter o `main` do fork sincronizado com o upstream (`git fetch upstream && git push origin upstream/main:main`, sem force).
