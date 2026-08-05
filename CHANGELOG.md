# Changelog

## 0.24.0 - 2026-08-06

- Build Apache Thrift Compiler 0.24.0 from the pinned official source revision
  in GitHub Actions instead of storing native binaries in the repository.
- Bundle Windows x86/x64/Arm64, Linux x86/x64/Arm64, and macOS x64/Arm64 tools.
- Test packed NuGet consumption on Windows, Linux, and macOS x64/Arm64 hosts,
  with additional x86 execution tests on x64 runners.
- Publish fully tested `v*` releases to NuGet.org.
- Generate C# during normal and Visual Studio design-time builds.
- Select the `net8`, `net9`, or `net10` generator option automatically.
- Support `netstandard2.0`, `netstandard2.1`, `net8.0`, `net9.0`, and `net10.0`
  consumer projects.
- Support incremental generation, multiple IDL files, include paths, recursive
  generation, strict mode, custom generator options, and additional arguments.
- Keep generated sources under `obj` and remove them during clean.
