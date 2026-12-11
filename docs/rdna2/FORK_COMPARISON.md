# Comparação de forks — referência: `v1.3.1-amd-rc.4` (`2554c234`)

Revisão 2 (2026-12-11): SHAs, método e licenças fixados conforme a revisão do Codex no PR #1. Revisão 3 (2026-12-11): método do grafo local restrito ao aura; pontas dos forks secundários registradas. **Nesta missão não houve cherry-pick.**

## Método e instantâneo

- **Coleta**: 2026-12-11. Clones feitos no mesmo dia, antes do registro; SHAs das pontas registrados às 11:55:49 UTC (as pontas citadas são as dos clones).
- **`upstream/main` no instantâneo**: `d85f89c8bda727094bd23d4d8f09fcf8ec466465` (GitHub).
- **Clones**: `P:\larp-refs\<dono>_<repo>` (`git clone --no-checkout --filter=blob:none`, hooks desativados), tratados como dados não confiáveis; nenhum script ou binário foi executado. Base e `upstream/main` foram importados do clone local `P:\larp-rdna2` (`git fetch P:/larp-rdna2 refs/tags/v1.3.1-amd-rc.4:refs/tags/base refs/remotes/upstream/main:refs/remotes/up/main`).
- **Únicos**: `git rev-list --count --no-merges <ponta> ^base ^up/main` (commits sem merge que não estão na RC4 nem no `upstream/main` do instantâneo).
- **À frente / atrás**:
  - forks registrados na rede do GitHub: API `GET repos/larpcity/larp/compare/v1.3.1-amd-rc.4...<dono>:<branch>` (`ahead_by`/`behind_by`);
  - **aura** (fora da rede de forks; o endpoint retorna 404): grafo local, `git rev-list --count base..<ponta>` / `<ponta>..base`. A base comum com a RC4 é `5abf5e33` (`release/amd-v1.3.0`). É o único fork comparado pelo grafo local.
  - **IsidroEmirPelli** (também fora da rede; endpoint 404): **não clonado e não comparado**, por isso aparece como n/d.
- **Licença**: duas evidências diferentes. A API do GitHub rotula todos como `GPL-3.0` (detecção do arquivo `LICENSE`). O campo `license` dos `Cargo.toml` nas pontas analisadas declara **`GPL-3.0-or-later`** nos quatro forks principais (igual ao upstream).

## Resumo dos quatro forks pedidos

| Fork | Ponta analisada (SHA) | Origem (GitHub) | Licença (API / `Cargo.toml`) | Último push | Base comum com a RC4 | À frente / atrás | Únicos (`--no-merges`) | Método |
|---|---|---|---|---|---|---|---|---|
| TrinityForever15/larp-amd-rdna2 | `rdna2` @ `85150e6a4c52ca2209d59e50966f6d08fafbd98b` | fork de larpcity/larp | GPL-3.0 / GPL-3.0-or-later | 2026-12-08 | `c8bffe4b` (≈ `v1.1.6-amd`) | 150 / 1034 | 149 | API |
| iceboerg00/larp-amd | `main` @ `6b5c936a56d376f6b3d24225be9cd855eae73b5a` (há também `stable`, `strides-keep`) | fork de larpcity/larp | GPL-3.0 / GPL-3.0-or-later | 2026-12-08 | `f2097561` (≈ `v1.1.0`) | 223 / 1197 | 213 | API |
| nogueiraaaabb/aura | `aura-amd` @ `1a79e374531e1bc3a628cf00ad5b13215bfb0416` (há também `main`, de NVIDIA, e `aura-rx580`) | **não é fork registrado** (histórico compartilhado) | GPL-3.0 / GPL-3.0-or-later | 2026-12-11 | `5abf5e33` (`release/amd-v1.3.0`) | 17 / 341 | 17 | grafo local |
| ChekWL/larp-amd | **`rx6600` existe** @ `969ef650e23c560a9d9f20aa38a5310c45ac25d3` | fork de iceboerg00/larp-amd | GPL-3.0 / GPL-3.0-or-later | 2026-12-06 | `f2097561` | 23 / 1197 | 20 | API |

**git.larpcity.xyz/larpcity/larp**: é o mesmo repositório. A tag `v1.3.1-amd-rc.4` e a branch `release/amd-v1.3.1` apontam para `2554c234` nos dois hosts. O `main` lido no espelho (`512af788`) era um instantâneo anterior e é ancestral de `d85f89c8` (o espelho estava atrasado, sem divergência).

## Outros forks (só metadados; compare da API)

Coleta separada: 2026-12-11 às 12:13:53 UTC, com `GET repos/<dono>/<repo>/commits/<branch padrão>` para a ponta e `GET repos/larpcity/larp/compare/v1.3.1-amd-rc.4...<dono>:<branch>` para à frente / atrás. Os valores coincidem com os da primeira coleta da Missão 1.

| Fork | Ponta (branch padrão @ SHA) | Licença (API) | À frente / atrás | Observação |
|---|---|---|---|---|
| larping-clanker/larp-ing | `main` @ `65af33ed7421669bea8ef0f429bed671d2aa218a` | GPL-3.0 | 123 / 340 | focado em 6–8 GB de VRAM e RAM; próximo candidato a auditoria |
| Alemsiano/larp-pressure | `main` @ `e22151c45c930adfcc22fe8c6508d2359ccf2462` | GPL-3.0 | 14 / 444 | pressão de VRAM/RAM, pequeno |
| hawttawtyprincess/CNF-KittyGasm | `main` @ `cc3d2bae6f1b551667794764f1305c1d86d2b154` | GPL-3.0 | 1326 / 1256 | divergente demais |
| IsidroEmirPelli/larp-rx6600 | `main` @ `e5974cc1da4435f95e2b2a3212a6a62030a23350` | GPL-3.0 | n/d (fora da rede; API 404; não clonado) | — |
| brooklennb710-maker/larp-Bridge-RDNA2 | `main` @ `2d63cd79f312485381d2c45364ac6eadfc1e4515` | GPL-3.0 | 0 / 830 | sem mudanças próprias |
| halfbak3dd/larp | `main` @ `aad08f8c380b0f14cc93829ab5fe816f0759dd11` | GPL-3.0 | 0 / 382 | sem commits próprios na branch padrão |

## Melhorias candidatas

**Na base** = já está na RC4; **PR aberto/fechado** = estado no upstream; **não** = só no fork.

| Melhoria | Fork / commits | O que faz | No upstream? | Duplicidade | Risco | Recomendação |
|---|---|---|---|---|---|---|
| Cópias pequenas 4 por heap de 256 KiB em AMD < 10 GB | Trinity `a701398`, `caecae8` | menos VRAM desperdiçada | **na base** (`LARP_PACK_COPIES`, `cardmem.rs:284-316`) | duplicado | — | não importar |
| Cópias "owned" em heaps compartilhados | Trinity `440a1fe`, `a4a27aa` | idem | **na base** (`ownedslab.rs`) | duplicado | — | não importar |
| Descartar heaps vazios acima do budget | Trinity `4bbb60a` (opt-in) | libera o reserva sob pressão | **não** (#2712 fechado) | parcial: a base já libera os excedentes e guarda 1 reserva (`heaps.rs:292-306`) | médio | só se o P0.3 mostrar despejo (ROADMAP P1.2) |
| FP16 nativo | Trinity `a862c2f` | meia precisão | **PR #759 aberto** | — | alto | aguardar (P3.1) |
| RT desligado no launcher | Trinity `354ae05` | `LARP_RT=off` no launcher dele | não | — | depende da implementação (imagem preta no ChekWL; o Trinity renderiza) | não importar; medir os `rt_*` (P3.5) |
| Correções RDNA 2 (heap index, live quads, view heap fixo) | iceboerg00 `f6954fc`, `45cc4f6`, `cacd1c6`; ChekWL `96aa344` | estabilidade | **na base**, de outra forma | duplicado | — | não importar |
| Guarda SEH em `Create*PipelineState` | iceboerg00 `fdfe2bd` | evita crash do compilador | **na base** (`LARP_COMPILER_GUARD`) | duplicado | — | não importar |
| Limite de leituras concorrentes do DirectStorage | iceboerg00 `40a2ad9` | limita E/S | não | parcial com `agent/dstorage-available-ram` | baixo | só se o P2.1 mostrar contenção de E/S |
| Perfil de build Zen 3 | ChekWL `969ef65` | LTO fat + `znver3` | não | — | baixo (exige Zen 3+) | experimento P2.2 |
| Fixar FSR 3.x em RX 6600 | ChekWL `docs/rx6600.md` | evita FSR 4 | override **na base** (`fsr.rs:278-296`), sem documentação | — | baixo | ensaio P0.2 validado por `runs=`; o relato é de RX 6600 + 5600X + 32 GB + SDK 2.4.0 |
| Empréstimo de orçamento de streaming e backoff do pager | aura `bd63770` | evita hang com o pool cheio | não | — | médio | estudar se houver hangs em loads |
| Pacing uniforme | aura `bd63770` | frame atrasado não encurta o próximo | não | parcial com `frame.rs` | médio | após o P0.4 |
| LOD dinâmico | aura `cbdfc09` | reduz a distância de detalhe | não | — | médio (pop-in) | P3.4 |
| Workers esperam com pouco commit | aura `65180c8` | protege RAM e pagefile | não (`agent/memory-capped-preload-presets` vai na mesma direção) | parcial | baixo | experimento P2.3 |
| XeSS FG | aura `121aaad` | gerador da Intel | não | — | médio (DLL externa) | fora de escopo |

## Notas de segurança

- O README do iceboerg00 (`122dec1`) alerta para "scripts in comments" (links maliciosos em issues). Nada vindo de forks ou issues é executado.
- Vários forks distribuem launchers `.ps1`/`.cmd` e DLLs de terceiros: nada disso foi baixado ou executado.
- O aura não é fork registrado no GitHub. A procedência deve ser checada por commit, não pelo nome.
