# Protocolo de benchmark — RX 6600 (8 GB) / 16 GB RAM

Objetivo: A/B reproduzível. **Nenhum número foi medido ainda**; a tabela no fim está vazia de propósito.
Revisão 2 (2026-12-11): endurecido conforme a revisão do Codex no PR #1.

## 1. Identidade da build e do ambiente (registrar em toda sessão)

| Item | Como obter | Por quê |
|---|---|---|
| SHA do fonte | `git rev-parse HEAD` da worktree compilada | `larp.exe --version` mostra a versão do **pacote** (`clap` `version`, `apps/larp/src/main.rs:64-69`), não identifica o commit |
| SHA-256 do `larp.exe` | `Get-FileHash -Algorithm SHA256` | identidade do binário |
| Commit embutido | primeira linha do `play.log` (`LARP_COMMIT_BUILT`, com `-dirty` se o fonte tinha alterações) | confere com o SHA do fonte |
| Toolchain | rustc, MSVC, Windows SDK, dxc (versões em [BUILD_GUIDE.md](BUILD_GUIDE.md)) | — |
| Shaders de substituição | `LARP_SHADER_REPLACE` usado e linha do `play.log` com a pasta escolhida; SHA-256 da pasta (por exemplo, hash do arquivo de lista dos hashes dos `.dxil`) | a pasta depende do layout (`crates/larp-gpu/src/shader_replace.rs:400-444`) |
| Agility SDK | versão do `D3D12Core.dll` em `D3D12\` (o larp exporta `D3D12SDKVersion` 620 por padrão, `apps/larp/src/agility.rs:24`) e SHA-256 | — |
| Runtime do FSR | versão e SHA-256 de cada DLL em `fsr\` | H2 depende disso |
| Versão do jogo | a que o `play.log` identifica | — |
| Driver AMD, Windows (build), CPU, RAM (velocidade, XMP/EXPO), ReBAR/SAM, PCIe (geração e lanes, via GPU-Z) | — | — |
| Opções **efetivas** | `settings.ini`, `menu_style.ini`, variáveis `LARP_*`, argumentos de linha de comando; confirmar no `play.log` | console, orçamentos e resolução exigem reinício |
| Cap de FPS | `frame_rate` / `LARP_FRAME_RATE` / o do título | um cap esconde o limite real |

## 2. Regras

1. Só binários compilados deste fork em **release**. Nunca `diag`/`diagnostics`, nunca binários de terceiros.
2. Cópia legítima do jogo do próprio usuário, fora do repositório.
3. Ao medir FPS: `LARP_D3D12_DRED`, `LARP_D3D12_DEBUG`, `LARP_CARD_TIMES` e Tracy **desligados**. Rodadas de diagnóstico são separadas e não entram na tabela de FPS.
4. Driver, Windows, plano de energia, monitor e refresh sempre iguais. Overlays desligados, exceto a ferramenta de captura.
5. A/B na mesma sessão de máquina, alternado (A, B, A, B, A, B), **3 repetições válidas** por braço. Reportar a mediana e o intervalo (mín–máx).
6. **Um fator por vez** entre A e B. O resto fica idêntico e registrado.
7. **Rodada inválida** (registrar e repetir, sem descartar em silêncio): crash, alt-tab, captura sem o processo certo, janela útil incompleta, aviso de streaming sem memória fora do esperado, cache no estado errado.

## 3. Estado do cache

- **Frio**: `LARP_CACHE_DIR` **e** `LARP_PIPELINE_CACHE_DIR` novos e vazios. O cache de pipelines pode ficar em outro caminho (`docs/environment-variables.md:143`).
- **Aquecido**: cópia de uma pasta de referência restaurada **antes de cada tentativa**, criada pela mesma build (registrar o SHA de quem criou).
- Restaure **o mesmo save** (fora do repositório) antes de cada tentativa.

## 4. Captura (PresentMon)

- Ferramenta: **PresentMon console**, versão fixa e registrada (ex.: 2.x; [releases](https://github.com/GameTechDev/PresentMon/releases)). O comando fica igual em todas as rodadas, por exemplo:
  `PresentMon-<ver>-x64.exe --process_name larp.exe --output_file <arq>.csv --timed <s> --terminate_after_timed`
  (confira os nomes das opções na [documentação da versão usada](https://github.com/GameTechDev/PresentMon/blob/main/README-ConsoleApplication.md) e registre a linha exata).
- **Processo e swap chain**: filtrar por `larp.exe`. Se houver mais de uma swap chain, usar a de maior número de presents e registrar o endereço.
- **Janela útil**: descartar os primeiros 5 s após iniciar o trajeto. A janela é a duração fixa do cenário.
- **Frames do app vs gerados**: com FG, separar pelo campo `FrameType` (ou equivalente da versão) e reportar as duas taxas. As métricas de pacing usam os frames apresentados; as de CPU usam os frames do app.
- **Fórmulas** (aplicar sempre a mesma):
  - FPS médio = nº de frames / soma dos frametimes da janela.
  - **1% low** = 1000 / (média dos frametimes no percentil ≥ 99). **0,1% low** = idem com ≥ 99,9. Declare se usa a média do pior 1% (esta) ou 1000/p99.
  - P95/P99 = percentis do frametime (`MsBetweenPresents` ou `FrameTime` na v2).
  - Travamentos = frames > 100 ms e > 250 ms por minuto de janela útil.
- **GPU**: `MsGPUBusy` mede o tempo de trabalho ativo da GPU. **Não é a "espera pela GPU"** que o upstream registra (#4650). A espera e o tempo de preparação vêm da linha periódica do `play.log` (§5).

## 5. Telemetria do próprio larp (`play.log`)

| Linha | Onde no código | Uso |
|---|---|---|
| `<fps> fps, <ms> ms/frame (<cpu> ms preparing: copies ...; <gpu> ms on the GPU; ...), <draws> draws/frame; dropped per frame: <n> without a host pipeline (<m> being made) ...` | `crates/larp-gpu/src/host.rs:15227-15241` | atribuição CPU × GPU, pipelines faltando |
| `card memory, the system's count: the card's own in use X MB of a budget of Y MB, the PC's shared with the card in use Z MB of W MB` | `host.rs:2262-2269` | pressão de VRAM. A memória compartilhada inclui uploads normais e, sozinha, não indica despejo |
| commit do processo e do sistema | `host.rs:2357-2361` (`commit_fields`) | pressão de RAM (campos do Windows, `18b3472a`) |
| `<nome>: the title's upscaler context made ... runs=<provider>` | `crates/larp-gpu/src/fsr.rs:330-344` | **versão efetiva do FSR**; `runs=?` = inconclusivo |
| `FSR: overriding upscaler version (LARP_FSR_VERSION)` | `fsr.rs:287` | só registra o que foi **pedido** |
| `streamed memory: the title's pool budget lowered from N MB to M MB` | `crates/larp-gpu/src/pager.rs` (`lower_budget`) | orçamento de streaming efetivo |

Ferramentas do repositório (precisam de Python): `tools/measure` (manual: `tools/measure/ANALYZE.md`), `tools/frame-report`, `tools/queue-report`.

## 6. Cenários

Descreva os trajetos em texto (pontos de referência), sempre com o mesmo save.

| ID | Cenário | Janela | Estressa |
|---|---|---|---|
| A | **Partida a frio**: do início do processo até o controle liberado. Marcador principal: `pipelines: every queued one is made, the title gets its input`. **Marcador alternativo**, se essa linha não aparecer: o primeiro frame em que o personagem responde ao comando, anotado manualmente com o horário do `play.log` | até liberar | PSO, RAM, CPU |
| B | **Parado**, câmera fixa | 60 s | linha de base GPU |
| C | **Área movimentada**, a pé + carro, trânsito e pedestres | 120 s | CPU (draws), streaming |
| D | **Direção rápida** por região não visitada na sessão | 90 s | streaming, DirectStorage, VRAM |
| E | **Sessão longa** com roteiro fixo | 45–60 min | vazamentos, fragmentação, paginação |

Ensaios do ROADMAP P0: P0.2 (FSR automático vs `LARP_FSR_VERSION=3.1`, validado por `runs=`); P0.3 (um fator de pressão por vez; `--card-budget` como ensaio separado); P0.4 (atribuição do teto).

## 7. Procedimento por tentativa

1. Restaurar o save e o estado de cache (§3).
2. Reiniciar o PC na primeira tentativa da sessão e esperar 2 min ociosos. Nas seguintes, fechar o jogo e esperar 30 s.
3. Iniciar o PresentMon com o comando fixo. Iniciar o jogo (cenário A) ou o trajeto (B–E).
4. Executar o trajeto e encerrar a captura.
5. `larp.exe zip-logs`; guardar o zip, o CSV e uma nota de validade da rodada (fora do repositório; revisar os caminhos antes de compartilhar).

## 8. Tabela de resultados (preencher na RX 6600)

| Data | SHA fonte / SHA-256 exe | Cache | Cenário | Fator variado | Console | Saída | Upscaler/escala/`runs=` | FG | Cap | FPS médio (app/gerado) | 1% low | 0,1% low | P95 ms | P99 ms | Travam. >100 ms/min | ms CPU / ms GPU (`play.log`) | VRAM própria/budget; compart. (MB) | Commit proc./sist. | Válida? | Obs. |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| | | | A | | | | | | | | | | | | | | | | | |
| | | | B | | | | | | | | | | | | | | | | | |
| | | | C | | | | | | | | | | | | | | | | | |
| | | | D | | | | | | | | | | | | | | | | | |
| | | | E | | | | | | | | | | | | | | | | | |

## 9. Critério de aceitação de uma otimização

- A mediana de 1% low ou de P99 melhora além do intervalo entre repetições nos cenários afetados, **sem** piorar outro cenário além do intervalo.
- Sem novos crashes, travamentos ou artefatos (inspeção visual em B–D).
- Repetido numa segunda sessão ou por um segundo revisor ([AGENTS-RDNA2.md](../../AGENTS-RDNA2.md)).
