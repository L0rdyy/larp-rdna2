# ROADMAP — Larp RDNA2 Edition

Base: `v1.3.1-amd-rc.4` (`2554c234`). Hardware-alvo: RX 6600 8 GB, 16 GB de RAM, Windows 11 (a máquina da Missão 1 tem Ryzen 5 5500).
Evidências completas: [docs/rdna2/TECHNICAL_AUDIT.md](docs/rdna2/TECHNICAL_AUDIT.md). Protocolo de medição: [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md).

Regras para todos os itens:
- Nenhum benefício aqui é medido; são expectativas qualitativas. Um item só sai de "proposto" com benchmark A/B na RX 6600 pelo protocolo e revisão independente ([AGENTS-RDNA2.md](AGENTS-RDNA2.md)).
- Uma mudança por branch/PR (bisect limpo). Mudanças só para AMD ficam atrás de `is_amd()` (`crates/larp-gpu/src/host.rs:17890`). Não tocar no escopo de blobs do PR #376 (`crates/larp-gpu/src/pipeline/blobs/tests.rs:252` precisa continuar passando).
- Mudança de tradutor ou shader = Cache: FULL (invalida traduções) e deve ser anunciada.

Prioridades: **P0** bloqueia diagnóstico ou causa a pior regressão relatada; **P1** grande impacto provável em 8 GB; **P2** impacto provável em CPU/RAM; **P3** ganho incerto ou mudança grande; **P4** qualidade de vida/documentação.

---

## P0 — Destravar build e diagnosticar o "7–8 FPS com upscaling"

### P0.1 Build reproduzível da base
- **Justificativa**: sem binário compilado a partir do fonte não há linha de base. Binários da comunidade são proibidos.
- **Evidência**: `P:\larp-build\build-release.log`, ``error: linker `link.exe` not found``; ausência de Windows SDK e dxc (`apps/larp/build.rs`, função `dxc()`).
- **Benefício**: linha de base auditável (SHA-256 do `larp.exe`).
- **Riscos**: instalação global do VS Build Tools e do SDK (precisa de autorização; espaço em C:).
- **Testes**: `cargo build --release --locked -p larp`; `cargo test --workspace`.
- **Rollback**: desinstalar o Build Tools; apagar `P:\larp-tools` e `P:\larp-build`.

### P0.2 Identificar a versão do FSR em uso na RX 6600 e fixar FSR 3.1 para teste (sem mudar código)
- **Justificativa**: o runtime escolhe a versão **mais nova** oferecida (`crates/larp-gpu/src/fsr.rs:8-9`, `:166-170`). O fork ChekWL relata FSR 4.x escolhido numa RX 6600, e o FSR 4 é um upscaler ML pensado para RDNA 4. O override `LARP_FSR_VERSION` existe (`fsr.rs:278-296`), mas não está documentado.
- **Benefício esperado**: se H2 se confirmar, recupera boa parte da queda com upscaling.
- **Riscos**: nenhum no código (só variável de ambiente). Visual: o FSR 3.1 tem qualidade inferior ao FSR 4.
- **Testes**: cenários A–C de BENCHMARKS, `LARP_FSR_VERSION` vazio vs `3.1`. Conferir no `play.log` a linha `FSR: overriding upscaler version`.
- **Rollback**: remover a variável.
- **Código depois de confirmado (P1.3)**: padrão FSR 3.1 em RDNA 1/2 atrás de `is_amd()` + detecção de arquitetura, e documentar `LARP_FSR_VERSION` em `docs/environment-variables.md`.

### P0.3 Confirmar ou descartar transbordo de VRAM com upscaling (H1)
- **Justificativa**: assinatura idêntica documentada (`docs/environment-variables.md:204`, #4650: 25,9 → 7,7 FPS, espera de GPU de 98 ms numa placa de 8 GB); Series X 4K em 8–12 GB dá 2–12 FPS (`crates/larp-hle/src/settings/recommend.rs:260`). O Ryzen 5 5500 limita a RX 6600 a PCIe 3.0 x8.
- **Benefício**: decide se o trabalho vai para memória (P1) ou para o upscaler.
- **Riscos**: nenhum (medição).
- **Testes**: matriz perfil {S, X} × saída {720p, 1080p} × upscaler {off, FSR3.1-performance}; registrar as linhas de memória do `play.log` (uso, budget, NON_LOCAL) e `LARP_CARD_TIMES` numa rodada separada.
- **Rollback**: n/a.

## P1 — Memória de vídeo em 8 GB

### P1.1 Perfil recomendado RX 6600 documentado e validado
- **Justificativa**: a configuração conta mais que o código. O upstream recomenda Series S, saída 1080p, upscaler balanced e textura −1 para 8 GB (`docs/recommended-settings.md:37`).
- **Evidência**: [profiles/rx6600-8gb.example.ini](profiles/rx6600-8gb.example.ini) (proposto, não ligado).
- **Benefício**: elimina os casos de 4K/Series X/orçamento manual.
- **Riscos**: valores errados para a maioria; o perfil é opt-in.
- **Testes**: cenários A–E com o perfil vs padrão.
- **Rollback**: não usar o arquivo.

### P1.2 Devolver heaps vazios quando a memória passa do budget (porta seletiva da ideia do #2712)
- **Justificativa**: a base mantém um heap vazio por tipo e não devolve memória ativamente acima do budget (ver TECHNICAL_AUDIT §3). O PR #2712 foi fechado sem merge. O fork Trinity tem uma versão opt-in (`4bbb60a`, `LARP_OVERBUDGET_RECLAIM`).
- **Evidência**: `crates/larp-gpu/src/heaps.rs`, `crates/larp-gpu/src/cardmem.rs:26-38` (classes; os pools vazios não aparecem como "cache").
- **Benefício**: menos chance de o WDDM despejar o alias pool em picos.
- **Riscos**: churn de criação/destruição de heaps (hitches); nova variável de ambiente (o AGENTS.md upstream exige plano para virar padrão ou ser removida).
- **Testes**: sessão longa (cenário E), contagem de despejos e FPS 1% low; teste unitário da política de devolução.
- **Rollback**: flag desligada / revert do commit.

### P1.3 FSR 3.1 por padrão em RDNA 1/2 (somente se P0.2 confirmar H2)
- **Evidência**: `fsr.rs:166-170`, `:278-296`.
- **Riscos**: detecção de arquitetura errada; uma placa RDNA 4 perderia o FSR 4 se a detecção falhar (a guarda tem de ser por arquitetura, não por "AMD").
- **Testes**: unitário da escolha de versão por família; A/B visual e de FPS.
- **Rollback**: `LARP_FSR_VERSION=default`/revert.

### P1.4 Avaliar `agent/flat-uav-barrier` e `agent/residency-low-vram-default` do upstream
- **Justificativa**: correção de corretude (fence de UAV em escritas `global_*`, `e60de8a5`); a segunda não muda nada em 8 GB (limite de 7 GiB), mas pode chegar ao `main`.
- **Riscos**: Cache: FULL (retradução); possível custo de barreira extra em RDNA 2.
- **Testes**: A/B de FPS e procura de artefatos; cache frio.
- **Rollback**: revert.

## P2 — CPU e RAM (o teto de 20–30 FPS)

### P2.1 Perfil de CPU em áreas movimentadas
- **Justificativa**: o upstream afirma que o limite é o processador em todas as placas (`docs/recommended-settings.md:30`). A RX 6600 com Ryzen 5 5500 (6c/12t) disputa CPU com 4 workers de PSO (`crates/larp-gpu/src/pipeline/make.rs:2411-2426`) e 4 de DirectStorage (`crates/larp-hle/src/modules/dstorage.rs:556-575`).
- **Benefício**: descobrir onde vai o tempo de CPU por frame antes de otimizar qualquer coisa.
- **Riscos**: o Tracy (perfil `tracy`) altera o tempo. Usar só para localizar o problema e medir FPS com release.
- **Testes**: cenário C (trânsito e multidão) com `tools/frame-report` e Tracy; ranking das funções.
- **Rollback**: n/a.

### P2.2 Build otimizada para Zen 3 (`-C target-cpu=znver3`, LTO "fat", 1 codegen unit) como perfil separado
- **Justificativa**: o fork ChekWL usa esse perfil (`969ef65`) porque "the title is CPU-bound". Hoje o release usa `lto = "thin"` (`Cargo.toml`, `[profile.release]`).
- **Benefício**: ganho de CPU pequeno a moderado (não medido).
- **Riscos**: binário que não roda em CPUs antes de Zen 3 (precisa de nome e perfil próprios); build mais lenta.
- **Testes**: A/B cenário C, mesmo commit, release vs zen3.
- **Rollback**: não usar o perfil.

### P2.3 Workers de PSO e DirectStorage sensíveis à folga de commit
- **Justificativa**: com 16 GB e VRAM transbordando, a RAM fica apertada. O fork aura (`65180c8`) faz workers extras esperarem abaixo de 2 GiB de commit livre; as branches upstream `agent/memory-capped-preload-presets` (`e843821d`) e `agent/dstorage-available-ram` (`09e19aca`) vão na mesma direção.
- **Riscos**: cache frio mais lento.
- **Testes**: cenário A (cache frio) e cenário E (longo), memória comprometida e travamentos.
- **Rollback**: revert.

### P2.4 LOD dinâmico experimental (estudo da ideia `LARP_DYN_LOD` do fork aura, `cbdfc09`)
- **Justificativa**: menos objetos distantes significa menos draws, o que alivia a CPU nas áreas cheias.
- **Riscos**: pop-in; personagens sumindo (o aura teve de pôr mínimo de 0,5); é mudança de jogabilidade visual.
- **Testes**: cenário C, 1% low; inspeção visual.
- **Rollback**: flag desligada.

## P3 — GPU/shaders (ganho incerto ou mudança grande)

- **P3.1 FP16 nativo (PR upstream #759, aberto)**: ~1.500 linhas na porta do Trinity (`a862c2f`). RDNA 2 tem FP16 empacotado. Riscos: precisão, Cache: FULL, invariante wave32/wave64. Só depois de o upstream mesclar ou com A/B forte.
- **P3.2 Deduplicação de barreiras** (`zeref/gpu-barriers-dedup-kept`): RDNA 2 é sensível a barreiras. Risco de corrupção por barreira faltando. Testar com Debug Layer/GBV.
- **P3.3 Sombras RT por recurso**: medir `rt_*` individualmente (`crates/larp-game/src/settings.rs:797-805`) antes de qualquer código. O RT total não pode ser desligado, porque a iluminação o exige (relato do fork ChekWL).
- **P3.4 Revisar o custo de `state.after_foreign` após o FSR** (`fsr.rs:493`): reatar estado depois do runtime. Custo provavelmente pequeno; medir antes.

## P4 — Documentação e qualidade de vida

- **P4.1** Documentar `LARP_FSR_VERSION` (falta em `docs/environment-variables.md`).
- **P4.2** Ferramentas de coleta no fork (script que só lê logs e não altera o comportamento): extrair do `play.log` as linhas de versão de FSR, orçamento de streaming e memória para a tabela de BENCHMARKS.
- **P4.3** Sincronização periódica do `main` do fork com o upstream e revisão semanal das branches `agent/*` de memória.
- **P4.4** Guia em português de configuração da RX 6600 a partir do perfil validado em P1.1.
