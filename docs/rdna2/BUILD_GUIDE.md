# Guia de build — Larp RDNA2 Edition

> Revisão 2 (2026-12-11): build de referência concluída depois da instalação autorizada de MSVC, Windows SDK e dxc em P:. As seções 2–4 foram reescritas com versões, hashes, ocupação no C:, ambiente só da sessão, instruções de runtime e resultados da build e dos testes.

## 1. Auditoria dos scripts de build (feita na Missão 1, tag `v1.3.1-amd-rc.4`)

| Arquivo | O que faz | Baixa algo? | Executa comandos? |
|---|---|---|---|
| `.cargo/config.toml` | define `TRACY_CLIENT_SYS_CXXFLAGS=-DTRACY_NO_CALLSTACK` (só para o recurso `tracy`) | não | não |
| `rust-toolchain.toml` | fixa Rust **1.98.1**, alvo `x86_64-pc-windows-msvc`, `rustfmt` + `clippy` | o rustup baixa o toolchain oficial | — |
| `apps/larp/build.rs` | (1) grava o commit (`git rev-parse --short=12 HEAD`, `git diff --quiet HEAD`, `git rev-parse --git-path`) ou `LARP_COMMIT`; (2) em msvc, linka com `/EXPORT:D3D12SDKVersion,DATA`, `/EXPORT:D3D12SDKPath,DATA`, `/DELAYLOAD:winmm.dll`, `/DELAYLOAD:d3d12.dll`, `delayimp.lib`; (3) compila `shaders/replace/<16hex>.<stage>.hlsl` com **dxc** (`DXC`, senão o `dxc.exe` mais novo em `C:\Program Files (x86)\Windows Kits\10\bin\*\x64`, senão o PATH), flags `-nologo -T <cs|ps|vs|ms>_6_6 -E main -HV 2021 -O3 -Qstrip_reflect -Qstrip_debug`, em paralelo: padrão min(núcleos, 4) jobs, `LARP_DXC_JOBS` sobrescreve (1–16). **Escreve em `<repo>/target/shader-replace`**, mesmo com `CARGO_TARGET_DIR` apontando para outro lugar | não | `git`, `dxc` |
| `crates/larp-core/build.rs` | lê `locales/*.json` com um parser próprio e gera `locales.rs` em `OUT_DIR` | não | não |
| `crates/larp-gpu/build.rs` | compila `d3d12ma/D3D12MemAlloc.cpp` e `d3d12ma/shim.cpp` (C++17) com o crate `cc` | não | compilador C++ (MSVC `cl.exe`) |
| `crates/larp-gpu/tests/check-d3d12ma-gnu.sh` | teste de build com GNU (não faz parte da build normal) | — | não executado |
| `docs/launchers/*.bat` | launchers do usuário final (não fazem parte da build) | — | não executados |
| `tools/**/*.py` | ferramentas de análise de logs (não fazem parte da build) | — | não executados |

Dependências de terceiros com build script (Cargo.lock: 98 pacotes no total, 87 do registro crates.io com checksum, 11 do próprio workspace): `cc`/`find-msvc-tools` (localizam o MSVC), `libmimalloc-sys` (compila o mimalloc C embutido), `blake3` (C/asm SIMD via `cc`), `windows_x86_64_msvc`/`windows-targets` (bibliotecas de importação embutidas), `proc-macro2`, `quote`, `thiserror`, `libc`, `rustversion` (sondagem da versão do rustc), `tracy-client-sys` (só com o recurso `tracy`). **Nenhum baixa nada durante a build**; tudo vem do `cargo fetch`.

Arquivo binário versionado: `crates/larp-formats/src/bcpack-tables.bin` (tabelas de dados BCPack; não executável).

## 2. Requisitos e versões usadas na build de referência

| Requisito | Usado em 2026-12-11 | Origem (oficial) e verificação |
|---|---|---|
| Rust | **1.98.1** (`48a229cea 2026-09-01`), LLVM 22.1.8, cargo 1.98.1, via `rust-toolchain.toml` | `rustup-init.exe` de `static.rust-lang.org`; SHA-256 `38027d51…ec7db` igual ao `.sha256` publicado |
| VS 2022 Build Tools | componente `Microsoft.VisualStudio.Component.VC.Tools.x86.x64`; **MSVC 14.44.35207** (`cl.exe` 19.44.35230.0) | `https://aka.ms/vs/17/release/vs_buildtools.exe`, Authenticode **Valid** (CN=Microsoft Corporation), SHA-256 `93BADD0A5CD03CF0CD91B881A9C2E1F7513B5E7A8A698A2468BC2FA8B3DE4F96` |
| Windows 11 SDK | **10.0.26100.9457** (pasta `10.0.26100.0`), recurso `OptionId.DesktopCPPx64` | `https://go.microsoft.com/fwlink/?linkid=2382321` (página oficial de downloads do SDK), `winsdksetup.exe` Authenticode **Valid**, SHA-256 `B0BDBAD38AE74C40CCAE8CDBCF229807627FBA2BC3100BE28301C4BA884F755E` |
| dxc (build) | **o do SDK**: `dxcompiler 1.9.2602.17` em `P:\larp-tools\WindowsKits\bin\10.0.26100.0\x64\dxc.exe` (Authenticode Valid). É o que a CI (`windows-latest` + Windows SDK) e o comentário de `apps/larp/build.rs` pressupõem | — |
| dxc (alternativo, **não usado** na build) | `dxcompiler 1.10.2611.19`, release `v1.10.2611` | `github.com/microsoft/DirectXShaderCompiler/releases`, `dxc_2026_11_26.zip` SHA-256 `c3a3a2ae…4f113` (igual ao digest da release), `dxc.exe` Authenticode Valid; em `P:\larp-tools\dxc`. Uma versão diferente de dxc pode gerar DXIL diferente nos shaders de substituição |
| Agility SDK (só em runtime) | não incluído. A **configuração do ensaio** é `D3D12\D3D12Core.dll` 1.620 ao lado do `larp.exe`: o larp exporta `D3D12SDKVersion` **620** (`apps/larp/src/agility.rs:24`), mas `choose` (`agility.rs:26-51`) usa o runtime do Windows se a DLL faltar (ou com `LARP_AGILITY=0`) e pede a versão da DLL se ela for outra; nesses casos escreve `D3D12 runtime: asking Windows for SDK version ...` no stderr | pacote NuGet `Microsoft.Direct3D.D3D12` 1.620.x (Microsoft); registrar versão e SHA-256 ao montar o pacote de teste |

### Onde ficou cada coisa

| Caminho | Tamanho | Conteúdo |
|---|---|---|
| `P:\larp-tools\vsbt` | 1,7 GB | VS Build Tools (`--installPath`) |
| `P:\larp-tools\vs-cache` | 578 MB | cache de pacotes do VS Installer (`--path cache=`) |
| `P:\larp-tools\vs-shared` | 0 | componentes compartilhados (`--path shared=`) |
| `P:\larp-tools\WindowsKits` | 1,4 GB | Windows SDK (`/installpath`); o registro `KitsRoot10` aponta para cá |
| `P:\larp-tools\dxc` | 74 MB | dxc do GitHub (alternativo) |
| `P:\larp-tools\rustup`, `P:\larp-tools\cargo` | 614 MB, 283 MB | toolchain Rust e cache do registro |
| `P:\larp-build\target` | 4,7 GB | saída do cargo (release + debug dos testes) |

**O que ficou inevitavelmente no C:** (arquivos criados em 2026-12-11; nada existente foi removido)

| Caminho | Tamanho novo | Motivo |
|---|---|---|
| `C:\Program Files (x86)\Microsoft Visual Studio\Installer` | 174,4 MB (1.040 arquivos) | o VS Installer sempre se instala aí |
| `C:\ProgramData\Microsoft\VisualStudio` | 17,2 MB | estado e instâncias do instalador |
| `C:\ProgramData\Package Cache` | 363 MB | cache dos MSIs do Windows SDK (o Burn não aceita outro caminho) |
| `C:\Windows\Installer` | 27,8 MB (109 arquivos) | cópias de MSI do Windows Installer |
| **Total** | **≈ 582 MB** | — |

Registro: chaves de instalação do VS/SDK em HKLM (`Installed Roots\KitsRoot10 = P:\larp-tools\WindowsKits\`). **PATH e variáveis de ambiente do sistema/usuário não foram alterados.** Espaço livre em C:: 8,53 GB antes e 8,61 GB depois. Essa medida oscila com a atividade do sistema e não serve como métrica; vale a soma da tabela.

A instalação exigiu elevação: um aviso de UAC para o VS Build Tools e outro para o SDK. Os dois instaladores terminaram com exit 0 (VS: 154 s; SDK: 137 s).

```powershell
# comandos de instalação usados (elevados via UAC)
P:\larp-tools\dl\vs\vs_buildtools.exe --installPath "P:\larp-tools\vsbt" --path cache="P:\larp-tools\vs-cache" --path shared="P:\larp-tools\vs-shared" --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --passive --wait --norestart
P:\larp-tools\dl\sdk\winsdksetup.exe /features OptionId.DesktopCPPx64 /installpath "P:\larp-tools\WindowsKits" /quiet /norestart /ceip off /log "P:\larp-build\winsdk-install.log"
```

## 3. Como compilar (ambiente só da sessão)

**Ambiente MSVC**: rodar `vcvars64.bat` como processo filho a partir do PowerShell **não** carrega as variáveis no PowerShell pai. Use uma das duas opções:
- **cmd** (o que foi usado): um `.cmd` que faz `call vcvars64.bat` e chama o cargo no mesmo processo (script abaixo);
- **Developer PowerShell**: `Import-Module "P:\larp-tools\vsbt\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"; Enter-VsDevShell -VsInstallPath "P:\larp-tools\vsbt" -DevCmdArguments "-arch=x64 -host_arch=x64" -SkipAutomaticLocation` ([documentação da Microsoft](https://learn.microsoft.com/visualstudio/ide/reference/command-prompt-powershell)).

`P:\larp-build\build-rc4.cmd` (fora do repositório):

```bat
@echo off
call "P:\larp-tools\vsbt\VC\Auxiliary\Build\vcvars64.bat" || exit /b 90
set RUSTUP_HOME=P:\larp-tools\rustup
set CARGO_HOME=P:\larp-tools\cargo
set CARGO_TARGET_DIR=P:\larp-build\target
set DXC=P:\larp-tools\WindowsKits\bin\10.0.26100.0\x64\dxc.exe
set PATH=P:\larp-tools\cargo\bin;%PATH%
cd /d P:\larp-build\rc4-src || exit /b 91
cargo %*
```

`DXC` precisa ser definido porque o `build.rs` só procura automaticamente em `C:\Program Files (x86)\Windows Kits\10\bin` (o SDK aqui está em P:). O `vcvars64.bat` imprime `'vswhere.exe' is not recognized`: o aviso é inofensivo e o ambiente é inicializado normalmente.

```powershell
# toolchain Rust local (uma vez; tudo em P:, sem mexer no PATH)
$env:RUSTUP_HOME = 'P:\larp-tools\rustup'; $env:CARGO_HOME = 'P:\larp-tools\cargo'
# rustup-init.exe de https://static.rust-lang.org/rustup/dist/x86_64-pc-windows-msvc/rustup-init.exe
# (SHA-256 38027d51d69a5d05493627a0634dbea52d6cd793c8f072d2373d3f4163eec7db, conferido com o .sha256 publicado; sem Authenticode)
P:\larp-tools\dl\rustup-init.exe -y --no-modify-path --default-host x86_64-pc-windows-msvc --default-toolchain none --profile minimal

# fonte numa worktree em P:, detached na tag, sem alterações
git -C P:\larp-rdna2 worktree add --detach P:\larp-build\rc4-src v1.3.1-amd-rc.4
cmd /c "P:\larp-build\build-rc4.cmd build --release --locked -p larp"
cmd /c "P:\larp-build\build-rc4.cmd test --workspace --locked --no-fail-fast"
Get-FileHash P:\larp-build\target\release\larp.exe -Algorithm SHA256
```

Checks do projeto (`docs/architecture.md`): `cargo test --workspace`, `cargo check --workspace --features diagnostics`, `cargo build --release -p larp`. Nesta missão rodei só os dois pedidos: build release e `cargo test --workspace`.

### Uso em runtime da build local (não executado nesta missão)

- **Shaders de substituição**: o `build.rs` grava em `<worktree>\target\shader-replace` (`apps/larp/build.rs`, função `replacements`), mas com `CARGO_TARGET_DIR=P:\larp-build\target` o executável fica em `P:\larp-build\target\release\`. O runtime procura `bin\shader-replace` do pacote, depois `shader-replace` ao lado do exe e na pasta `target` acima dele (`crates/larp-gpu/src/shader_replace.rs:400-444`), e **não acharia** a pasta da worktree. Defina:
  `set LARP_SHADER_REPLACE=P:\larp-build\rc4-src\target\shader-replace`
  e confira no `play.log` a pasta escolhida. Nesta build a pasta tem 160 entradas na raiz (158 arquivos e os diretórios de variantes `heap-2097152` e `nvidia-od`) e **247 arquivos** na árvore: 176 `.dxil`, 64 `.views`, 7 `.interface`.
- Configuração do ensaio: Agility SDK 1.620 (`D3D12\D3D12Core.dll`; sem ela a RC4 roda com o runtime do Windows, `agility.rs:26-51`), runtime do FSR (`fsr\`) e o jogo do próprio usuário. Registre versões e hashes (BENCHMARKS §1).

## 4. Resultados

### Tentativa 1 (2026-12-11, sem MSVC): falhou

``error: linker `link.exe` not found`` (exit 101, 11 s), porque não havia MSVC, Windows SDK nem dxc. Log: `P:\larp-build\build-release.log`.

### Tentativa 2 (2026-12-11, depois de instalar as ferramentas): **sucesso**

| Item | Valor |
|---|---|
| Fonte | `2554c234e05ef6e748407c03727e47ebd8eebe6f` (worktree limpa, `git status` vazio antes e depois) |
| Comando | `cargo build --release --locked -p larp` (via `build-rc4.cmd`, `CARGO_TARGET_DIR` limpo antes) |
| Tempo | **161 s** de relógio (cargo: `Finished release ... in 2m 34s`), Ryzen 5 5500, 12 threads |
| Exit | **0** |
| Avisos | 1: `warning: linker stdout: Criando biblioteca ...\larp.lib e objeto ...\larp.exp` (`linker_messages`). Informativo: os `/EXPORT` de `D3D12SDKVersion`/`D3D12SDKPath` fazem o linker gerar `.lib/.exp`. Nenhum aviso de compilação Rust ou C++ |
| Binário | `P:\larp-build\target\release\larp.exe`, 20.803.072 bytes |
| **SHA-256** | **`0d6f00101b8894d278f3053086c03633c3acb26ab3324b5d0e95881f41543e0a`** |
| Shaders de substituição | `P:\larp-build\rc4-src\target\shader-replace`: 160 entradas na raiz (158 arquivos + 2 diretórios de variantes), 247 arquivos na árvore (176 `.dxil`, 64 `.views`, 7 `.interface`) |
| Log | `P:\larp-build\build-release-2.log` |

O binário **não foi executado** (nem contra o jogo, nem `--version`). A build não é reproduzível bit a bit entre máquinas (caminhos e `debug = "line-tables-only"` entram no PE). O hash identifica **esta** build.

### `cargo test --workspace` (2026-12-11)

| Execução | Resultado |
|---|---|
| `cargo test --workspace --locked` (para no primeiro alvo que falha) | exit 101, 245 s (inclui a compilação debug); log `P:\larp-build\test-workspace.log` |
| `cargo test --workspace --locked --no-fail-fast` | exit 101, 32 s; **1.547 aprovados, 1 falhou, 58 ignorados**; log `P:\larp-build\test-workspace-nff.log` |

Teste obrigatório do PR #376: `pipeline::blobs::tests::legacy_windows_blobs_are_ignored_and_incomplete_identity_reuses_only_memory` **ok**.

**Falha (registrada, não corrigida; o teste não foi alterado):**

| Evidência | Valor |
|---|---|
| Teste | `emit::buffer_tests::gpu::host_float_tests::med3_bit2_matches_baseline_for_all_permutations_and_edge_cases` |
| Alvo / como repetir | `larp-shader --lib` (`cargo test -p larp-shader --lib --locked`, com o mesmo ambiente de `build-rc4.cmd`); resultado do alvo: 153 passed, 1 failed, 4 ignored |
| Mensagem | `assertion left == right failed: hardware med3 signed zeros (v, -0, +0) NaN input 0x7fc00000: expected lo=0x80000000, got 0x00000000` (`left: 0`, `right: 2147483648`), em `crates\larp-shader\src\emit\buffer_tests.rs:1083:33` |
| Hardware | AMD Radeon RX 6600 (driver 32.0.21045.29003), Ryzen 5 5500, Windows 11 Home build 26300. O backend que falhou é o de **hardware**; o log não determina o resultado de WARP para o caso que falhou, porque a asserção do backend de hardware vem antes e interrompe a comparação (`buffer_tests.rs:680-694,869-882,1073-1085`) |
| Caminho testado | `LARP_HOST_FLOAT` bit 2 (`med3` → clamp), **NVIDIA-only em runtime**: a seleção exige `VendorId == 0x10de` (`crates/larp-gpu/src/host.rs:3281-3292`; `docs/environment-variables.md:184`). O teste chama o caminho rápido diretamente, sem passar por essa seleção (`buffer_tests.rs:406-416,1073-1085`) |
| Log | `P:\larp-build\test-workspace-nff.log` (fora do repositório), linhas 1681 (`FAILED`) e 1686-1699 (pânico e resumo do alvo) |
| Fonte | tag base `2554c234`, worktree limpa |

```text
emit::buffer_tests::gpu::host_float_tests::med3_bit2_matches_baseline_for_all_permutations_and_edge_cases
panicked at crates\larp-shader\src\emit\buffer_tests.rs:1083:33:
hardware med3 signed zeros (v, -0, +0) NaN input 0x7fc00000: expected lo=0x80000000, got 0x00000000
```

Leitura: é um teste de GPU que executa o shader traduzido no **hardware local (RX 6600)** e compara o caminho `LARP_HOST_FLOAT` bit 2 (`med3` → clamp) com a linha de base. Com entrada NaN e limites `-0`/`+0`, a RX 6600 devolve `+0` onde o teste espera `-0` (o teste já abre exceção para o WARP nesse caso, mas não para hardware AMD). Esse caminho de float é **exclusivo de NVIDIA em runtime** (`docs/environment-variables.md:184`; a seleção exige `VendorId == 0x10de` em `crates/larp-gpu/src/host.rs:3281-3292`). O teste chama o caminho rápido diretamente e compara hardware e WARP (`buffer_tests.rs:406-416,1073-1085`); a falha foi no backend de hardware, então a falha não afeta o comportamento numa placa AMD. O problema é de portabilidade do teste em máquina com GPU AMD. A CI do upstream roda em `windows-latest`, sem GPU AMD. Candidato a issue/PR upstream (exceção também para hardware não NVIDIA), que **não** foi aberto, porque é proibido nesta missão.
