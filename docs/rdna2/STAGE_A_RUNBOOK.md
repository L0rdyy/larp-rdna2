# Roteiro da etapa A — Fase 1, na RX 6600

Base: `v1.3.1-amd-rc.4` (`2554c234e05ef6e748407c03727e47ebd8eebe6f`). Data: 2026-12-11. Status: **roteiro**, nada medido.

Este é o passo a passo da etapa A da [PHASE1_PROPOSAL](PHASE1_PROPOSAL.md) §2 (ensaios A1–A6), escrito para quem nunca rodou o larp. O protocolo de referência continua sendo o [BENCHMARKS](BENCHMARKS.md); este roteiro diz **como** cumpri-lo nesta máquina. **Nenhum número de desempenho é esperado ou sugerido aqui.** Os valores que aparecem (orçamentos, durações) são configurações ou agenda.

Quem executa: **o mantenedor (Pedro)**, na própria máquina (Ryzen 5 5500, RX 6600 8 GB, 16 GB, PCIe 3.0 x8, Windows 11). Os agentes não executam o `larp.exe` nem o jogo; eles analisam o que você entregar (§10).

Toda referência `arquivo:linha` é da RC4.

## Trilha mínima (comece por aqui)

O roteiro completo (§0–§11) leva cerca de 24 h 45 min. Esta trilha trata **primeiro** da pergunta P0 (*por que ligar o upscaling derruba o jogo para 7–8 FPS?*): verifica se a queda **se reproduz** e, se reproduzir, aponta o **próximo ensaio**; ela não demonstra a causa (TM.4, TM.5). Cabe em **1 ou 2 sessões, cerca de 4 h 15 min no total**, com uma única partida a frio. Combina o mínimo válido de três ensaios num cenário só:

- **A1:** linha de base no cenário C (área movimentada, o mais representativo do jogo normal);
- **A2:** upscaler do layer desligado × FSR;
- **A3:** FSR automático × `LARP_FSR_VERSION=3.1`, validado por `runs=3.1.x` efetivo.

O braço `base` é ao mesmo tempo a linha de base do A1, o braço R1 do A2 e o braço automático do A3. Por isso bastam **três braços**.

### TM.1 Decisões pendentes (responda numa linha antes de começar)

Primeiro, **anote as condições em que você viu os 7–8 FPS**, até onde lembrar: console, resolução, upscaler e escala do upscaler, cap de FPS, geração de quadros (FG), runtime do FSR (versão da pasta `fsr\`, se foi o oficial da AMD) e versão do larp. Use as condições originais que a tabela permite e registre os padrões adotados. Os três braços usam a RC4 de referência e FG desligada.

| Escolha | Justificativa | Alternativa | Recomendação |
|---|---|---|---|
| **Console** | Sem `--console`, o programa usaria o console do menu ou Series X (`apps/larp/src/main.rs:150-153`). Series S é a recomendação do upstream para 8 GB (`docs/recommended-settings.md:37`) | Series X. O mesmo documento relata 2 a 12 FPS com Series X em placas de 8 GB, ou seja, a queda para 7–8 FPS pode ter vindo daí | **O console com que você viu os 7–8 FPS.** Se não souber, Series S; Series X fica para o A4 |
| **Cap (`frame_rate`)** | O cap também define o **passo mínimo do relógio do jogo** (`crates/larp-game/src/settings.rs:386-396`): trocá-lo muda o que está sendo testado. `240` é o maior valor aceito e serve como cap alto comum, para o limite do jogo não esconder o limite real. A coluna `SyncInterval` do CSV registra o pedido de sincronia ao apresentar, que o driver pode não seguir | Deixar a chave ausente (padrão do título) | **O cap original, se souber.** Se não, **240**, como **condição do piloto** (anote que não é a do relato) |
| **Escala do upscaler (`upscaler_mode`)** | Com a chave ausente, a RC4 usa **performance (0,5)** (`crates/larp-game/src/settings.rs:102`, `crates/larp-hle/src/settings.rs:456`). O `r0` (upscaler do título) renderiza a 2/3 da saída, então `base` × `r0` muda o provider **e** a escala | `quality` (0,667), próxima da escala do `r0` | **A escala original, se souber.** Se não, chave ausente (0,5). Em todo caso, anote a escala aplicada e o `max_render=` da linha do contexto (§7) |
| **Saída (`resolution`)** | A resolução da saída muda o tamanho dos alvos de renderização e o custo do upscaling | Usar 1920×1080 como condição padrão do piloto | A saída original, se conhecida. Caso contrário, **1920×1080** |
| **FG (`frame_generation`)** | Na RC4, a geração depende do upscaling do layer (`docs/environment-variables.md:80`). Com FG desligada, os três braços medem apenas quadros renderizados pelo app | Se o relato usava FG ligada, a reprodução dessa condição exige um ensaio separado | **off** nos três braços |
| **`--card-budget 6144`** (só A4, fora desta trilha) | **Sonda condicional.** O layer usa o menor entre o pedido e o budget do sistema (`crates/larp-gpu/src/cardmem.rs:95-102`): 6144 só cria pressão se o budget do sistema, visto na linha `card memory` do `base`, estiver **acima** dele. O orçamento automático de streaming cai junto: um terço de `min(budget do processo limitado, VRAM física)`, alinhado (`crates/larp-gpu/src/pager.rs:168-188`) | 7168 (pressão menor) ou 5120 (maior, com risco de faltar memória para o streaming) | **6144 se o budget do sistema no `base` for maior**; senão, cerca de 3/4 do budget visto. Decidir de vez só antes do A4 |
| **`--stream-budget 3072`** (só A4, fora desta trilha) | **Sonda condicional.** Fica acima do automático desta placa (no máximo 1/3 de 8 GiB), então eleva o teto em relação a ele, **desde que o orçamento do título seja maior que 3072**: o layer só reduz e, com um pedido maior ou igual ao do título, avisa `the budget asked for (...) is not below the title's, which stays` e mantém o do título (`crates/larp-gpu/src/pager.rs:236-262`) | 3584, mais perto do orçamento do título. Um valor muito abaixo do automático pode deixar o streaming sem memória (`docs/setup-and-quickstart.md:80`), o que não proíbe todo valor abaixo dele | **3072**, se o título pedir mais que isso (confira na linha `pool budget lowered` do `base`) |
| **Runtime do FSR** | O SDK v2.4.0 é oficial da AMD e oferece FSR 4.1.2 nas RX 6000 e FSR 3.1.6, então o A3 compara duas versões reais | O runtime oficial com que você viu a queda, se souber a versão: ele reproduz o relato. Pacotes de terceiros, não | **O runtime original, se oficial e conhecido.** Se não, **v2.4.0**, anotando que a troca muda o que está sendo testado |

Responda copiando e ajustando esta linha (no PR ou para o coordenador). Marque cada valor como `original` (o do relato) ou `padrao` (escolha do piloto):

```text
Decisões: console=series-s (padrao); resolution=1920x1080 (padrao); frame_rate=240 (padrao); upscaler_mode=ausente (padrao); fg=off (fixo); fg_original=desconhecida; fsr=2.4.0 (padrao); card_budget=6144; stream_budget=3072
```

Se TM.1 fixar a resolução, o cap ou a escala originais, ajuste as chaves correspondentes em `config\base\settings.ini` e `config\r0\settings.ini` (§2.8) antes da preparação. As duas configurações só podem diferir em `upscaler` e ambas usam `frame_generation = off`.

### TM.2 Desenho

| Item | Escolha | Por quê |
|---|---|---|
| Cenário | **C**, janela de 120 s (§5) | Une GPU, CPU e streaming, como no jogo normal. B (parado) isola melhor a GPU, mas não mostra pressão que só aparece com movimento |
| Braços | `r0` (`upscaler = off`), `base` (`upscaler = fsr`), `fsr31` (`base` + `LARP_FSR_VERSION=3.1`) | Os três contrastes P0 com o menor número de braços |
| Repetições | **3 tentativas válidas por braço** (9 no total), em quadrado latino: volta 1 `r0, base, fsr31`; volta 2 `base, fsr31, r0`; volta 3 `fsr31, r0, base` | Cada braço passa uma vez por cada posição da volta, o que espalha aquecimento da máquina e deriva ao longo da sessão. **Limite:** a ordem é fixa, então o predecessor imediato se repete (`base` vem depois de `r0` em duas voltas, `fsr31` depois de `base`, `r0` depois de `fsr31`); um efeito de transição fica confundido com o braço |
| Leitura | **Descritiva:** mediana e intervalo (mín–máx) por braço. Intervalos **sem sobreposição** = diferença observada neste piloto. Intervalos **sobrepostos** = **inconclusivo** (não "sem efeito"): faça mais 2 tentativas por braço (n = 5) | Não há teste de significância neste desenho: blocos com ordem fixa e decisão por qualquer uma de várias métricas não sustentam um p-valor. O resumo só conta as tentativas válidas (§11) |
| Referências de cache | `base`, `r0` e `fsr31`, todas derivadas de **uma única** partida a frio (TM.3) | Uma partida a frio por referência custaria mais 1 h 30 min. Cada referência recebe o mesmo histórico (partida a frio + trajeto comum) mais uma passagem própria, com o ambiente do seu braço, então os três braços ficam no mesmo estado. O manifesto fica ligado, como no protocolo |
| Nome dos arquivos | `<data>_A0_C_<braço>_r<n>` (`A0` = trilha mínima) | Mantém o padrão do analisador (§11) |

### TM.3 Passo a passo

**Sessão 1: preparação (cerca de 2 h 35 min, incluindo 45 min reservados para a partida a frio)**

1. §2.1 a §2.5 inteiros: pastas, pacote de teste com hashes, PresentMon, máquina e `ambiente.txt`. Cole os blocos 1, 2 e 3 de §3, no console decidido em TM.1. Cerca de 1 h.
2. Crie `config\base\settings.ini` e `config\r0\settings.ini` (§2.8).
3. **Partida a frio comum**, que também é a conferência de §2.6. Ela exige uma **área nova**: `Assert-AreaNova` (bloco 2) falha se `P:\larp-bench\work` ou `P:\larp-bench\ref` tiverem qualquer conteúdo (cache, saves, configurações de uma passagem anterior) e só então cria as pastas vazias. Se falhar, não apague nada: renomeie as duas pastas (por exemplo, `Rename-Item P:\larp-bench\work work-antigo-1` e `Rename-Item P:\larp-bench\ref ref-antigo-1`) e rode de novo.
   ```powershell
   Assert-AreaNova -Ref comum
   Start-Larp -Stem conferencia -Ref comum -Opcoes '<console>'
   ```
   Espere a compilação, confira o log (§2.6, passo 3), anote o id do título (passo 4) e o tempo da partida a frio (passo 5). No mesmo jogo, vá até o início do trajeto C, **salve** e faça o trajeto C uma vez. Saia.
4. Guarde os dados e o cache comum. `Copy-Espelho` (bloco 2) só aceita destinos em `work\` e `ref\`, recusa junções, **para** se o `robocopy` falhar e confere número de arquivos e bytes da cópia:
   ```powershell
   Copy-Espelho "$Bench\work\data" "$Bench\ref\data"
   Remove-Item "$Bench\ref\data\$TitleId\menu_style.ini" -ErrorAction SilentlyContinue
   Copy-Espelho "$Bench\work\cache-comum" "$Bench\ref\cache-comum"
   ```
5. **Uma passagem própria por braço** (cerca de 12 min cada), **igual nos três**: mesmo ponto de partida (o cache comum e os dados guardados), carregar o save C, fazer o trajeto C **uma vez**, sair pelo menu. Anote a duração de cada passagem (início em `logs\aquecimento-<braço>.inicio-utc.txt`, fim pelo relógio); se uma passagem durar mais de 2 min a mais ou a menos que as outras, refaça-a.

   | Braço | Comando |
   |---|---|
   | `base` | `Start-Larp -Stem aquecimento-base -Ref base -Opcoes '<console>'` |
   | `r0` | `Start-Larp -Stem aquecimento-r0 -Ref r0 -Opcoes '<console>'` |
   | `fsr31` | `Start-Larp -Stem aquecimento-fsr31 -Ref fsr31 -Opcoes '<console>' -Vars @{ LARP_FSR_VERSION = '3.1' }` |

   ```powershell
   $b = 'base'; $cfg = 'base'   # depois: $b='r0'; $cfg='r0'   e   $b='fsr31'; $cfg='base'
   Restore-Tentativa -Config $cfg -Ref $b -Origem comum   # cache comum no caminho do braço, conferido
   # agora o Start-Larp do braço (tabela acima); jogue o trajeto C e saia
   Copy-Espelho "$Bench\work\cache-$b" "$Bench\ref\cache-$b"
   ```
   Nesta passagem, a linha `pipeline warm manifest: made under another build ...` é **esperada**, inclusive no `base`: o caminho do diretório de blobs entra na identidade (de `cache-comum` para `cache-<braço>`) e, no `fsr31`, `LARP_FSR_VERSION` também ([RC4, `manifest.rs:173-220`](https://github.com/L0rdyy/larp-rdna2/blob/2554c234e05ef6e748407c03727e47ebd8eebe6f/crates/larp-gpu/src/pipeline/manifest.rs#L173-L220)). O manifesto é reescrito com a identidade do braço, e o que falta é compilado durante a passagem. Nas medições ele tem de aparecer como `loaded`.
6. `<console>` é `--console series-s` ou `--console series-x`, conforme TM.1, e é o mesmo nos três braços.
7. **Antes das medições**, confira cada referência: `Restore-Tentativa` recusa uma referência sem `warm-manifest-v1.bin` e confere arquivos e bytes de cada restauração. O `loaded` só prova a identidade do manifesto, não que todos os blobs estão lá nem que nada compila no trecho medido; por isso, em cada tentativa, `Show-Conferencia` também mostra `created_without_blob` e `shader_cache_misses` da linha `every queued one is made` e as linhas periódicas com pipelines sendo feitos (§7).

**Sessão 2: medição (cerca de 1 h 40 min)**

Reinicie, espere 2 min, cole os blocos 1–3 e gere o `ambiente.txt`. Faça as 9 tentativas na ordem do quadrado latino (TM.2), cada uma pelo procedimento de §4 (cenários B–E), com:

| Braço | `Restore-Tentativa` | `Start-Larp` |
|---|---|---|
| `r0` | `-Config r0 -Ref r0` | `-Ref r0 -Opcoes '<console>'` |
| `base` | `-Config base -Ref base` | `-Ref base -Opcoes '<console>'` |
| `fsr31` | `-Config base -Ref fsr31` | `-Ref fsr31 -Opcoes '<console>' -Vars @{ LARP_FSR_VERSION = '3.1' }` |

Captura: `Start-Captura -Stem '<data>_A0_C_<braço>_r<n>' -Segundos 120`. Tentativa inválida (§8) não conta: anote-a e refaça-a **logo em seguida, na mesma posição da volta**, antes do próximo braço, com o próximo `r<n>`; assim a ordem do quadrado latino não muda. Se o mesmo braço invalidar duas vezes seguidas, pare e avise o coordenador. Crash: siga A6 (§6).

**Validação de cada tentativa** (`Show-Conferencia`, §7): manifesto `loaded` nos três braços; `r0` **sem** a linha `the title's upscaler context made`; `base` com `runs=<provider>`; `fsr31` com `FSR: overriding upscaler version (LARP_FSR_VERSION) ... selected=3.1.<x>` **e** `runs=` com a versão 3.1.x, diferente do `runs=` do `base`. O `selected=` só confirma o pedido; o que rodou é o `runs=`. Anote o `runs=` e o `max_render=` de cada tentativa: eles têm de ser iguais em todas as tentativas do mesmo braço. Se o `fsr31` não mostrar a linha do override, não mostrar `runs=3.1.x` ou mostrar o mesmo `runs=` do `base`, o contraste A3 é inconclusivo. Os contrastes A1 e A2 continuam valendo.

**Entrega:** como em §10, com a linha de decisões de TM.1 em `P:\larp-bench\<data>\decisoes.txt` (fora do `anotacoes.csv`, que precisa começar pelo cabeçalho de §9). Resumo por braço, só com as tentativas válidas (§11):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\analyze-presentmon.ps1 "P:\larp-bench\<data>\csv\*_A0_C_*.csv" -Anotacoes "P:\larp-bench\<data>\anotacoes.csv" -Summary '-CaptureUtcOffset:-03:00'
```

Substitua `-03:00` pelo `fuso_captura` do `ambiente.txt` da sessão, mantendo o argumento unido (§11).

### TM.4 O que cada resultado leva a fazer

A trilha responde a duas perguntas, nesta ordem:

1. **Magnitude.** O FPS exibido do `base` (mediana e intervalo) fica na faixa do relato, 7–8 FPS, com as condições de TM.1?
2. **Queda ao ligar.** Se o `base` está nessa faixa, veja se todo o intervalo de FPS exibido de `base` fica abaixo do intervalo de `r0`. Só esse contraste direcional reproduz a queda ao ligar nas condições do piloto. Use o contraste com `fsr31` para orientar o diagnóstico.

Regras de leitura:

- "Diferença" = intervalos de FPS exibido sem sobreposição (TM.2). Sobreposição é **inconclusiva**.
- Uma diferença **só de pacing** (1% low, P99, travamentos) com FPS exibido parecido **não reproduz** a queda para 7–8 FPS. Anote como achado separado.
- `base` × `r0` muda o provider **e** a escala de renderização (2/3 no `r0` contra a escala de TM.1 no `base`). A diferença é do conjunto "upscaler do layer + escala", não do FSR isolado.
- `base` × `fsr31` só indica efeito do **provider** se o `runs=` for conhecido (não `?`), **diferente** entre os braços e **igual** em todas as tentativas de cada braço, com `runs=3.1.x` efetivo no `fsr31`. O `selected=` da linha do override só confirma o pedido.
- As linhas do `play.log` são **indícios**, não prova de causa exclusiva, e a falta delas não prova ausência de pressão:
  - **espera de GPU:** `<gpu> ms on the GPU` na linha periódica;
  - **CPU:** `<cpu> ms preparing`;
  - **VRAM:** linha `card memory`, com o uso próprio (LOCAL) contra o budget e o compartilhado (NON_LOCAL);
  - **colapso:** aviso `session watch: frames wait for the GPU ... times the run's best minute`.

| Resultado | Leitura (vale para este piloto) | Próximo passo |
|---|---|---|
| `base` fora da faixa do relato | A magnitude ficou sem reprodução nestas condições | Pause P0.2/P0.3 e revise A2 ([PHASE1_PROPOSAL](PHASE1_PROPOSAL.md)). Confira console, saída, cap, escala e runtime originais antes de repetir |
| `base` na faixa e intervalos de `base` e `r0` sobrepostos | Magnitude observada no `base`, contraste inconclusivo. Registre ambos em 7–8 FPS somente se os dois intervalos estiverem nessa faixa | Complete as repetições de TM.2 antes de atribuir a queda ao A2 |
| `base` na faixa e intervalo de `r0` abaixo do de `base` | Diferença na direção oposta à do relato | Revise as condições de reprodução antes dos ensaios de causa |
| Reproduziu, `base` < `r0`, `fsr31` acima do `base` sem sobreposição, `runs=` válidos (regra acima) | Indício de efeito do **provider** (versão automática × 3.1.x) no conjunto testado | **Perfil**, sem código: recomendar `LARP_FSR_VERSION=3.1` no perfil RX 6600 (ROADMAP P1.3). Mudar o padrão por placa só com dados de mais placas |
| Reproduziu, `base` < `r0`, `fsr31` entre `base` e `r0` | Benefício **parcial** do pin no piloto; não separa causas | Perfil (FSR 3.1) como hipótese **e** A4 |
| Reproduziu, `base` < `r0`, `fsr31` ≈ `base`, com LOCAL perto do budget, NON_LOCAL subindo ou o aviso de colapso | Indícios de **pressão de VRAM** com o FSR ligado, nas duas versões | **A4** (720p, Series X, `--card-budget`, `--stream-budget`) e depois B1–B3 da etapa B |
| Reproduziu, `base` < `r0`, `fsr31` ≈ `base`, sem esses indícios, espera de GPU alta e estável | Indício de custo do **caminho do upscaling** no layer, nas duas versões | **A5/P0.4** no cenário C e investigação de `state.after_foreign` (ROADMAP P3.6). A4 depois |
| Reproduziu, com o tempo de preparação (CPU) dominando e a espera de GPU baixa | Indício de gargalo de **CPU/submissão** | ROADMAP **P2**, fora da Fase 1 |
| `runs=` ausente, `?`, igual nos dois braços FSR ou sem `3.1.x` no `fsr31` | Contraste A3 **inconclusivo**; A1 e A2 continuam valendo | Confira o pacote `fsr\` (§2.2) e refaça só o `fsr31` |
| Algum braço crasha mais | Estabilidade | **A6** com DRED (§6) e B6 |

O relatório da trilha diz, para cada condição de TM.1, se ela foi a **original** ou o **padrão** do piloto.

### TM.5 O que esta trilha NÃO permite concluir

- Nada sobre **partida a frio, PSO e RAM/commit**: os cenários A, D e E não são medidos, então A5 e B4/B5 ficam sem dados.
- Nada sobre **streaming em direção rápida** (D) nem sobre **vazamentos e fragmentação** em sessão longa (E).
- Nada sobre **quais fatores de memória** pesam: resolução, console e orçamentos (A4) não variam. Mesmo com indícios de pressão de VRAM, a trilha só aponta que o A4 é necessário.
- Nada sobre **outros cenários**: B e D podem se comportar diferente de C.
- Nada **estatístico**: não há p-valor. Os intervalos são descritivos, com 3 tentativas só diferenças maiores que a dispersão aparecem, e a ordem fixa deixa o predecessor de cada braço sistemático. Intervalos sobrepostos não são "sem efeito", são inconclusivos.
- Nada sobre o **FSR isolado** no contraste `base` × `r0`: ele também muda a escala de renderização.
- Nada sobre **causa exclusiva**: espera de GPU, NON_LOCAL e o aviso de colapso são indícios.
- Nada sobre o **relato original** nas condições que ficaram no padrão do piloto (cap 240, escala padrão, runtime v2.4.0 no lugar de outro).
- Nada sobre **outras versões do FSR** além da automática e da 3.1.x, nem sobre **outros runtimes**.
- Nada sobre **reprodutibilidade**: uma sessão, uma máquina. O critério de aceite de BENCHMARKS §9 pede uma segunda sessão ou um segundo revisor.
- Nenhuma **mudança de código** pode ser aceita com esta trilha. Ela só escolhe o próximo ensaio.

## 0. Resumo: o que fazer e quanto tempo leva (roteiro completo)

| Sessão | O que é | Rodadas | Tempo estimado |
|---|---|---|---|
| S0 | Preparação única (§2): pacote de teste, PresentMon, máquina, saves, trajetos, referência de cache `base` | — | 2 h 15 min + 2 partidas a frio (conferência e referência `base`) |
| S1 | A1: cenário A (3× a frio) e cenários B, C, D (3× cada) | 12 | 1 h 45 min + 3 partidas a frio |
| S2 | A1: cenário E (3× 50 min) | 3 | 3 h |
| S3 | A2: upscaler off × FSR, cenários B, C, D | 18 | 3 h 10 min + 1 partida a frio (referência `r0`) |
| — | **Pausa obrigatória:** entregue S1–S3. Se A2 **não** reproduzir a queda, P0.2/P0.3 voltam para revisão ([PHASE1_PROPOSAL](PHASE1_PROPOSAL.md) §2, A2) e você só segue com S4–S6 depois da resposta | — | — |
| S4 | A3: FSR automático × `LARP_FSR_VERSION=3.1`, cenários B e C | 12 | 2 h 15 min + 1 partida a frio (referência `fsr31`) |
| S5 | A4: pressão de memória, 5 braços em rodízio, cenário C | 15 | 3 h 5 min + 2 partidas a frio (referências `720p` e `seriesx`) |
| S6 | A4: os mesmos 5 braços, cenário D | 15 | 2 h 30 min |
| — | A5 e A6 | 0 (usam os dados de S1–S6) + repetições de diagnóstico se houver crash | 10 min por crash |

**Total: cerca de 18 h, mais 9 partidas a frio, em 7 sessões.** O tempo de uma partida a frio (compilar todos os pipelines com o cache vazio) **não é conhecido nesta máquina**. Para agendar, reserve 45 min por partida a frio (valor de agenda, não expectativa); com essa reserva o total fica em torno de **24 h 45 min**. Depois da primeira partida a frio (S0), recalcule com o tempo real.

Hipóteses do cálculo: cada rodada de B–E custa a janela medida mais 8 min (restaurar cache e dados, abrir o jogo com cache aquecido, carregar o save, conferir o log, salvar arquivos); cada referência aquecida custa uma partida a frio mais 15 min (trajeto de aquecimento e cópia); cada partida a frio do cenário A custa mais 5 min de restauração e arquivos; cada sessão começa com um reinício e 2 min de espera.

## 1. Regras de ouro

1. Só o `larp.exe` da build de referência (§2.2). Nunca binários de forks, issues ou pacotes de terceiros. Cópia legítima do jogo, sua, fora do repositório.
2. **Um fator por vez.** Entre dois braços de um ensaio, só muda o que a tabela do ensaio manda mudar.
3. **Não abra o F10 (menu do larp) nem o F9 (painel) nas sessões de medição**, e não mude opções no menu do próprio jogo. As opções vêm dos arquivos de cada braço (§2.8).
4. Sem alt-tab durante a captura. A captura começa por tecla de atalho (§4), não clicando na janela do PresentMon.
5. Rodada que não cumpre o protocolo é **inválida**: anote o motivo (§8) e repita. Nada é descartado em silêncio.
6. Crash, travamento ou *device removed* não é só rodada inválida: conta como resultado de estabilidade do braço (A6).
7. Medição com FPS: `LARP_D3D12_DRED`, `LARP_D3D12_DEBUG`, `LARP_CARD_TIMES` e Tracy desligados. O bloco de sessão (§3) limpa as variáveis herdadas.

## 2. Preparação única (S0)

### 2.1 Pastas

Crie esta estrutura (tudo em P:, fora do repositório):

```powershell
New-Item -ItemType Directory -Force P:\larp-bench\tools, P:\larp-bench\pkg\bin\D3D12, P:\larp-bench\pkg\bin\fsr, P:\larp-bench\pkg\logs, P:\larp-bench\config, P:\larp-bench\ref, P:\larp-bench\work, P:\larp-bench\dl | Out-Null
```

| Pasta | Conteúdo |
|---|---|
| `P:\larp-bench\pkg\` | o **pacote de teste** (raiz): `bin\larp.exe`, `bin\D3D12\`, `bin\fsr\`, `logs\` |
| `P:\larp-bench\tools\` | PresentMon |
| `P:\larp-bench\dl\` | downloads originais (um subdiretório novo e vazio por download) |
| `P:\larp-bench\config\<braço>\` | `settings.ini` de cada braço (§2.8) |
| `P:\larp-bench\ref\data\` | referência dos dados do título: saves e armazenamento local (§2.7) |
| `P:\larp-bench\ref\cache-<ref>\` | referências de cache aquecidas, uma por braço (§2.9) |
| `P:\larp-bench\work\data\` | `LARP_DATA_DIR` de trabalho, restaurado antes de cada rodada |
| `P:\larp-bench\work\cache-<ref>\` | `LARP_CACHE_DIR` de trabalho de cada referência, sempre no mesmo caminho |
| `P:\larp-bench\<data>\` | o que cada sessão produz (`csv\`, `logs\`, `zip\`, anotações); `<data>` = `aaaa-mm-dd` |

### 2.2 Pacote de teste e identidade do binário

1. **Binário.** Copie a build de referência e confira o hash:
   ```powershell
   Copy-Item P:\larp-build\target\release\larp.exe P:\larp-bench\pkg\bin\larp.exe
   (Get-FileHash P:\larp-bench\pkg\bin\larp.exe -Algorithm SHA256).Hash
   # tem de ser 0D6F00101B8894D278F3053086C03633C3ACB26AB3324B5D0E95881F41543E0A
   git -C P:\larp-build\rc4-src rev-parse HEAD      # tem de ser 2554c234e05ef6e748407c03727e47ebd8eebe6f
   git -C P:\larp-build\rc4-src status --porcelain   # tem de sair vazio
   ```
   O `zip-logs` procura `logs\` na pasta **acima** de `bin\` (`apps/larp/src/ziplogs.rs:629-632`), por isso o exe fica em `pkg\bin\`.
**Pacote limpo.** `pkg\bin\D3D12\` e `pkg\bin\fsr\` começam vazias e recebem só os arquivos abaixo. Se já tiverem algo (de uma tentativa anterior), não misture: renomeie `P:\larp-bench\pkg` (por exemplo, `pkg-antigo-1`), recrie as pastas de §2.1 e recomece por este passo. Cada download vai para uma pasta **nova e vazia** em `P:\larp-bench\dl\`.

2. **Agility SDK 1.620** (Microsoft, nuget.org). Baixe no navegador `https://www.nuget.org/api/v2/package/Microsoft.Direct3D.D3D12/1.620.2` para `P:\larp-bench\dl\agility\` e extraia só as duas DLLs (`apps/larp/src/agility.rs:11-13`):
   ```powershell
   $n = Get-ChildItem P:\larp-bench\dl\agility\*.nupkg | Select-Object -First 1
   Copy-Item $n.FullName P:\larp-bench\dl\agility\pkg.zip
   Expand-Archive P:\larp-bench\dl\agility\pkg.zip P:\larp-bench\dl\agility\x   # falha se x já existir: use uma pasta nova
   Copy-Item P:\larp-bench\dl\agility\x\build\native\bin\x64\D3D12Core.dll, P:\larp-bench\dl\agility\x\build\native\bin\x64\d3d12SDKLayers.dll P:\larp-bench\pkg\bin\D3D12\
   Get-ChildItem P:\larp-bench\pkg\bin\D3D12\*.dll | ForEach-Object { $_.Name; $_.VersionInfo.FileVersion; (Get-FileHash $_.FullName).Hash; (Get-AuthenticodeSignature $_.FullName).Status }
   ```
   A versão do `D3D12Core.dll` tem de ser `1.620.x`; a assinatura, `Valid`, da Microsoft (conferida no passo 3 por `Test-PacoteDll`).
3. **Runtime do FSR** (AMD, oficial). Use o runtime oficial escolhido em TM.1. Para o padrão [FSR SDK v2.4.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases/tag/v2.4.0), que oferece FSR Upscaling 4.1.2 na RX 6000 e 3.1.6, obtenha as DLLs da pasta `Kits/FidelityFX/signedbin` dessa tag. Se escolheu outra versão oficial, use os artefatos assinados da tag correspondente. Guarde `amd_fidelityfx_loader_dx12.dll`, `amd_fidelityfx_upscaler_dx12.dll` e `amd_fidelityfx_framegeneration_dx12.dll` em `P:\larp-bench\dl\fsr\` e copie para `P:\larp-bench\pkg\bin\fsr\` (pasta padrão, `docs/environment-variables.md:97`). Se a versão escolhida tiver outro layout, confira a compatibilidade com a RC4 antes de prosseguir.
   Depois, cole os blocos 1 e 2 de §3 (o `<id>` ainda pode ficar como está) e confira o pacote inteiro:
   ```powershell
   Test-PacoteDll
   Get-FileHash P:\larp-bench\pkg\bin\D3D12\*.dll, P:\larp-bench\pkg\bin\fsr\*.dll -Algorithm SHA256 | Format-Table Hash, Path -AutoSize
   ```
   `Test-PacoteDll` (bloco 2) **para com erro** se faltar uma das cinco DLLs, se houver qualquer outra DLL em `pkg\bin\` ou arquivo estranho em `D3D12\`/`fsr\`, se houver junção, se a assinatura de alguma não for `Valid` ou se o editor não for o esperado: Microsoft (`CN=Microsoft Corporation, ... O=Microsoft Corporation`) para as do Agility e AMD (`CN=Advanced Micro Devices, O=Advanced Micro Devices`, como no `amd_fidelityfx_loader_dx12.dll` da v2.4.0, certificado emitido pela Sectigo) para as do FSR. Uma DLL de driver assinada pelo `Microsoft Windows Hardware Compatibility Publisher` não passa como Agility. `SignerCertificate.Subject` sozinho não basta: ele mostra o certificado apresentado mesmo quando a validação falha. `Start-Larp` chama `Test-PacoteDll` antes de toda execução. **O mesmo runtime vale para toda a etapa A.** Se usar outro runtime oficial, registre versão e hashes e não troque mais.
4. **Shaders de substituição.** O roteiro usa `LARP_SHADER_REPLACE=P:\larp-build\rc4-src\target\shader-replace` (BUILD_GUIDE §3). Registre o inventário uma vez (comando de BENCHMARKS §1), salvando em `P:\larp-bench\shader-replace.sha256.txt`.

### 2.3 PresentMon 2.3.1

1. Baixe pelo navegador, da página oficial `https://github.com/GameTechDev/PresentMon/releases/tag/v2.3.1`, o arquivo `PresentMon-2.3.1-x64.exe` para `P:\larp-bench\tools\`.
2. Confira o hash com o digest publicado na release:
   ```powershell
   (Get-FileHash P:\larp-bench\tools\PresentMon-2.3.1-x64.exe -Algorithm SHA256).Hash
   # tem de ser 364E5D98D4D134BD54DD25C22ED2CA2F4883F8BC3ED6502BEE0C151E3436D30C
   (Get-AuthenticodeSignature P:\larp-bench\tools\PresentMon-2.3.1-x64.exe).Status
   ```
   Hash diferente: apague o arquivo e não use.
3. O PresentMon precisa de privilégio de administrador: ele roda sempre numa **janela do PowerShell aberta como administrador** (o larp roda em outra janela, normal).

### 2.4 Máquina

Faça uma vez e confira no início de cada sessão:

1. **Driver AMD:** não atualize durante a etapa A. Registre a versão do Adrenalin (Adrenalin → Sistema) e a do driver (`32.0.21045.29003` em 2026-12-11, HANDOFF §3; o comando de §2.5 registra).
2. **Plano de energia:** escolha um e mantenha em todas as sessões. Registre com `powercfg /getactivescheme`.
3. **Adrenalin, perfil global** (ou um perfil de `larp.exe`): Radeon Chill, Radeon Boost, Anti-Lag, Radeon Super Resolution, Image Sharpening, Enhanced Sync e Frame Rate Target Control **desligados**; sobreposição de métricas, gravação e Instant Replay **desligados**. Anote qualquer item que não puder desligar.
4. **Windows:** Xbox Game Bar e "Gravar o que aconteceu" desligados; modo Não Perturbe ligado; Windows Update pausado durante a etapa; OneDrive e outras sincronizações pausados; nenhuma verificação antivírus agendada nas sessões. Registre o estado do agendamento de GPU acelerado por hardware (§2.5).
5. **Apps em segundo plano:** feche navegador, Discord, Steam, launchers e qualquer overlay. Fica só o que este roteiro usa (duas janelas do PowerShell).
6. **Monitor:** mesma resolução, taxa de atualização e FreeSync em todas as sessões. Registre os três.
7. **Limite de FPS:** nenhum limitador externo (driver, Chill, RTSS). O limite do título fica fixo no `frame_rate` decidido em TM.1, igual no `settings.ini` de todos os braços (§2.8): o cap original, se conhecido; senão `240`, o maior valor que o título aceita, como **condição do piloto**. O `frame_rate` também define o passo mínimo do relógio do jogo (`crates/larp-game/src/settings.rs:386-396`), por isso ele não muda no meio da etapa. A coluna `SyncInterval` do CSV registra o **pedido** de sincronia do título ao apresentar, que o driver pode não seguir.
8. **ReBAR/SAM e PCIe:** registre se o Smart Access Memory está ligado e o barramento (Adrenalin → Sistema → Detalhes do hardware).

### 2.5 Registro do ambiente

No início de **cada** sessão, depois de colar o bloco 1 de §3 (ele define `$Out`), rode:

```powershell
& {
  'data: ' + (Get-Date -Format o)
  'fuso_captura: ' + (Get-Date).ToString('zzz')   # -CaptureUtcOffset da análise dos CSVs (§11)
  'fonte: ' + (git -C P:\larp-build\rc4-src rev-parse HEAD)
  'fonte limpo: ' + [string]::IsNullOrEmpty((git -C P:\larp-build\rc4-src status --porcelain))
  Get-FileHash P:\larp-bench\pkg\bin\larp.exe, P:\larp-bench\pkg\bin\D3D12\*.dll, P:\larp-bench\pkg\bin\fsr\*.dll -Algorithm SHA256 | Format-Table Hash, Path -AutoSize | Out-String -Width 300
  Get-CimInstance Win32_VideoController | Format-List Name, DriverVersion, DriverDate, CurrentHorizontalResolution, CurrentVerticalResolution, CurrentRefreshRate
  Get-CimInstance Win32_Processor | Format-List Name
  Get-CimInstance Win32_PhysicalMemory | Format-Table Capacity, Speed, ConfiguredClockSpeed -AutoSize
  $v = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'; 'Windows: ' + $v.DisplayVersion + ' build ' + $v.CurrentBuild + '.' + $v.UBR
  powercfg /getactivescheme
  'HwSchMode (2 = HAGS ligado): ' + (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -ErrorAction SilentlyContinue).HwSchMode
  'PresentMon: ' + (Get-FileHash P:\larp-bench\tools\PresentMon-2.3.1-x64.exe).Hash
  'DLLs (assinatura e editor):'; Test-PacoteDll
} | Out-File -Encoding utf8 "$Out\ambiente.txt"
```

Acrescente à mão, no fim do arquivo: versão do Adrenalin, estado de SAM, barramento, FreeSync, plano de energia escolhido e qualquer item de §2.4 que não ficou como pedido.

### 2.6 Primeira execução de conferência (não é medição)

1. Abra o PowerShell normal e cole os blocos 1 e 2 de §3. Ainda não há `$TitleId`: deixe `<id>` como está.
2. Rode o jogo uma vez com cache vazio, só para conferir o pacote:
   ```powershell
   Assert-AreaNova -Ref base   # falha se work ou ref tiverem conteúdo; renomeie-as, não apague
   Start-Larp -Stem conferencia -Ref base
   ```
   Na primeira partida, **o teclado, o mouse e o controle ficam bloqueados** até o contador de compilação no topo da janela chegar a 100% (`docs/setup-and-quickstart.md:89-95`). Depois aparece uma tela parada que espera Enter/Start: é normal.
3. Ao chegar ao menu do jogo, saia. Confira o log com `Show-Conferencia P:\larp-bench\pkg\logs\play.log` (bloco 2):
   - `larp           build ... commit 2554c234e05e` (o commit da build);
   - `exe            larp.exe 20803072 bytes, SHA-256 0d6f0010...` (o hash do exe);
   - **nenhuma** linha `D3D12 runtime: asking Windows ...` (se houver, o Agility não está certo: volte a §2.2). Ela aparece sem o `D3D12Core.dll` ao lado do exe, com outra versão da DLL e também com `LARP_AGILITY=0` (`apps/larp/src/agility.rs:30-51`); o bloco 1 limpa as variáveis `LARP_*` herdadas;
   - a linha `gpu            AMD Radeon RX 6600 ...`, com o driver.
4. Descubra o id do título: é a única pasta de 8 caracteres hexadecimais em `P:\larp-bench\work\data\`. Troque `<id>` por ele no bloco 1 (§3) e guarde o bloco atualizado num arquivo de texto seu, fora do repositório.
5. Anote o tempo desta partida a frio (do início até a linha `pipelines: every queued one is made, the title gets its input`, `crates/larp-gpu/src/pipeline/make.rs:2041`) e recalcule o tempo total de §0.

### 2.7 Saves e trajetos

1. **Saves (um por cenário).** Crie primeiro os arquivos de §2.8. Depois coloque o `settings.ini` da `base` e abra o jogo (o cache da conferência já está aquecido, a partida é mais curta):
   ```powershell
   Copy-Item P:\larp-bench\config\base\settings.ini "P:\larp-bench\work\data\$TitleId\settings.ini" -Force
   Remove-Item "P:\larp-bench\work\data\$TitleId\menu_style.ini" -ErrorAction SilentlyContinue
   Start-Larp -Stem saves -Ref base
   ```
   Jogue até cada ponto de partida e salve num espaço de save próprio do cenário: B (ponto parado com câmera fixa), C (área movimentada), D (início da direção rápida), E (início do roteiro longo). Depois saia do jogo e copie os dados como referência:
   ```powershell
   Copy-Espelho "$Bench\work\data" "$Bench\ref\data"   # para na falha e confere a cópia
   Remove-Item "P:\larp-bench\ref\data\$TitleId\menu_style.ini" -ErrorAction SilentlyContinue
   ```
   Os saves ficam em `<LARP_DATA_DIR>\<id>\saves`, ao lado do `settings.ini` (`crates/larp-hle/src/runtime.rs:118-128`). Antes de cada rodada, a função `Restore-Tentativa` devolve exatamente esta referência: o save é sempre o mesmo.
2. **Trajetos.** Escreva em `P:\larp-bench\cenarios.md` cada trajeto com pontos de referência visíveis (esquinas, prédios, placas), a velocidade e o que fazer com a câmera, e ensaie cada um duas vezes sem medir. Requisitos em §5.

### 2.8 Configurações por braço (`settings.ini`)

O `settings.ini` do título (`<LARP_DATA_DIR>\<id>\settings.ini`, `crates/larp-hle/src/runtime.rs:124-128`) é um ini com seções; o programa lê as chaves `chave = valor` (`crates/larp-hle/src/settings/file.rs:1-3,114-121`). Crie um arquivo por configuração, em UTF-8 sem BOM:

`P:\larp-bench\config\base\settings.ini`
```ini
[picture]
resolution = 1920x1080
upscaler = fsr
frame_generation = off
frame_rate = 240
```

| Configuração | Diferença em relação a `base` | Fonte |
|---|---|---|
| `base` | — (`upscaler = fsr` explícito: é o que o padrão escolhe numa AMD com `fsr\` presente, mas sem depender da detecção, `docs/environment-variables.md:77`) | `settings.rs:359-421,540-550` |
| `r0` | `upscaler = off` (fica o upscaler do título, a 2/3 da saída) | `settings.rs:399-405` |
| `720p` | `resolution = 1280x720` | `settings.rs:359-384` |

As demais opções ficam no padrão do título (chave ausente), iguais em todos os braços. Sem `upscaler_mode`, a RC4 usa **performance (0,5)** (`crates/larp-game/src/settings.rs:102`, `crates/larp-hle/src/settings.rs:456`), e a linha do contexto do FSR mostra o `max_render=`. Na trilha mínima, ajuste `resolution`, `frame_rate` e `upscaler_mode` em `base` e `r0` conforme TM.1. Mantenha `frame_generation = off` e anote a escala aplicada. No roteiro completo, siga a resolução da tabela do ensaio. O `menu_style.ini` (console, `stream_budget`, `card_budget`, painel, modo de tela) é **apagado** em cada restauração. Console e orçamentos vêm da linha de comando (`crates/larp-hle/src/settings.rs:546-548`, `apps/larp/src/run.rs:980-1097`). O modo de tela vem de `LARP_DISPLAY_MODE=borderless` no bloco 1.

Console: a linha de comando sempre passa `--console`. Sem a opção, o programa usaria o console do menu, ou Series X (`apps/larp/src/main.rs:150-153`). O roteiro fixa **Series S** na base, a recomendação do upstream para 8 GB (`docs/recommended-settings.md:37`), e testa Series X no A4.

### 2.9 Referências de cache aquecidas

O manifesto de pipelines tem uma identidade que inclui o executável, os shaders de substituição, **o caminho da pasta** e toda variável `LARP_*`/`VKD3D_*` que não seja só de runtime (BENCHMARKS §3; `crates/larp-gpu/src/pipeline/manifest.rs:54-98,454-476,587-603`). Por isso cada referência é aquecida **com o ambiente exato do seu braço** e restaurada **sempre no mesmo caminho** (`P:\larp-bench\work\cache-<ref>`).

| Referência | Configuração | Variáveis extras | Linha de comando | Usada por |
|---|---|---|---|---|
| `base` | `base` | — | `--console series-s` | A1, A2-R1, A3-base, A4-base, A4-card6144, A4-stream3072 |
| `r0` | `r0` | — | `--console series-s` | A2-R0 |
| `fsr31` | `base` | `LARP_FSR_VERSION=3.1` | `--console series-s` | A3-fsr31 |
| `720p` | `720p` | — | `--console series-s` | A4-720p |
| `seriesx` | `base` | — | `--console series-x` | A4-seriesx |

`--card-budget` e `--stream-budget` são opções de linha de comando, não variáveis, e não entram na identidade; por isso esses dois braços usam a referência `base`. Anote isso como premissa: se um deles mostrar `pipeline warm manifest: made under another build ...`, a rodada é inválida e é preciso uma referência própria. Compartilhar a referência também exige que esses braços não compilem mais no trecho medido que o `base`: compare `created_without_blob`, `shader_cache_misses` e as linhas com pipelines sendo feitos (§7).

**Procedimento de aquecimento (idêntico para todas):**

1. Bloco 1 e 2 de §3 colados; restauração a frio no caminho da referência:
   ```powershell
   Restore-Tentativa -Config base -Ref base -Frio      # troque config e ref pelos da tabela
   Start-Larp -Stem aquecimento-base -Ref base -Opcoes '--console series-s'   # e -Vars @{ LARP_FSR_VERSION = '3.1' } na fsr31
   ```
2. Espere a compilação terminar (100%), passe da tela de espera, carregue o save do cenário B, fique 1 min parado; carregue o de C e faça o trajeto C; carregue o de D e faça o trajeto D. Saia pelo menu do jogo.
3. Confira que `P:\larp-bench\work\cache-<ref>\pipelines\blobs-*\warm-manifest-v1.bin` existe e copie a referência:
   ```powershell
   Get-ChildItem P:\larp-bench\work\cache-base\pipelines -Recurse -Filter warm-manifest-v1.bin
   Copy-Espelho "$Bench\work\cache-base" "$Bench\ref\cache-base"   # para na falha e confere a cópia
   ```
4. Rode **uma** vez com a referência restaurada (`Restore-Tentativa -Config base -Ref base`, depois `Start-Larp ...`) e confira no log `pipeline warm manifest: loaded, ... entries=<n>` (`manifest.rs:210`). Se aparecer `made under another build, driver or another setting ...` (`manifest.rs:214-218`), o ambiente da execução não é o do aquecimento: corrija e refaça a referência.

Quando preparar: `base` em S0; `r0` no início de S3; `fsr31` no início de S4; `720p` e `seriesx` no início de S5.

## 3. Blocos da sessão (copiar e colar)

Abra duas janelas: **PowerShell normal** (larp) e **PowerShell como administrador** (PresentMon).

**Bloco 1 — PowerShell normal, no início de cada sessão.** Limpa variáveis herdadas e define o ambiente comum a todos os braços.

```powershell
$Data    = Get-Date -Format 'yyyy-MM-dd'
$Bench   = 'P:\larp-bench'
$Pkg     = "$Bench\pkg"
$Out     = "$Bench\$Data"
$TitleId = '<id>'        # pasta de 8 caracteres hexadecimais (§2.6, passo 4)
New-Item -ItemType Directory -Force "$Out\csv", "$Out\logs", "$Out\zip" | Out-Null

Get-ChildItem Env: | Where-Object { $_.Name -like 'LARP_*' -or $_.Name -like 'VKD3D_*' -or $_.Name -eq 'RUST_LOG' } |
  ForEach-Object { Remove-Item -LiteralPath ('Env:' + $_.Name) }
$env:LARP_DATA_DIR       = "$Bench\work\data"
$env:LARP_SHADER_REPLACE = 'P:\larp-build\rc4-src\target\shader-replace'
$env:LARP_DISPLAY_MODE   = 'borderless'
$env:NO_COLOR            = '1'   # play.log sem códigos de cor ANSI; não é LARP_*, não entra na identidade do manifesto
$env:BENCH_GAME_EXE      = '<caminho completo do executável do jogo>'
Set-Location $Pkg
```

Se você joga com teclado e mouse, acrescente aqui as mesmas variáveis de controle do seu launcher habitual (`LARP_CONTROLS`, `LARP_PROMPTS` etc.). `LARP_CONTROLS_INI` é diferente: como caminho de arquivo, fica fora da identidade (lista `PLACES`, `crates/larp-gpu/src/pipeline/manifest.rs:86-98`), mas o conteúdo do arquivo muda os controles; se usar, aponte sempre para o mesmo arquivo e não o edite durante a etapa. Elas entram na identidade do manifesto: têm de ser **iguais no aquecimento de todas as referências e em todas as rodadas**. Nunca mude este bloco no meio da etapa; se mudar, todas as referências precisam ser refeitas.

**Bloco 2 — PowerShell normal, logo depois do bloco 1.** Define as funções do roteiro (só existem nesta janela; nada é instalado).

```powershell
function Assert-Bancada {
  # Só pastas descartáveis de bancada (work, ref), sem junção ou link no caminho nem dentro.
  param([Parameter(Mandatory)][string]$Path)
  $full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
  $dentro = $false
  foreach ($raiz in "$Bench\work", "$Bench\ref") {
    if ($full.StartsWith("$raiz\", [StringComparison]::OrdinalIgnoreCase)) { $dentro = $true }
  }
  if (-not $dentro) { throw "fora de $Bench\work e $Bench\ref: $full" }
  $p = $full
  while ($p.Length -gt 3) {
    if ((Test-Path -LiteralPath $p) -and ((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "junção ou link no caminho: $p" }
    $p = Split-Path $p -Parent
  }
  if (Test-Path -LiteralPath $full) {
    $j = Get-ChildItem -LiteralPath $full -Recurse -Force -Attributes ReparsePoint | Select-Object -First 1
    if ($j) { throw "junção ou link dentro de ${full}: $($j.FullName)" }
  }
  $full
}

function Get-Conteudo {
  param([Parameter(Mandatory)][string]$Path)
  $f = @(Get-ChildItem -LiteralPath $Path -Recurse -File -Force)
  [pscustomobject]@{ Arquivos = $f.Count; Bytes = [long](($f | Measure-Object Length -Sum).Sum) }
}

function Copy-Espelho {
  # robocopy /MIR que para na falha e confere a cópia (arquivos e bytes).
  param([Parameter(Mandatory)][string]$De, [Parameter(Mandatory)][string]$Para)
  if (-not (Test-Path -LiteralPath $De -PathType Container)) { throw "origem não existe: $De" }
  $De = Assert-Bancada $De
  $Para = Assert-Bancada $Para
  robocopy $De $Para /MIR /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "robocopy $De -> $Para falhou ($LASTEXITCODE)" }
  $a = Get-Conteudo $De; $b = Get-Conteudo $Para
  if ($a.Arquivos -ne $b.Arquivos -or $a.Bytes -ne $b.Bytes) { throw "cópia incompleta: $De tem $($a.Arquivos) arquivos e $($a.Bytes) bytes; $Para tem $($b.Arquivos) e $($b.Bytes)" }
  "copiado: $Para ($($b.Arquivos) arquivos, $($b.Bytes) bytes)"
}

function Remove-Bancada {
  param([Parameter(Mandatory)][string]$Path)
  $full = Assert-Bancada $Path
  if (Test-Path -LiteralPath $full) { Remove-Item -LiteralPath $full -Recurse -Force }
}

function Assert-AreaNova {
  # A partida comum começa sem cache, saves nem configurações anteriores.
  param([Parameter(Mandatory)][string]$Ref)
  foreach ($p in "$Bench\work", "$Bench\ref") {
    if (Test-Path -LiteralPath $p) {
      $item = Get-ChildItem -LiteralPath $p -Force | Select-Object -First 1
      if ($item) { throw "$p não está vazia ($($item.Name)). Renomeie work e ref (não apague) e rode de novo" }
    }
  }
  New-Item -ItemType Directory -Force "$Bench\work\data", "$Bench\work\cache-$Ref", "$Bench\ref" | Out-Null
  "área nova: work\data e work\cache-$Ref vazias"
}

function Restore-Tentativa {
  param([Parameter(Mandatory)][string]$Config, [Parameter(Mandatory)][string]$Ref, [string]$Origem = $Ref, [switch]$Frio)
  Copy-Espelho "$Bench\ref\data" "$Bench\work\data"
  Copy-Item "$Bench\config\$Config\settings.ini" "$Bench\work\data\$TitleId\settings.ini" -Force
  Remove-Item "$Bench\work\data\$TitleId\menu_style.ini" -ErrorAction SilentlyContinue
  $cache = "$Bench\work\cache-$Ref"
  if ($Frio) {
    Remove-Bancada $cache
    New-Item -ItemType Directory $cache | Out-Null
  } else {
    $m = Get-ChildItem "$Bench\ref\cache-$Origem\pipelines" -Recurse -Filter warm-manifest-v1.bin -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $m) { throw "referência sem warm-manifest-v1.bin: $Bench\ref\cache-$Origem" }
    Copy-Espelho "$Bench\ref\cache-$Origem" $cache
  }
  New-Item -ItemType Directory -Force "$Pkg\logs" | Out-Null
  Get-ChildItem "$Pkg\logs" -File | Remove-Item
  "restaurado: config=$Config ref=$Ref origem=$Origem frio=$Frio"
}

function Test-PacoteDll {
  # Pacote limpo: em bin\ só estas DLLs (nenhuma outra, em nenhuma subpasta),
  # cada uma com assinatura Valid do editor esperado. Falha = não execute.
  # Editor = CN e O do certificado. Microsoft Windows Hardware Compatibility Publisher (drivers) não serve.
  $ms = 'Microsoft Corporation'
  $amd = 'Advanced Micro Devices(, Inc\.)?'
  $esperado = [ordered]@{
    'D3D12\D3D12Core.dll'                         = $ms
    'D3D12\d3d12SDKLayers.dll'                    = $ms
    'fsr\amd_fidelityfx_loader_dx12.dll'          = $amd
    'fsr\amd_fidelityfx_upscaler_dx12.dll'        = $amd
    'fsr\amd_fidelityfx_framegeneration_dx12.dll' = $amd
  }
  $bin = [IO.Path]::GetFullPath("$Pkg\bin")
  $dir = [IO.DirectoryInfo]::new($bin)
  while ($null -ne $dir) {
    $item = Get-Item -LiteralPath $dir.FullName -Force -ErrorAction Stop
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "pasta de pacote inválida ou com junção/link: $($dir.FullName)"
    }
    $dir = $dir.Parent
  }
  $j = Get-ChildItem -LiteralPath $bin -Recurse -Force -Attributes ReparsePoint -ErrorAction Stop | Select-Object -First 1
  if ($j) { throw "junção ou link em ${bin}: $($j.FullName)" }
  $dlls = @(Get-ChildItem -LiteralPath $bin -Recurse -File -Force -ErrorAction Stop | Where-Object { $_.Extension -ieq '.dll' } |
    ForEach-Object { $_.FullName.Substring($bin.Length + 1) })
  $extras = @($dlls | Where-Object { -not $esperado.Contains($_) })
  if ($extras.Count) { throw "DLLs fora do esperado em ${bin}: $($extras -join ', ')" }
  foreach ($d in 'D3D12', 'fsr') {
    $outros = @(Get-ChildItem -LiteralPath "$bin\$d" -Force -ErrorAction Stop | Where-Object { $_.PSIsContainer -or $_.Extension -ine '.dll' })
    if ($outros.Count) { throw "arquivos fora do esperado em $bin\${d}: $($outros.Name -join ', ')" }
  }
  foreach ($rel in $esperado.Keys) {
    $f = Join-Path $bin $rel
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "falta $f" }
    $sig = Get-AuthenticodeSignature -LiteralPath $f -ErrorAction Stop
    if ($sig.Status -ne 'Valid') { throw "${rel}: assinatura $($sig.Status) ($($sig.StatusMessage))" }
    $subj = $sig.SignerCertificate.Subject
    if ($subj -notmatch "(^|, )CN=$($esperado[$rel])(,|$)" -or $subj -notmatch "(^|, )O=$($esperado[$rel])(,|$)") { throw "${rel}: editor inesperado ($($sig.SignerCertificate.Subject))" }
    '{0}  {1}  {2}  {3}' -f $rel, (Get-Item -LiteralPath $f).VersionInfo.FileVersion, $sig.Status, $sig.SignerCertificate.Subject
  }
}

function Start-Larp {
  param([Parameter(Mandatory)][string]$Stem, [Parameter(Mandatory)][string]$Ref,
        [string]$Opcoes = '--console series-s', [hashtable]$Vars = @{})
  $null = Test-PacoteDll   # para aqui se o pacote não estiver limpo e assinado (§2.2)
  $env:LARP_CACHE_DIR = "$Bench\work\cache-$Ref"
  foreach ($k in $Vars.Keys) { Set-Item -LiteralPath "Env:$k" -Value $Vars[$k] }
  try {
    (Get-Date).ToUniversalTime().ToString('o') | Set-Content "$Pkg\logs\$Stem.inicio-utc.txt"
    cmd /c "$Pkg\bin\larp.exe run `"%BENCH_GAME_EXE%`" $Opcoes --execute > $Pkg\logs\play.log 2>&1"
    "exit code $LASTEXITCODE" | Set-Content "$Pkg\logs\$Stem.saida.txt"
    "larp terminou: exit code $LASTEXITCODE"
  } finally {
    foreach ($k in $Vars.Keys) { Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue }
  }
}

function Show-Conferencia {
  param([Parameter(Mandatory)][string]$Log)
  $itens = [ordered]@{
    'commit (esperado 2554c234e05e)'      = 'larp           build'
    'exe'                                 = 'exe            larp.exe'
    'opções e variáveis'                  = 'launch         '
    'GPU e driver'                        = 'gpu            '
    'Agility: TEM DE FICAR VAZIO'         = 'D3D12 runtime: asking Windows'
    'manifesto'                           = 'pipeline warm manifest:'
    'FSR (runs=)'                         = "the title's upscaler context made"
    'FSR pedido (LARP_FSR_VERSION)'       = 'FSR: overriding upscaler version'
    'orçamento de VRAM pedido'            = '(--card-budget)'
    'orçamento de streaming'              = 'pool budget lowered'
    'streaming sem memória'             = 'streamed loads were refused'
    'controle liberado'                   = 'every queued one is made'
    'pausa por folga de commit'           = 'commit headroom fell below 4 GiB'
    'retomada da retenção'                = 'drawn-pipeline and quad mask variant retention'
    'colapso de espera de GPU'            = 'session watch: frames wait for the GPU'
    'device removed'                      = 'device removed'
    'pânico'                              = 'panicked'
  }
  foreach ($nome in $itens.Keys) {
    "== $nome"
    Select-String -LiteralPath $Log -SimpleMatch -Pattern $itens[$nome] | Select-Object -First 5 | ForEach-Object { "  $($_.LineNumber): $($_.Line)" }
  }
  "== recusas do pager (linhas): " + @(Select-String -LiteralPath $Log -SimpleMatch -Pattern "for the title's budget and").Count
  $mk = @(Select-String -LiteralPath $Log -Pattern '\(([1-9]\d*) being made\)')
  "== linhas periódicas com pipelines sendo feitos: $($mk.Count) (confira o horário contra a janela medida)"
  $mk | ForEach-Object { "  $($_.LineNumber): $($_.Line)" }
}

function Save-Tentativa {
  param([Parameter(Mandatory)][string]$Stem)
  & "$Pkg\bin\larp.exe" zip-logs
  $zip = Get-ChildItem "$Pkg\logs\larp-logs-*.zip" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
  if ($zip) { Move-Item $zip.FullName "$Out\zip\$Stem.zip" } else { Write-Warning 'zip-logs nao gerou zip' }
  Copy-Item "$Pkg\logs\play.log" "$Out\logs\$Stem.play.log"
  Copy-Item "$Pkg\logs\$Stem.*.txt" "$Out\logs\"
  if (Test-Path "$Out\csv\$Stem-1.csv") { Move-Item "$Out\csv\$Stem-1.csv" "$Out\csv\$Stem.csv" }
  Show-Conferencia "$Out\logs\$Stem.play.log"
}
```

**Bloco 3 — PowerShell como administrador, no início de cada sessão.** (Alternativa sem administrador: incluir seu usuário no grupo local `Performance Log Users` e entrar de novo no Windows; o PresentMon passa a poder abrir a sessão ETW numa janela normal.)

```powershell
$Data = Get-Date -Format 'yyyy-MM-dd'
$Out  = "P:\larp-bench\$Data"
$PM   = 'P:\larp-bench\tools\PresentMon-2.3.1-x64.exe'
New-Item -ItemType Directory -Force "$Out\csv" | Out-Null

# Cenários B–E: espera a tecla ALT+SHIFT+F11, descarta 5 s e grava a janela.
function Start-Captura {
  param([Parameter(Mandatory)][string]$Stem, [Parameter(Mandatory)][int]$Segundos)
  $a = @('--process_name', 'larp.exe', '--output_file', "$Out\csv\$Stem.csv", '--hotkey', 'ALT+SHIFT+F11',
         '--delay', '5', '--timed', "$Segundos", '--date_time', '--terminate_after_timed', '--session_name', 'LarpBench', '--stop_existing_session')
  "$(Get-Date -Format o)  $PM $($a -join ' ')" | Add-Content "$Out\presentmon-comandos.txt"
  & $PM @a
}

# Cenário A: grava desde antes do lançamento, com horário local (TimeInDateTime).
function Start-CapturaA {
  param([Parameter(Mandatory)][string]$Stem)
  $a = @('--process_name', 'larp.exe', '--output_file', "$Out\csv\$Stem.csv", '--date_time',
         '--timed', '3600', '--terminate_after_timed', '--session_name', 'LarpBench', '--stop_existing_session')
  "$(Get-Date -Format o)  $PM $($a -join ' ')" | Add-Content "$Out\presentmon-comandos.txt"
  & $PM @a
}
```

Sobre o comando do PresentMon: use o esquema padrão de BENCHMARKS §4. Nos cenários B–E, `--hotkey` inicia a captura sem alt-tab e acrescenta `-1` ao nome, que `Save-Tentativa` renomeia. Todos os cenários usam `--session_name LarpBench --stop_existing_session` para limitar o encerramento a uma sessão ETW com esse nome e `--date_time` para gravar `TimeInDateTime` no CSV. A tecla vale com a janela do jogo em foco. `presentmon-comandos.txt` registra o comando e seu lançamento. Para localizar os presents medidos, use os horários do CSV (§11).

**Nome dos arquivos:** `<data>_<ensaio>_<cenário>_<braço>_r<n>`, por exemplo `2026-12-14_A1_C_base_r2`. `r<n>` conta **tentativas** (r1, r2, r3, r4…), válidas ou não; a validade vai nas anotações (§9). Nunca reaproveite um nome.

## 4. Procedimento de uma tentativa

**Início de cada sessão:** reinicie o PC, espere 2 min sem tocar em nada, abra as duas janelas, cole os blocos 1, 2 e 3 e gere o `ambiente.txt` (§2.5).

### Cenários B, C, D e E

1. Janela normal: `$Stem = '<data>_<ensaio>_<cenário>_<braço>_r<n>'` e `Restore-Tentativa -Config <config> -Ref <ref>` (valores na tabela do ensaio, §6).
2. Janela admin: `Start-Captura -Stem '<o mesmo nome>' -Segundos <janela>` (60, 120, 90 ou 3000; §5). Ele fica esperando a tecla.
3. Janela normal: `Start-Larp -Stem $Stem -Ref <ref> -Opcoes '<linha de comando>' [-Vars @{...}]`.
4. No jogo: passe da tela de espera, carregue o save do cenário e espere o mundo aparecer por completo.
5. Vá até o marcador de início (§5), **aperte ALT+SHIFT+F11 e comece o trajeto no mesmo instante**. Os primeiros 5 s não entram (estabilização); a janela medida vem depois.
6. Faça o trajeto até o PresentMon terminar sozinho (a janela dele volta ao prompt). Use um cronômetro de celular: 5 s + a janela.
7. Saia pelo menu do jogo (ou Alt+F4 se não houver opção). Espere a janela normal mostrar `larp terminou`.
8. Janela normal: `Save-Tentativa -Stem $Stem`. Obtenha `PrimeiroPresentUtc` e `UltimoPresentUtc` da swap chain analisada (§11) e compare com os marcadores UTC de compilação (§7). Preencha a linha da tentativa (§9).
9. Espere 30 s e passe à próxima.

### Cenário A (partida a frio)

1. Janela normal: `$Stem = ...` e `Restore-Tentativa -Config base -Ref base -Frio`.
2. Janela admin: `Start-CapturaA -Stem '<o mesmo nome>'`.
3. Janela normal: `Start-Larp -Stem $Stem -Ref base`. **Não toque em nada** até a compilação chegar a 100%.
4. Quando o contador some e aparece a tela de espera, conte 30 s, saia (Alt+F4) e, na janela admin, aperte **Ctrl+C** para fechar o CSV.
5. `Save-Tentativa -Stem $Stem`. O tempo até o marcador é: horário da linha `pipelines: every queued one is made, the title gets its input` no `play.log` (UTC, sufixo `Z`) menos o horário em `<stem>.inicio-utc.txt` (UTC). Se a linha não aparecer, use o marcador alternativo de BENCHMARKS §6 e anote.
6. Opcional, para a análise: `& "$Pkg\bin\larp.exe" startup-report --log "$Out\logs\$Stem.play.log"` imprime a linha do tempo da partida sem abrir o jogo (`docs/environment-variables.md:20`). Salve a saída em `$Out\logs\$Stem.startup.txt`.

## 5. Cenários

Os trajetos são seus (§2.7); estas são as regras. As janelas e os `--delay`/`--timed` são os de BENCHMARKS §6.

| ID | Trajeto | Janela medida | Marcador de início | Captura |
|---|---|---|---|---|
| A | Partida com cache vazio, do lançamento até o controle liberado | até a linha `pipelines: every queued one is made, the title gets its input` (`make.rs:2041`) | o lançamento (`<stem>.inicio-utc.txt`) | `Start-CapturaA` |
| B | **Parado**, câmera fixa, sem tocar no mouse/controle | 60 s | save B carregado e mundo completo | `Start-Captura -Segundos 60` |
| C | **Área movimentada**: **65 s a pé** e depois **60 s de carro** pelo mesmo trecho, com trânsito e pedestres, ou seja, 5 s descartados + 120 s medidos = **125 s** no mínimo. Marque em `cenarios.md` o ponto de referência onde você entra no carro (cerca de 65 s após o primeiro passo) e use sempre o mesmo | 120 s | o primeiro passo a partir do save C | `Start-Captura -Segundos 120` |
| D | **Direção rápida** por região que **não foi visitada nesta execução do jogo**, a velocidade máxima possível, em linha o mais reta possível, por pelo menos 95 s | 90 s | a primeira aceleração a partir do save D | `Start-Captura -Segundos 90` |
| E | **Sessão longa**: roteiro fixo que mistura a pé, carro e passagens repetidas pelas áreas de C e D, sem menus, com pelo menos 50 min e 5 s | 3000 s | o primeiro movimento a partir do save E | `Start-Captura -Segundos 3000` |

Em B, a câmera parada precisa olhar sempre para o mesmo ponto. Em C e D, siga os mesmos pontos de referência em todas as tentativas. Em E, uma parada para pausar o jogo invalida a tentativa.

## 6. Ensaios

Repetições: **3 tentativas válidas por braço e cenário**, alternando os braços (A, B, A, B, A, B) na mesma sessão. Em A4, os cinco braços giram em rodízio (base, 720p, seriesx, card6144, stream3072, e de novo), três voltas por cenário.

### A1 — linha de base (S1 e S2)

| Braço | Configuração | Referência | Variáveis extras | Linha de comando |
|---|---|---|---|---|
| `base` | `base` | `base` (cenário A: `base` a frio) | — | `--console series-s` |

- **Cenários e ordem:** S1: A (3×), B (3×), C (3×), D (3×). S2: E (3×).
- **Validar em cada tentativa (B–E):** `pipeline warm manifest: loaded` com `entries=<n>`; linha do FSR com `runs=<provider>` (`crates/larp-gpu/src/fsr.rs:330-344`); nenhuma linha `D3D12 runtime: asking Windows`; a linha `launch` igual à da referência. No cenário A: **nenhuma** linha `loaded` (o cache tem de estar vazio).
- **O que olhar no log:** a linha periódica (a cada 5 s) `<fps> fps, <ms> ms/frame (<cpu> ms preparing ...; <gpu> ms on the GPU ...), <draws> draws/frame; dropped per frame: <n> without a host pipeline (<m> being made)` (`crates/larp-gpu/src/host.rs:15227-15241`); o `<gpu>` é o tempo **esperando pela GPU** por frame (`host.rs:14815-14817`). Logo abaixo, `card memory, the system's count: the card's own in use X MB of a budget of Y MB, the PC's shared with the card in use Z MB of W MB` (`host.rs:2262-2269`): "card's own" é o grupo **LOCAL** (VRAM) e "PC's shared" é o **NON_LOCAL** (memória do PC vista pela placa) de `QueryVideoMemoryInfo` (`host.rs:17974-17977`). Uma vez: `streamed memory: the title's pool budget lowered from N MB to M MB (auto for this card's memory) ...` (`crates/larp-gpu/src/pager.rs:267-275`). A cada minuto: `memory: process ... ; process commit X MB; system commit Y of Z MB` (`crates/larp-gpu/src/shadow.rs:1733-1744`, `host.rs:2357-2361`) e `session watch ...: minute <n>: in the world <fps> fps with <ms> ms a frame waiting for the GPU` (`crates/larp-gpu/src/sessionwatch.rs:302-319`).
- **Limite da build release:** a linha de memória do layer com target, classes e heaps de textura (`cardmem.rs:355`) é **debug** e não sai no `play.log` desta build (`crates/larp-gpu/src/hostmem.rs:400-468`; `crates/larp-core/src/logging.rs:48-52`). Não é falha sua; a análise usa as linhas info acima.

### A2 — P0.1b: upscaler do layer off × FSR (S3)

| Braço | Configuração | Referência | Variáveis extras | Linha de comando |
|---|---|---|---|---|
| `r0` | `r0` | `r0` | — | `--console series-s` |
| `r1` | `base` | `base` | — | `--console series-s` |

- **Cenários e ordem:** B (r0, r1, r0, r1, r0, r1), depois C, depois D.
- **Validar:** r0 **sem** a linha `the title's upscaler context made`; r1 **com** `runs=<provider>`. Manifesto `loaded` nos dois.
- **Registrar:** resolução interna efetiva de cada braço: r0 = 2/3 da saída (BENCHMARKS §6.1); r1 = a escala do FSR, com os campos `max_render`/`max_upscale` da linha do FSR (`fsr.rs:331-344`).
- **Depois de S3:** entregue os dados e espere a análise antes de S4 (§0).

### A3 — P0.2: qual FSR roda (S4)

| Braço | Configuração | Referência | Variáveis extras | Linha de comando |
|---|---|---|---|---|
| `base` | `base` | `base` | — | `--console series-s` |
| `fsr31` | `base` | `fsr31` | `-Vars @{ LARP_FSR_VERSION = '3.1' }` | `--console series-s` |

- **Cenários e ordem:** B (base, fsr31, alternados, 3 válidas cada), depois C.
- **Validar:** no braço `fsr31`, a linha `FSR: overriding upscaler version (LARP_FSR_VERSION)` com `requested=3.1 selected=3.1.<x>` (`fsr.rs:278-296`). Se ela **não** aparecer, a versão não está na lista do runtime e a variável foi ignorada sem aviso: pare o ensaio e anote. `runs=` tem de ser **diferente** entre os braços; igual ou `?` torna o ensaio inconclusivo (BENCHMARKS §6.2). A linha `launch` do braço `fsr31` mostra `LARP_FSR_VERSION=3.1`; a do `base`, não.

### A4 — P0.3: pressão de memória, um fator por vez (S5 e S6)

| Braço | Configuração | Referência | Variáveis extras | Linha de comando |
|---|---|---|---|---|
| `base` | `base` | `base` | — | `--console series-s` |
| `720p` | `720p` | `720p` | — | `--console series-s` |
| `seriesx` | `base` | `seriesx` | — | `--console series-x` |
| `card6144` | `base` | `base` | — | `--console series-s --card-budget 6144` |
| `stream3072` | `base` | `base` | — | `--console series-s --stream-budget 3072` |

- **Cenários e ordem:** S5: C, rodízio dos cinco braços, três voltas. S6: D, idem.
- **Por que esses valores (sondas condicionais, TM.1):** `--card-budget 6144` reduz o budget que o layer considera (o menor entre ele e o do sistema, `crates/larp-gpu/src/cardmem.rs:95-102`) e, por isso, também o orçamento automático de streaming, um terço de `min(budget do processo limitado, VRAM física)`, alinhado (`pager.rs:168-188`, `:229-235`); só cria pressão se o budget do sistema no `base` estiver acima de 6144. `--stream-budget 3072` fica acima do orçamento automático de uma placa de 8 GB (1/3 de no máximo 8 GiB) e eleva o teto em relação a ele, desde que o orçamento do título seja maior: o layer só reduz e, com pedido maior ou igual ao do título, avisa `the budget asked for (...) is not below the title's, which stays` e mantém o do título (`pager.rs:236-262`). Um valor muito abaixo do automático pode deixar o streaming sem memória (`docs/setup-and-quickstart.md:80`). Ambos são ensaios separados, como pede o PHASE1 A4.
- **Registrar o orçamento efetivo** de cada tentativa: o budget da linha `card memory` e, em `card6144`, o menor entre ele e 6144; o valor final de `pool budget lowered ... to N MB`. Se `card6144` mostrar um budget do sistema menor ou igual a 6144, ou `stream3072` mostrar o aviso `... is not below the title's, which stays`, o braço não testou o que devia: **inconclusivo** para aquele fator (não é rodada inválida); avise antes de continuar.
- **Recusas são resultado, não invalidação (definido antes de medir):** as linhas `streamed memory: N refusals ...` e o aviso `... streamed loads were refused ...` entram na análise do braço, com contagem e horário. Eliminar uma janela por causa delas enviesaria o A4.
- **Validar:** a linha `launch` mostra as opções do braço. `card6144`: `card memory: budget 6144 MB (--card-budget); the lower of it and the system's holds` (`cardmem.rs:101`) e `pool budget lowered ... (auto for this card's memory)`. `stream3072`: `pool budget lowered from N MB to 3072 MB (--stream-budget)`. `720p`: a imagem em 1280×720 e o `max_upscale` da linha do FSR; anote o que ela mostrar. `seriesx`: `--console series-x` na linha `launch`. Manifesto `loaded` em todos.
- **O que olhar:** a série de `card memory` (LOCAL próprio contra o budget; NON_LOCAL sozinho não indica despejo), as linhas de recusa `streamed memory: N refusals of X MB in all for the title's budget and ...` (`pager.rs:1134-1160,1240`), o aviso `streamed memory: the title's budget of N MB was asked for at launch, and M streamed loads were refused ...` se aparecer (`pager.rs:1177-1189,1241-1243`) e o tempo de espera de GPU da linha periódica.

### A5 — P0.4: atribuição do teto e pressão de RAM (sem rodadas novas)

Usa as tentativas de A1 nos cenários **A, C, D e E** (FG desligada, sem limitador além do `frame_rate` de TM.1). Nada para rodar; confira só que essas tentativas de A1 estão completas.

- **O que olhar (a análise faz, mas você pode conferir):** ms preparando (CPU) × ms esperando pela GPU × `dropped per frame: <n> without a host pipeline (<m> being made)` (`host.rs:15227-15241`); a folga de commit na linha `memory:` de cada minuto (`host.rs:2357-2361`); o aviso `pipelines: Windows commit headroom fell below 4 GiB; pausing drawn-pipeline and quad mask variant retention to avoid OOM until it is back to 6 GiB` (`crates/larp-gpu/src/pipeline/make.rs:558`) e a retomada ou nova pausa `pipelines: drawn-pipeline and quad mask variant retention resumed ...` / `... paused again ...` (`make.rs:560-568`, mensagem em `:565`; amostragem em `:449-459,518`).

### A6 — estabilidade (todas as sessões)

- Em cada tentativa, registre: código de saída (`<stem>.saida.txt`), crash, travamento (o jogo para de responder), *device removed* (linha `host GPU device removed ...` no log) e se o jogo fechou sozinho. O `crashes.log` do título vai dentro do zip (`<LARP_DATA_DIR>\<id>\crashes.log`).
- **Para cada crash:** faça **uma** tentativa de diagnóstico separada, no mesmo braço e cenário, com `-Vars @{ LARP_D3D12_DRED = '1' }` e o nome `<data>_<ensaio>_<cenário>_<braço>_dred_r<n>`, sem PresentMon. Essa variável muda a identidade do manifesto: a linha `made under another build ...` é esperada aqui e a tentativa **não entra** nas métricas de FPS. Depois, a restauração normal da próxima tentativa devolve o cache do braço.
- A tentativa que crashou não conta como válida para FPS; faça outra até completar 3 válidas e anote "crashes / tentativas" do braço.

## 7. Conferência do `play.log` (o que `Show-Conferencia` mostra)

| Item | Esperado | Se não |
|---|---|---|
| `larp build ... commit` | `commit 2554c234e05e` | build errada: pare |
| `exe larp.exe ... SHA-256` | `0d6f0010...1e0a` (o hash completo de §2.2) | pare |
| `launch` | as opções e as variáveis `LARP_*` do braço (caminhos aparecem como `<path>`; `apps/larp/src/header.rs:134-144`) | inválida |
| `D3D12 runtime: asking Windows` | **nenhuma** linha | inválida (Agility fora da configuração) |
| `pipeline warm manifest:` | `loaded ... entries=<n>` em B–E; nada de `loaded` no cenário A | `made under another build ...`: inválida (exceto `dred`) |
| `the title's upscaler context made` | `runs=<provider>`, exceto no braço `r0` | `runs=?`: inconclusiva |
| `FSR: overriding upscaler version` | só no braço `fsr31` | ausente em `fsr31`: pare A3 |
| `(--card-budget)` / `pool budget lowered` | conforme o braço (§6) | inválida |
| `every queued one is made` | uma vez por execução; anote `created_without_blob` e `shader_cache_misses` (`make.rs:2026-2041`) | valores muito diferentes entre braços com referência aquecida: confira a referência |
| `(N being made)` na linha periódica, N > 0 (`host.rs:15230-15236`) | em B–E, confira o horário UTC das linhas entre `PrimeiroPresentUtc` e `UltimoPresentUtc` do CSV (§11) | marcador no intervalo observado: inválida para FPS. Se só um braço tiver o marcador, refaça a referência dele |
| `commit headroom fell below 4 GiB`, `session watch: frames wait for the GPU` | podem aparecer: são dados, não erros | anote o horário |
| `device removed`, `panicked` | nenhuma | crash: A6 |

`(N being made)` é uma amostra periódica. Uma janela sem marcador ainda pode ter compilação entre amostras. Guarde o CSV e o log com os horários originais para a conferência.

Os horários do `play.log` estão em UTC (sufixo `Z`). Os do CSV com `--date_time` estão no horário local da máquina, **sem fuso** no arquivo; por isso o fuso vai no `ambiente.txt` (`fuso_captura`, §2.5) e a análise o recebe explicitamente (§11). Não mude o fuso do Windows durante a etapa.

## 8. Rodada inválida

Marque a tentativa como inválida, anote o motivo e repita quando acontecer qualquer um destes:

- alt-tab, notificação na tela, janela de outro programa por cima, F9/F10 abertos, menu do jogo aberto durante a janela;
- o PresentMon não gravou, gravou outro processo, terminou antes da hora ou o trajeto acabou antes da janela;
- trajeto diferente do escrito (caminho errado, batida que parou o carro, câmera fora do ponto em B);
- cache no estado errado: manifesto `made under another build ...` (exceto `dred`) ou `loaded` no cenário A;
- Agility fora da configuração (linha `D3D12 runtime: asking Windows ...`);
- a linha `launch` diferente da esperada para o braço, ou commit/hash diferentes;
- mais de uma swap chain com presents na janela sem que a principal seja clara, ou `PresentMode` mudando no meio da janela (a análise confere);
- nos cenários B–E, intervalo em UTC indisponível para a conferência ou marcador positivo de compilação dentro do intervalo observado (§7);
- aviso `... streamed loads were refused for it ...` (streaming sem memória, `pager.rs:1177-1189`) **não** invalida: recusas e esse aviso são resultado do braço, sobretudo em A4, e eliminar a janela enviesaria o ensaio. Anote a contagem e o horário;
- qualquer item de §2.4 fora do lugar (overlay ligado, limitador, driver ou plano de energia diferentes).

Crash, travamento ou *device removed*: inválida **para FPS**, mas conta em A6.

## 9. Anotações

Crie `P:\larp-bench\<data>\anotacoes.csv` (separador `;`, abre no Excel) com este cabeçalho e uma linha por tentativa, inclusive as inválidas:

```text
data;hora_inicio;ensaio;cenario;braco;tentativa;arquivo;referencia;manifesto;runs;fsr_pedido;agility_ok;launch_ok;exit_code;crash;valida;motivo;obs
```

Exemplo de preenchimento (valores fictícios de formato, não de desempenho): `2026-12-14;14:05;A1;C;base;r2;2026-12-14_A1_C_base_r2;base;loaded;<provider>;;sim;sim;0;nao;sim;;`.

Anote em `obs` qualquer coisa estranha que você viu na tela (texturas borradas, pop-in, travadas), com o horário aproximado.

## 10. O que entregar

Ao fim de cada sessão, a pasta `P:\larp-bench\<data>\` deve ter:

| Item | Onde |
|---|---|
| CSVs do PresentMon | `csv\<stem>.csv` |
| `play.log` de cada tentativa, com horário de início e código de saída | `logs\<stem>.play.log`, `logs\<stem>.inicio-utc.txt`, `logs\<stem>.saida.txt` |
| `zip-logs` de cada tentativa | `zip\<stem>.zip` |
| linhas exatas do PresentMon | `presentmon-comandos.txt` |
| ambiente | `ambiente.txt` (§2.5), com os acréscimos manuais |
| anotações | `anotacoes.csv` (§9) |

Uma vez, em `P:\larp-bench\`: `cenarios.md`, `shader-replace.sha256.txt` e a pasta `config\`. Revise os zips antes de compartilhar fora da máquina (o `zip-logs` mascara caminhos de perfil comuns, `docs/environment-variables.md:21`). Depois avise o coordenador com o caminho da pasta; a análise roda nos agentes.

## 11. Análise dos CSVs (opcional para você; os agentes rodam)

`tools/rdna2/analyze-presentmon.ps1` calcula as métricas de BENCHMARKS §4 a partir dos CSVs do PresentMon 2.3.1. Para capturas com `TimeInDateTime`, use o `fuso_captura` de `ambiente.txt` da sessão em todos os comandos. Os exemplos usam `-03:00`. Mantenha a opção e o valor no mesmo argumento ao chamar `powershell.exe -File`. Se o lote reunir offsets diferentes, gere um resultado por sessão.

```powershell
Set-Location '<pasta do repositório>'
# B–E: confira os limites UTC observados antes de marcar a validade em anotacoes.csv.
powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\analyze-presentmon.ps1 "P:\larp-bench\<data>\csv\<stem>.csv" '-CaptureUtcOffset:-03:00'
# métricas B–E por tentativa:
powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\analyze-presentmon.ps1 "P:\larp-bench\<data>\csv\*_[BCDE]_*.csv" -Anotacoes "P:\larp-bench\<data>\anotacoes.csv" '-CaptureUtcOffset:-03:00' -OutCsv "P:\larp-bench\<data>\metricas.csv"
# mediana e intervalo por ensaio/cenário/braço, só com as tentativas válidas:
powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\analyze-presentmon.ps1 "P:\larp-bench\<data>\csv\*_A1_C_*.csv" -Anotacoes "P:\larp-bench\<data>\anotacoes.csv" -Summary '-CaptureUtcOffset:-03:00'
# cenário A: recorte até o marcador (horário UTC da linha do play.log),
# com o fuso da captura (fuso_captura do ambiente.txt, §2.5)
powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\analyze-presentmon.ps1 "P:\larp-bench\<data>\csv\<stem>.csv" -Until 2026-12-14T17:22:05.123456Z '-CaptureUtcOffset:-03:00'
```

O resumo (`-Summary`) só aceita rodar com `-Anotacoes` e agrega apenas os CSVs com `valida = sim` em `anotacoes.csv` (coluna `arquivo` = nome do CSV sem extensão), sem erro e sem invalidação detectada pelo próprio script (`PresentMode` mudando na janela, série exibida vazia, captura mais curta que 95 % da janela do cenário). Os demais saem na coluna `Excluidos`, com o motivo. Um braço com **menos de 3 tentativas válidas** recebe o aviso `não interprete`: complete as tentativas antes de ler o resultado. Célula vazia, texto, `NaN` ou infinito no CSV não viram número nem descarte: o arquivo sai com a coluna `Erro` (arquivo, linha e coluna) e o restante do lote é analisado.

Teste do script (CSVs sintéticos, sem jogo): `powershell -NoProfile -ExecutionPolicy Bypass -File tools\rdna2\tests\Test-AnalyzePresentMon.ps1`.
