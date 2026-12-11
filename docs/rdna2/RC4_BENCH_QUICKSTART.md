# Benchmark da RC4 na RX 6600

Use este guia para medir a RC4 `2554c234` no Windows 11, com 8 GB de VRAM e 16 GB de RAM. A meta é 30 FPS de quadros renderizados, de preferência com saída em 1080p, com atenção a 1% low, P99, travamentos e nitidez. Todos os braços usam `frame_generation = off`.

## Preparar uma vez

1. Monte `P:\larp-bench\pkg` com a build local da RC4, Agility 1.620.2 e o runtime oficial do FSR. Separe o PresentMon Console 2.3.1 em `P:\larp-bench\tools`. A build e os shaders já existem em `P:\larp-build`. O pacote de bancada, o runtime e o PresentMon ainda precisam ser preparados nos caminhos do roteiro. Use sua cópia legítima do jogo, fora do repositório. [Preparação do pacote, hashes e assinaturas](STAGE_A_RUNBOOK.md#2-preparação-única-s0)
2. Abra as duas janelas PowerShell e cole os blocos da sessão na ordem indicada. Registre driver, modo de apresentação, ambiente, offset UTC, versão do runtime e opções efetivas. Nos ensaios de FPS, mantenha DRED, Debug Layer, Tracy e `LARP_CARD_TIMES` desligados. [Blocos da sessão](STAGE_A_RUNBOOK.md#3-blocos-da-sessão-copiar-e-colar) · [Identidade da build e do ambiente](BENCHMARKS.md#1-identidade-da-build-e-do-ambiente-registrar-em-toda-sessão)
3. Escolha e anote um save por cenário. Aqueça uma referência por configuração em que o manifesto muda e restaure o mesmo save e a referência do braço antes de medir. Comece pelo C. Faça uma passagem de conferência e salve o percurso antes de cronometrar. [Trilha mínima e aquecimento](STAGE_A_RUNBOOK.md#trilha-mínima-comece-por-aqui)

## Rodar na ordem

| Ordem | Comparação | Janela útil | O que decide |
|---|---|---|---|
| 1. Upscaling no C | `r0`: upscaler do layer desligado. `base`: FSR automático. `fsr31`: mesma configuração de `base` com `LARP_FSR_VERSION=3.1` | 120 s em área movimentada, após 5 s de estabilização | Primeiro, confira se `base` fica em 7–8 FPS e abaixo de `r0`. Depois compare `base` e `fsr31` quando `runs=` confirmar versões diferentes e consistentes |
| 2. Resolução no C e no D | Saída 1920×1080 × 1280×720, com mesmo console, provider FSR confirmado e escala. Use o braço 1080p da matriz correspondente como referência | 120 s no C. 90 s no D, com direção rápida em uma região ainda não visitada nessa execução | Veja se baixar a resolução reduz P99, travamentos ou espera pela GPU. Cruze os horários com VRAM e recusas do pager |
| 3. Estabilidade em A e E | A: partida a frio do perfil escolhido. E: sessão longa da base e, se houver um candidato a substituir a base, o mesmo percurso com aquele perfil | A: do lançamento até o controle liberado. E: 50 min úteis por tentativa | Conte crashes, travamentos e `device removed` por tentativa, além da evolução de VRAM, commit e qualidade das texturas |

- **Para o C**, execute três voltas com `r0 → base → fsr31`, `base → fsr31 → r0` e `fsr31 → r0 → base`. São três tentativas válidas por braço. Use 1080p e Series S quando as condições do relato forem desconhecidas. Anote a condição original se divergir e mantenha saída, console e cap iguais no contraste. `r0` conserva o upscaler do título a dois terços da saída. A comparação com FSR também muda a escala interna. [Desenho e regras de leitura](STAGE_A_RUNBOOK.md#tm2-desenho)
- **Para a resolução**, faça o par completo em cada cenário com três tentativas válidas por braço, alternando os dois. Use uma referência aquecida por resolução. Se o piloto usou outra saída, aqueça e meça o braço 1080p para este par. Mantenha a mesma escala relativa do FSR e registre a saída, a escala e a resolução interna efetiva, usando `max_render` como teto do contexto. Teste orçamentos e Series X separadamente, se a captura indicar pressão. [A4 no roteiro](STAGE_A_RUNBOOK.md#a4--p03-pressão-de-memória-um-fator-por-vez-s5-e-s6)
- **Para estabilidade**, uma partida A e uma sessão E funcionam como triagem. Complete três tentativas válidas por condição para confirmar uma comparação e preserve todas as tentativas na contagem de crashes. Se um crash exigir DRED, repita em uma sessão de diagnóstico separada, fora do resultado de FPS. [Cenários e tratamento de crashes](STAGE_A_RUNBOOK.md#5-cenários) · [A6 no roteiro](STAGE_A_RUNBOOK.md#a6--estabilidade-todas-as-sessões)

### Em cada tentativa

Após carregar os blocos da sessão, a janela normal fica em `P:\larp-bench\pkg` e a janela do PresentMon usa caminhos absolutos. A sequência abaixo é para a primeira tentativa do braço `base` em C com Series S. Ajuste a data, o braço e a repetição em cada tentativa.

1. Na janela normal, defina `$Stem = "$(Get-Date -Format yyyy-MM-dd)_A0_C_base_r1"`.
2. Na janela normal, restaure a referência e o save com `Restore-Tentativa -Config base -Ref base`.
3. Na janela de captura, arme `Start-Captura -Stem "$(Get-Date -Format yyyy-MM-dd)_A0_C_base_r1" -Segundos 120`. Confirme que o nome corresponde ao da janela normal. [Comandos para os outros cenários](STAGE_A_RUNBOOK.md#4-procedimento-de-uma-tentativa)
4. Na janela normal, use `Start-Larp -Stem $Stem -Ref base -Opcoes '--console series-s'`. Carregue o save e pressione **Alt+Shift+F11** no começo do percurso. Em D e E, a sequência é a mesma com outra duração. Em A, a captura começa antes do jogo e o marcador de controle liberado define o fim útil.
5. Depois de sair do jogo, na janela normal use `Save-Tentativa -Stem $Stem`. Confira manifesto, provider, resolução e horários de compilação. Preencha `anotacoes.csv` mesmo se a tentativa for inválida. Anote pop-in, perda de nitidez, travamento ou crash com horário aproximado. [Critérios de validade e arquivos da sessão](STAGE_A_RUNBOOK.md#8-rodada-inválida)

## O que fica gravado

| Origem | Coleta automática | Leitura e validação |
|---|---|---|
| PresentMon | Horário local de captura, processo, swap chain, modo de apresentação, intervalos de chamadas a Present e de exibição, latência até exibição, `MsGPUBusy` quando disponível | Guarda o CSV bruto. `MsGPUBusy` representa atividade da GPU. FPS de apresentação inclui presents sem exibição |
| Analisador PowerShell | FPS exibido e de apresentação, descartes, 1%/0,1% low, P95/P99, travamentos acima de 100/250 ms por minuto e primeiro/último `Present` em UTC | Use o offset da sessão. Para resumir os braços, passe `-Anotacoes` com a lista de tentativas marcadas como válidas. O resumo agrega por braço |
| `play.log` e arquivos da tentativa | Preparação CPU, espera GPU, pipelines em construção, `LOCAL`/`NON_LOCAL`, commit do processo e do sistema, orçamento e recusas do pager, manifesto, `runs=`, marcadores de estabilidade, início UTC e código de saída | Cruzamento com os limites UTC é feito na análise. O PowerShell de CSV não extrai os campos de memória ou do log e não resume `MsGPUBusy` |
| Registro do mantenedor | — | Save, trajeto, FG efetiva, saída e escala, cap, pop-in/nitidez, sintoma visual, motivo de invalidação e contagem de crashes e tentativas. Se faltar o marcador automático de A, anote o primeiro controle liberado |

Compare mediana e faixa das tentativas, com P99 em ms e 1% low junto aos FPS. Intervalos sobrepostos deixam o contraste inconclusivo. Compare C e D com o alvo de 33,3 ms por quadro e confira se ganhos em FPS vieram acompanhados de menos travamentos e da nitidez esperada. Entregue CSV, logs, ambiente, anotações e, após conferência do conteúdo, os arquivos de diagnóstico. [Análise e entrega](STAGE_A_RUNBOOK.md#10-o-que-entregar)

Para interpretar pressão de memória e decidir o próximo ensaio, consulte [diagnóstico da RC4](RC4_DIAGNOSTICS.md).
