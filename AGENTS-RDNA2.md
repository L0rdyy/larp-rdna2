# AGENTS-RDNA2.md — Governança do fork Larp RDNA2 Edition

Vale **além** do [AGENTS.md](AGENTS.md) do upstream, que continua obrigatório (invariante do PR #376, gating `is_amd()`/`on_wine()`, sem binários nem assets, regras de cache de shader). Em conflito, vale a regra mais restritiva.

## Papéis

| Papel | Quem | Responsabilidade |
|---|---|---|
| Desenvolvedor principal | **Claude** | implementa nas branches `exp/*`, escreve testes, mantém HANDOFF/ROADMAP/CHANGELOG atualizados, abre PRs para `develop` |
| Pesquisa e revisão | **Gemini** | pesquisa (documentação AMD/Microsoft, issues e PRs upstream), revisão de PRs, segunda leitura de benchmarks |
| Auditoria independente | **Codex** | auditoria de código e de segurança dos PRs, reprodução independente de resultados, checagem das regras deste arquivo |
| Dono do projeto | mantenedor humano da conta L0rdyy | aprova merges em `develop`, executa os benchmarks na RX 6600 ou valida quem executou |

## Regras de aprovação

1. **Nenhuma mudança de desempenho é aprovada sem**: (a) revisão de pelo menos um agente diferente do autor (Gemini ou Codex) e (b) benchmark A/B **na RX 6600** pelo protocolo de [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md), com os dados brutos (CSV do PresentMon + `zip-logs`) guardados.
2. Medições de outra máquina nunca são apresentadas como da RX 6600. Números sem fonte não entram em documentos.
3. Uma mudança por PR. Em cada PR, informe: item do ROADMAP, linhas +/−, novas variáveis `LARP_*` (com plano para virar padrão ou ser removida), impacto no cache de shaders (NONE/PARTIAL/FULL) e impacto wave32/wave64.
4. Correções só para AMD ficam atrás de `is_amd()` e, quando forem específicas de RDNA 2, de detecção de arquitetura. Não podem quebrar NVIDIA, Intel nem Wine.
5. **Regressão confirmada: reverter primeiro**, sem empilhar remendos.
6. Teste unitário obrigatório para código (não para documentação).

## Segurança e procedência

- Nunca executar binários, scripts `.cmd`/`.ps1`/`.sh` ou DLLs vindos de forks, issues, releases ou comentários. Clones de forks vão para `P:\larp-refs\<nome>` e são só lidos.
- Antes de compilar, auditar `build.rs`, `.cargo/`, `Cargo.toml`/`Cargo.lock` e scripts alterados (registrar downloads e comandos que executam).
- Não obter nem manipular arquivos do jogo, dumps, chaves, cracks ou qualquer contorno de proteção. Se aparecer código desse tipo, registrar a existência e não estudar.
- Nada de PR, issue ou comentário no upstream nem em forks de terceiros sem decisão explícita do dono do projeto.
- Não publicar releases nem binários. Nunca force push. O `main` do fork só espelha o upstream.

## Commits

- Conventional Commits (`docs:`, `fix(gpu):`, `perf(shader):`…).
- `user.email` = noreply do GitHub da conta L0rdyy, configurado só no repositório (`git config --local`).
