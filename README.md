# Thrift.BuildTools

`Thrift.BuildTools` adds automatic Apache Thrift C# code generation to SDK-style
MSBuild projects on Windows, Linux, and macOS. Version 0.24.0 bundles Apache
Thrift Compiler 0.24.0 binaries built by GitHub Actions from the fixed official
Apache source revision.

Generated C# files are written under `obj`, participate in normal and Visual
Studio design-time builds, and are removed by `dotnet clean`. Generated sources
do not need to be committed.

## Install

```powershell
dotnet add package ApacheThrift --version 0.24.0
dotnet add package Thrift.BuildTools --version 0.24.0
```

For applications, keep the build package private:

```xml
<PackageReference Include="ApacheThrift" Version="0.24.0" />
<PackageReference Include="Thrift.BuildTools"
                  Version="0.24.0"
                  PrivateAssets="all" />
```

## Add contracts

```xml
<ItemGroup>
  <Thrift Include="Contracts\**\*.thrift" />
</ItemGroup>
```

Each contract is generated before `CoreCompile`. The generated files are added
to the same Roslyn compilation, including Visual Studio design-time builds.

The default generator is `netstd` with `pascal` and `async_postfix`. The package
supports `netstandard2.0`, `netstandard2.1`, `net8.0`, `net9.0`, and `net10.0`
consumer projects. Modern .NET targets automatically receive the matching
`net8`, `net9`, or `net10` Thrift generator option.

## Configuration

```xml
<PropertyGroup>
  <ThriftStrict>true</ThriftStrict>
  <ThriftRecursive>false</ThriftRecursive>
  <ThriftGeneratorOptions>net10,pascal,async_postfix</ThriftGeneratorOptions>
  <ThriftAdditionalArguments>--allow-64bit-consts</ThriftAdditionalArguments>
</PropertyGroup>

<ItemGroup>
  <ThriftIncludePath Include="$(MSBuildProjectDirectory)\SharedContracts" />
</ItemGroup>
```

| Setting | Default | Purpose |
| --- | --- | --- |
| `ThriftBuildToolsEnabled` | `true` | Enables code generation. |
| `ThriftGeneratorOptions` | Target-specific | Overrides all `netstd` generator options. |
| `ThriftStrict` | `false` | Enables strict compiler warnings. |
| `ThriftRecursive` | `false` | Generates contracts referenced by `include`. |
| `ThriftAdditionalArguments` | Empty | Adds advanced compiler arguments. |
| `ThriftToolsOs` | Detected | Overrides the packaged tool OS (`windows`, `linux`, or `macosx`). |
| `ThriftToolsCpu` | Detected | Overrides the packaged tool CPU (`x86`, `x64`, or `arm64`). |
| `ThriftCompilerPath` | Matching bundled compiler | Overrides the compiler executable or command. |
| `ThriftCompilerUsePathLookup` | `false` | Resolves `ThriftCompilerPath` as a command through `PATH`. |
| `ThriftExpectedCompilerVersion` | `0.24.0` | Required version when resolving the compiler through `PATH`. |

All `.thrift` files that produce C# should normally be included as `Thrift`
items. Contract base file names must be unique within a consuming project.

## Platform support

The package follows the native tool directory convention used by `Grpc.Tools`
and adds Arm64 variants for Windows and macOS:

| Build host | Architectures | Package directories |
| --- | --- | --- |
| Windows | x86, x64, Arm64 | `windows_x86`, `windows_x64`, `windows_arm64` |
| Linux | x86, x64, Arm64 | `linux_x86`, `linux_x64`, `linux_arm64` |
| macOS | x64, Arm64 | `macosx_x64`, `macosx_arm64` |

The matching compiler is selected from the package using the build host OS and
`RuntimeInformation.OSArchitecture`. No compiler download occurs during restore
or build.

An explicit compiler can still be selected, including one resolved through
`PATH`:

```xml
<PropertyGroup>
  <ThriftCompilerPath>thrift</ThriftCompilerPath>
  <ThriftCompilerUsePathLookup>true</ThriftCompilerUsePathLookup>
</PropertyGroup>
```

When PATH lookup is enabled, the build verifies that the command reports
Apache Thrift Compiler 0.24.0.

## Build and test this package

```powershell
dotnet build Thrift.BuildTools.slnx -c Release
```

The repository intentionally contains no native executable. Each tool directory
contains only a placeholder README. The GitHub Actions workflow checks out the
official Apache Thrift `v0.24.0` source at the pinned commit, builds all eight
native variants, verifies their executable formats, and stages them into those
directories before `dotnet pack`.

The packed package is tested on Windows, Linux, and macOS x64/Arm64 hosts. The
x86 Windows and Linux tools are additionally executed on x64 runners. Tests
cover every supported target framework, incremental generation, clean, and
Visual Studio design-time generation.

Pushing a tag matching the package version, for example `v0.24.0`, publishes
the tested package to NuGet.org. Configure a NuGet.org trusted publishing policy
for `.github/workflows/ci.yml`, then define a `NUGET_USER` Actions secret with
the NuGet.org profile name (not the email address). The workflow exchanges its
GitHub OIDC token for a short-lived NuGet API key during publication.

## Licensing

This project is licensed under Apache-2.0. The packaged compiler is built from
Apache Thrift source and distributed under the Apache Thrift license. See
`THIRD-PARTY-NOTICES.md` and the packaged Apache Thrift `LICENSE` and `NOTICE`
files.

`Thrift.BuildTools` is an independent community project and is not affiliated
with or endorsed by the Apache Software Foundation.
