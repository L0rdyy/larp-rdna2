# Larp RDNA2 Edition

Fork de [larpcity/larp](https://github.com/larpcity/larp) (GPL-3.0-or-later) dedicado a medir e melhorar o desempenho em **AMD Radeon RX 6600 (RDNA 2, 8 GB)** com **16 GB de RAM** no Windows 11.

> **Estado:** fase de auditoria e documentação. **Não há builds, releases nem binários deste fork.** Nada aqui altera o pipeline gráfico. O README original do upstream fica intacto em [README.md](README.md).

## Base

| | |
|---|---|
| Tag | `v1.3.1-amd-rc.4` (pré-release "Windows AMD [Test]" de 2026-12-10) |
| Commit | `2554c234e05ef6e748407c03727e47ebd8eebe6f` |
| Branch de integração | `develop` |

## Documentos

| Documento | Conteúdo |
|---|---|
| [HANDOFF.md](HANDOFF.md) | estado, branches, ferramentas, bloqueios, próximos passos |
| [ROADMAP.md](ROADMAP.md) | prioridades P0–P4 com evidência no código |
| [CHANGELOG.md](CHANGELOG.md) | mudanças deste fork |
| [AGENTS-RDNA2.md](AGENTS-RDNA2.md) | governança (pessoas e agentes de IA) |
| [docs/rdna2/TECHNICAL_AUDIT.md](docs/rdna2/TECHNICAL_AUDIT.md) | auditoria da base com arquivo:linha |
| [docs/rdna2/FORK_COMPARISON.md](docs/rdna2/FORK_COMPARISON.md) | comparação com forks AMD/RDNA 2 |
| [docs/rdna2/ARCHITECTURE.md](docs/rdna2/ARCHITECTURE.md) | arquitetura do ponto de vista de desempenho |
| [docs/rdna2/RDNA2_OPTIMIZATION.md](docs/rdna2/RDNA2_OPTIMIZATION.md) | notas de hardware RDNA 2 |
| [docs/rdna2/BENCHMARKS.md](docs/rdna2/BENCHMARKS.md) | protocolo reproduzível e tabela para a RX 6600 |
| [docs/rdna2/BUILD_GUIDE.md](docs/rdna2/BUILD_GUIDE.md) | auditoria dos scripts de build e como compilar |
| [profiles/rx6600-8gb.example.ini](profiles/rx6600-8gb.example.ini) | perfil **experimental proposto** (não é lido pelo programa) |

Os nomes `AGENTS.md`, `README.md` e `docs/architecture.md` já existem no upstream. Para não sobrescrevê-los nem gerar conflitos de merge (no Windows, `docs/ARCHITECTURE.md` e `docs/architecture.md` seriam o mesmo arquivo), as versões do fork usam o sufixo `-RDNA2` ou a pasta `docs/rdna2/`.

## Regras

- Só compilar a partir do código-fonte; nunca executar binários pré-compilados de terceiros.
- Nenhum arquivo do jogo, dump, chave ou mecanismo de contorno de proteção entra neste repositório.
- Nenhuma mudança de desempenho é aceita sem benchmark na RX 6600 e revisão ([AGENTS-RDNA2.md](AGENTS-RDNA2.md)).

## Licença

GPL-3.0-or-later, como o upstream ([LICENSE](LICENSE)).
