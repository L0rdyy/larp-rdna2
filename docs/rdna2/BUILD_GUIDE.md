# Guia de build — Larp RDNA2 Edition

## 1. Auditoria dos scripts de build (feita na Missão 1, tag `v1.3.1-amd-rc.4`)

| Arquivo | O que faz | Baixa algo? | Executa comandos? |
|---|---|---|---|
| `.cargo/config.toml` | define `TRACY_CLIENT_SYS_CXXFLAGS=-DTRACY_NO_CALLSTACK` (só para o recurso `tracy`) | não | não |
| `rust-toolchain.toml` | fixa Rust **1.98.1**, alvo `x86_64-pc-windows-msvc`, `rustfmt` + `clippy` | o rustup baixa o toolchain oficial | — |
| `apps/larp/build.rs` | (1) grava o commit (`git rev-parse --short=12 HEAD`, `git diff --quiet HEAD`, `git rev-parse --git-path`) ou `LARP_COMMIT`; (2) em msvc, linka com `/EXPORT:D3D12SDKVersion,DATA`, `/EXPORT:D3D12SDKPath,DATA`, `/DELAYLOAD:winmm.dll`, `/DELAYLOAD:d3d12.dll`, `delayimp.lib`; (3) compila `shaders/replace/<16hex>.<stage>.hlsl` com **dxc** (`DXC`, senão o `dxc.exe` mais novo em `C:\Program Files (x86)\Windows Kits\10\bin\*\x64`, senão o PATH), flags `-nologo -T <cs|ps|vs|ms>_6_6 -E main -HV 2021 -O3 -Qstrip_reflect -Qstrip_debug`, até 4 jobs em paralelo (`LARP_DXC_JOBS`). **Escreve em `<repo>/target/shader-replace`**, mesmo com `CARGO_TARGET_DIR` apontando para outro lugar | não | `git`, `dxc` |
| `crates/larp-core/build.rs` | lê `locales/*.json` com um parser próprio e gera `locales.rs` em `OUT_DIR` | não | não |
| `crates/larp-gpu/build.rs` | compila `d3d12ma/D3D12MemAlloc.cpp` e `d3d12ma/shim.cpp` (C++17) com o crate `cc` | não | compilador C++ (MSVC `cl.exe`) |
| `crates/larp-gpu/tests/check-d3d12ma-gnu.sh` | teste de build com GNU (não faz parte da build normal) | — | não executado |
| `docs/launchers/*.bat` | launchers do usuário final (não fazem parte da build) | — | não executados |
| `tools/**/*.py` | ferramentas de análise de logs (não fazem parte da build) | — | não executados |

Dependências de terceiros com build script (Cargo.lock, 98 pacotes, todos do crates.io com checksum): `cc`/`find-msvc-tools` (localizam o MSVC), `libmimalloc-sys` (compila o mimalloc C embutido), `blake3` (C/asm SIMD via `cc`), `windows_x86_64_msvc`/`windows-targets` (bibliotecas de importação embutidas), `proc-macro2`, `quote`, `thiserror`, `libc`, `rustversion` (sondagem da versão do rustc), `tracy-client-sys` (só com o recurso `tracy`). **Nenhum baixa nada durante a build**; tudo vem do `cargo fetch`.

Arquivo binário versionado: `crates/larp-formats/src/bcpack-tables.bin` (tabelas de dados BCPack; não executável).

## 2. Requisitos

| Requisito | Versão | Onde obter |
|---|---|---|
| Rust | 1.98.1 (automático via `rust-toolchain.toml`) | rustup oficial (`static.rust-lang.org`) |
| Visual Studio 2022 Build Tools | workload "Desktop development with C++" (MSVC v143, `link.exe`, `delayimp.lib`) | Microsoft |
| Windows 11 SDK | 10.0.26100 ou mais novo (traz `dxc.exe` em `Windows Kits\10\bin\<ver>\x64`) | Microsoft |
| Espaço | ~5 GB para `target/` e ~1 GB para o toolchain | P: |

Em runtime (não necessário para compilar): Agility SDK `D3D12Core.dll` em `D3D12\` ao lado do `larp.exe` (`apps/larp/src/agility.rs`), o runtime do FSR (`fsr\amd_fidelityfx_loader_dx12.dll`) e o jogo do próprio usuário.

## 3. Comandos (sem alterar configuração global)

PowerShell, tudo em P: e só na sessão atual:

```powershell
# toolchain local (uma vez)
$env:RUSTUP_HOME = 'P:\larp-tools\rustup'
$env:CARGO_HOME  = 'P:\larp-tools\cargo'
# rustup-init.exe baixado de https://static.rust-lang.org/rustup/dist/x86_64-pc-windows-msvc/rustup-init.exe
# conferir SHA-256 com o .sha256 publicado ao lado
P:\larp-tools\dl\rustup-init.exe -y --no-modify-path --default-host x86_64-pc-windows-msvc --default-toolchain none --profile minimal

# cada sessão
$env:RUSTUP_HOME = 'P:\larp-tools\rustup'
$env:CARGO_HOME  = 'P:\larp-tools\cargo'
$env:CARGO_TARGET_DIR = 'P:\larp-build\target'
$env:Path = "P:\larp-tools\cargo\bin;$env:Path"
# (com MSVC instalado: abrir "x64 Native Tools" ou rodar vcvars64.bat nesta sessão)

# fonte numa worktree em P: (o build.rs escreve em <repo>\target\shader-replace)
git -C P:\larp-rdna2 worktree add --detach P:\larp-build\rc4-src v1.3.1-amd-rc.4
Set-Location P:\larp-build\rc4-src
cargo fetch --locked
cargo build --release --locked -p larp
Get-FileHash P:\larp-build\target\release\larp.exe -Algorithm SHA256
```

Checks do projeto (`docs/architecture.md`): `cargo test --workspace`, `cargo check --workspace --features diagnostics`, `cargo build --release -p larp`.

## 4. Resultado da Missão 1 (2026-12-11)

| Passo | Resultado |
|---|---|
| rustup-init | SHA-256 `38027d51d69a5d05493627a0634dbea52d6cd793c8f072d2373d3f4163eec7db` (confere com o `.sha256` oficial; o executável não é assinado via Authenticode). Instalado em `P:\larp-tools` sem modificar o PATH (`--no-modify-path`) |
| Toolchain | `rustc 1.98.1 (48a229cea 2026-09-01)`, LLVM 22.1.8, `cargo 1.98.1` (instalado automaticamente pelo `rust-toolchain.toml`) |
| `cargo fetch --locked` | OK (exit 0) |
| `cargo build --release --locked -p larp` | **FALHOU em 11 s**, exit 101 |

Erro exato (`P:\larp-build\build-release.log`):

```text
error: linker `link.exe` not found
  = note: program not found
note: the msvc targets depend on the msvc linker but `link.exe` was not found
note: please ensure that Visual Studio 2017 or later, or Build Tools for Visual Studio were installed with the Visual C++ option
error: could not compile `quote` (build script) due to 1 previous error
error: could not compile `proc-macro2` (build script) due to 1 previous error
error: could not compile `thiserror` (build script) due to 1 previous error
```

**Bloqueio:** MSVC Build Tools e Windows SDK não estão instalados (não existem `C:\Program Files (x86)\Windows Kits\10` nem uma instalação do Visual Studio), e não há `dxc`. Mesmo com o `link.exe`, a build pararia no `cc` (D3D12MA, mimalloc, blake3) e no `apps/larp/build.rs` (dxc). Sem binário, não há hash.

Alternativas avaliadas e descartadas como "build de referência":
- alvo `x86_64-pc-windows-gnu`: não é o alvo do projeto (`rust-toolchain.toml`), não liga `delayimp.lib`/exports D3D12, e a build ainda exige dxc;
- `xwin` + `lld-link` + `clang-cl`: baixa o CRT e o SDK da Microsoft (exige aceitar a licença) e não reproduz a build oficial.

**Para destravar** (precisa de autorização, porque é instalação global): VS 2022 Build Tools com `--installPath P:\VSBuildTools` e os componentes `Microsoft.VisualStudio.Workload.VCTools` + `Microsoft.VisualStudio.Component.Windows11SDK.26100`. O cache do instalador e partes do SDK ainda vão para C: (estimativa de 2–4 GB). Com ~9 GB livres em C:, é viável, mas apertado.
