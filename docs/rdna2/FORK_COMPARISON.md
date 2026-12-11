# Comparação de forks — referência: `v1.3.1-amd-rc.4` (`2554c234`)

Data: 2026-12-11. Os clones ficam em `P:\larp-refs\<dono>_<repo>` (`--filter=blob:none`, sem checkout). Foram tratados como dados não confiáveis: nenhum script ou binário deles foi executado. "Únicos" = commits sem merge presentes no fork e ausentes tanto na base quanto no `upstream/main` (`git log B ^base ^up/main`). "À frente/atrás" vêm da API de compare do GitHub (`larpcity/larp/compare/v1.3.1-amd-rc.4...dono:branch`).

**Nesta missão não houve cherry-pick.**

## Resumo

| Fork | Existe | Licença | Origem (fork de) | Último push | Branch analisada | Base aproximada | À frente / atrás da RC4 | Únicos | Situação |
|---|---|---|---|---|---|---|---|---|---|
| TrinityForever15/larp-amd-rdna2 | sim (30★) | GPL-3.0 | larpcity/larp | 2026-12-08 | `rdna2` (padrão) | `v1.1.6-amd` + portas | 150 / 1034 | 149 | ativo até 12-08; muito atrás |
| iceboerg00/larp-amd | sim (3.043★, 397 forks) | GPL-3.0 | larpcity/larp | 2026-12-08 | `main`; também `stable`, `strides-keep` | `v1.1.0` + portas | 223 / 1197 | 213 (`main`) | popular, base antiga |
| nogueiraaaabb/aura | sim (112★) | GPL-3.0 | **não é fork no GitHub** (cópia reenviada; histórico compartilhado com larp) | 2026-12-11 | `aura-amd`; também `main` (NVIDIA), `aura-rx580` | `aura-amd`: `release/amd-v1.3.0`; `main`: `v1.0.3` | `aura-amd`: 17 / 341 | 17 (`aura-amd`) | ativo; distro com launcher |
| ChekWL/larp-amd | sim (1★) | GPL-3.0 | iceboerg00/larp-amd | 2026-12-06 | **`rx6600` existe** (padrão) | iceboerg00 `a02f916` (`v1.1.0`) | 23 / 1197 | 20 | parado desde 12-06 |
| git.larpcity.xyz/larpcity/larp | sim | GPL-3.0 | — | — | — | — | — | — | mesmo repositório: `v1.3.1-amd-rc.4` e `release/amd-v1.3.1` = `2554c234` nos dois. Em 2026-12-11 o `main` do espelho (`512af788`) estava atrás do GitHub (`d85f89c8`). |

Outros forks encontrados (`gh api repos/larpcity/larp/forks`, `gh search repos`), **não auditados em profundidade** (só metadados):

| Fork | Licença | À frente / atrás da RC4 | Observação |
|---|---|---|---|
| larping-clanker/larp-ing | GPL-3.0 | 123 / 340 | "6-8 GB VRAM & RAM", baseado em evidência segundo a descrição: o candidato mais interessante para a próxima rodada |
| Alemsiano/larp-pressure | GPL-3.0 | 14 / 444 | pressão de VRAM/RAM; pequeno, bom para revisão rápida |
| hawttawtyprincess/CNF-KittyGasm | GPL-3.0 | 1326 / 1256 | divergente demais para comparar |
| IsidroEmirPelli/larp-rx6600 | GPL-3.0 | n/d (sem `parent`; compare indisponível) | cópia isolada |
| brooklennb710-maker/larp-Bridge-RDNA2 | GPL-3.0 | 0 / 830 | sem mudanças próprias |
| halfbak3dd/larp | GPL-3.0 | 0 / 382 | sem commits próprios na branch padrão |

## Melhorias candidatas

Legenda de "no upstream": **base** = já está na RC4; **main** = em `upstream/main`, mas não na RC4; **PR aberto/fechado**; **não** = só no fork.

| Melhoria | Fork / commits | O que faz | No upstream? | Compatibilidade com a base | Duplicidade | Risco de regressão | Recomendação |
|---|---|---|---|---|---|---|---|
| Empacotar cópias pequenas 4 por heap de 256 KiB em AMD abaixo de 10 GB | Trinity `a701398`, `caecae8` | menos VRAM desperdiçada pela granularidade AMD | **base** (`LARP_PACK_COPIES`, `cardmem.rs:290-316`) | — | duplicado | — | não importar |
| Cópias pequenas de propriedade da GPU em heaps compartilhados | Trinity `440a1fe`, `a4a27aa` | idem para cópias "owned" | **base** (`ownedslab.rs`, `LARP_OWNED_SLAB`) | — | duplicado | — | não importar |
| Devolver heaps vazios acima do budget | Trinity `4bbb60a` (`LARP_OVERBUDGET_RECLAIM`, opt-in) | libera heaps vazios a cada ≥5 s quando o uso passa do budget | **não** (#2712 fechado sem merge) | precisa de adaptação (base 3 releases à frente) | — | médio (churn de heaps) | **estudar → ROADMAP P1.2**, reimplementar sobre a base |
| FP16 nativo SM 6.2 | Trinity `a862c2f` (porta do PR #759) | lowering para meia precisão onde há suporte | **PR #759 aberto** | conflito provável (`lower.rs` mudou muito) | — | alto (precisão, Cache FULL) | aguardar upstream → P3.1 |
| RT desligado por padrão no launcher | Trinity `354ae05` | `LARP_RT=off` no `launch.ps1` | não (a base não tem `LARP_RT`) | — | — | alto (ChekWL: imagem preta sem RT) | não importar; medir os toggles `rt_*` (P3.3) |
| Controles de sombras RT no F10 | Trinity `0c08d85` | expõe sombras RT no menu | a base já tem `rt_*` como opções do título (`larp-game/src/settings.rs:797-805`) | — | parcial | baixo | não importar |
| Correções RDNA 2 de heap index / live quads / view heap fixo | iceboerg00 `f6954fc`, `45cc4f6`, `cacd1c6`; ChekWL `96aa344` | estabilidade RX 6000 | **base** com outra forma (`LARP_HEAP_FIRST_LANE`, `LARP_NO_LIVE_QUADS`) | — | duplicado | — | não importar |
| Guarda SEH em `Create*PipelineState` | iceboerg00 `fdfe2bd` | evita crash do compilador AMD | **base** (`LARP_COMPILER_GUARD` em `pipeline/make.rs`) | — | duplicado | — | não importar |
| Limite de leituras concorrentes de arquivo do DirectStorage | iceboerg00 `40a2ad9` (`LARP_DSTORAGE_FILE_READS`) | limita leituras simultâneas | **não** | provável | parcial com `agent/dstorage-available-ram` | baixo | estudar se o P2 mostrar contenção de E/S |
| Perfil de build Zen 3 | ChekWL `969ef65` | `lto="fat"`, `codegen-units=1`, `target-cpu=znver3` | não | trivial (`Cargo.toml`) | — | baixo (o binário exige Zen 3+) | **P2.2** |
| Launcher RX 6600 (Series S, 2500 MB, FSR 3.1.6, prioridade acima do normal) | ChekWL `scripts/rx6600/play-rx6600.ps1` | configuração | n/a | — | — | baixo | só ideias. O script **não foi executado**; o perfil deste fork é um `.ini` de exemplo |
| `LARP_FSR_VERSION=3` em RX 6600 | ChekWL `docs/rx6600.md` | evita FSR 4 em RDNA 2 | o override **existe na base** (`fsr.rs:278-296`), sem documentação | — | — | baixo | **P0.2** (teste) / P1.3 / P4.1 |
| Empréstimo de orçamento de streaming durante loads; backoff do pager | aura `bd63770` (`LARP_STREAM_LOAN`, `LARP_PAGER_BACKOFF`) | evita deadlock/hang com o pool cheio no orçamento reduzido | **não** | média (base `release/amd-v1.3.0`, próxima) | — | médio | estudar, principalmente se houver hangs em saves/cutscenes |
| Pacing uniforme (`LARP_EVEN_PACING`), sem EcoQoS | aura `bd63770` (`pace.rs`) | frame atrasado não encurta o próximo | não | média | parcial com `frame.rs` | médio (latência) | estudar após P2.1 |
| LOD dinâmico (`LARP_DYN_LOD`) | aura `cbdfc09` | reduz distância de detalhe pelo frame mediano | não | média | — | médio (pop-in) | **P2.4** |
| Workers extras esperam com pouco commit | aura `65180c8` | protege RAM/pagefile | não; `agent/memory-capped-preload-presets` vai na mesma direção | alta | parcial | baixo | **P2.3** |
| Mais workers com o jogo segurado no menu | aura `cbdfc09` | 6 em 16 GB (base: 4) | não | alta | — | médio (o comentário da base aponta crash do `amdxc64` em paralelo, #208) | medir no cenário A |
| XeSS frame generation | aura `121aaad`, `xefg.rs` | gerador de frames da Intel | não | média | — | médio (DLL externa) | fora do escopo agora |
| Iluminação ambiente RDNA 1 | aura `ambient_rdna1.rs` | correções para RDNA 1 | não | — | — | — | não se aplica à RX 6600 |

## Notas de segurança

- O README do iceboerg00/larp-amd (`122dec1`) alerta sobre "scripts in comments" (links maliciosos em comentários de issues). Reforça a regra de não executar nada vindo de forks ou issues.
- Vários forks distribuem pacotes, launchers `.ps1`/`.cmd` e DLLs de terceiros (FSR, Streamline, MFG Unlocker). Nada disso foi baixado ou executado.
- O fork aura não é fork registrado no GitHub, embora compartilhe o histórico. A procedência deve ser checada por commit, não pelo nome.
