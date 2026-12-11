# Protocolo de benchmark — RX 6600 (8 GB) / 16 GB RAM

Objetivo: comparar builds e configurações de forma reproduzível. **Nenhum número foi medido ainda**; a tabela no fim está vazia de propósito.

## 1. Regras

1. Use só binários compilados a partir do código-fonte deste fork ([BUILD_GUIDE.md](BUILD_GUIDE.md)), com `--release`. Nunca a build `diag`/`diagnostics` nem binários de terceiros.
2. Use uma cópia legítima do jogo, do próprio usuário, fora do repositório. Nada do jogo vai para o git ou para relatórios (sem capturas de tela de conteúdo protegido em PRs públicos além do necessário).
3. Em toda medição de FPS: `LARP_D3D12_DRED`, `LARP_D3D12_DEBUG`, `LARP_CARD_TIMES` e Tracy **desligados**. Esses ficam para rodadas de diagnóstico, que são separadas.
4. Mesmo driver, mesmo Windows, mesmas opções de energia (Alto desempenho), mesmo monitor e refresh. Overlays desligados (Steam, Discord, Xbox Game Bar, Adrenalin) exceto a ferramenta de captura.
5. Feche navegadores e lançadores. Registre RAM livre e commit antes de iniciar.
6. Cada medição: **3 repetições** do mesmo trajeto. Reporte a mediana e o intervalo.
7. A/B sempre na mesma sessão de máquina (sem reiniciar entre A e B) e alternado (A, B, A, B, A, B).

## 2. Registrar sempre

- Commit do larp (`larp.exe --version` / primeira linha do `play.log`), SHA-256 do `larp.exe`.
- Driver AMD (versão), Windows (build), CPU, RAM (velocidade e XMP/EXPO), ReBAR/SAM (Adrenalin ou GPU-Z), PCIe (geração e lanes, via GPU-Z "Bus Interface").
- Perfil: `series-s`/`series-x`, resolução de saída, upscaler, escala, versão do FSR (linha do `play.log`), frame generation, `stream_budget`, `card_budget`, texture detail, opções RT.
- Estado do cache: **frio** (pasta `LARP_CACHE_DIR` nova) ou **aquecido** (depois de N sessões, com a versão do larp que o criou).
- Todas as variáveis `LARP_*` definidas.

## 3. Cenários e trajetos fixos

Defina os trajetos uma vez, descreva-os em texto (pontos de referência, não coordenadas de conteúdo protegido) e use sempre o mesmo save (fora do repositório).

| ID | Cenário | Duração | O que estressa |
|---|---|---|---|
| A | **Partida a frio**: da execução até o controle liberado (`pipelines: every queued one is made, the title gets its input`) | até liberar | compilação de PSO, RAM, CPU |
| B | **Parado** num ponto fixo, câmera fixa, 60 s | 60 s | linha de base GPU |
| C | **Área movimentada**: trajeto a pé + de carro por região com muito trânsito e pedestres | 120 s | CPU (draws), streaming |
| D | **Direção rápida** em linha reta por região não visitada na sessão | 90 s | streaming de texturas/modelos, DirectStorage, VRAM |
| E | **Sessão longa**: 45–60 min de jogo livre seguindo um roteiro fixo, captura contínua | 45–60 min | vazamentos, fragmentação, paginação, travamentos |

Variações obrigatórias para o P0 (ROADMAP): upscaler off vs FSR com `LARP_FSR_VERSION` vazio vs `3.1`; Series S vs X; saída 720p/1080p.

## 4. Métricas

| Métrica | Ferramenta | Observação |
|---|---|---|
| FPS médio, **1% low**, **0,1% low** | PresentMon 2.x (CSV) / OCAT | 1% low = média dos 1% piores frames ou p99 do frametime convertido; diga qual |
| Frametime **P95 / P99** (ms) | PresentMon (`MsBetweenPresents`) | |
| **Travamentos**: frames > 100 ms e > 250 ms (contagem por minuto) | PresentMon + script | marque o momento (carregamento, entrada em área) |
| Espera de GPU / "GPU busy" | PresentMon (`MsGPUBusy`/`MsGPUActive`, quando disponível) | se GPU busy ≈ frametime, limitado por GPU; se muito menor, CPU |
| Uso de GPU / CPU (%) | Radeon Software (Métricas) ou HWiNFO64, amostragem de 1 s | CPU por núcleo, não só total |
| **VRAM** dedicada e **compartilhada** | `play.log` (linhas de memória do larp: uso, budget, commit), HWiNFO "GPU D3D Memory Dedicated/Dynamic" | o uso compartilhado crescendo indica transbordo |
| **RAM** e **commit** do sistema | Gerenciador de Tarefas / HWiNFO; `play.log` (commit do processo e do sistema) | |
| Paginação | Monitor de Desempenho: `Memory\Pages/sec`, `Paging File\% Usage` | |
| Upscaler | `play.log`: versão do FSR, `upscaler: the settings' choice taken ...` | |
| Streaming | `play.log`: `streamed memory: the title's pool budget lowered from N MB to M MB`, avisos de streaming sem memória | |

Ferramentas do próprio repositório (Python, precisam de instalação): `tools/measure/analyze.py`, `tools/frame-report/frame_report.py`, `tools/queue-report/queue_timing.py`. Leia o README de cada uma antes de usar.

## 5. Procedimento

1. Reinicie o PC. Espere 2 min ociosos.
2. Para o cache frio: renomeie a pasta de cache. Para o aquecido: use a pasta de referência.
3. Inicie a captura (PresentMon) **antes** de iniciar o jogo no cenário A, e no início do trajeto nos demais.
4. Execute o trajeto. Pare a captura.
5. Rode `larp.exe zip-logs` e guarde o zip junto do CSV (fora do repositório; revise caminhos antes de compartilhar).
6. Preencha a tabela.

## 6. Tabela de resultados (preencher na RX 6600)

| Data | Commit | Cache | Cenário | Perfil (S/X) | Saída | Upscaler / escala / versão FSR | FG | FPS médio | 1% low | P95 ms | P99 ms | Travamentos >100 ms/min | GPU % | CPU % (máx. núcleo) | VRAM ded. / comp. (GB) | RAM / commit (GB) | Observações |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| | | | A | | | | | | | | | | | | | | |
| | | | B | | | | | | | | | | | | | | |
| | | | C | | | | | | | | | | | | | | |
| | | | D | | | | | | | | | | | | | | |
| | | | E | | | | | | | | | | | | | | |

## 7. Critério para aceitar uma otimização

- Melhora da mediana de 1% low ou de P99 maior que a variação entre repetições, nos cenários afetados, **sem** piorar outro cenário além da variação.
- Sem novos travamentos, crashes ou artefatos (inspeção visual nos cenários B–D).
- Resultado repetido por um segundo revisor ou numa segunda sessão ([AGENTS-RDNA2.md](../../AGENTS-RDNA2.md)).
