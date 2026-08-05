[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet(
        "windows_x86",
        "windows_x64",
        "windows_arm64",
        "linux_x86",
        "linux_x64",
        "linux_arm64",
        "macosx_x64",
        "macosx_arm64"
    )]
    [string] $Platform,

    [Parameter(Mandatory)]
    [string] $SourceDirectory
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$source = (Resolve-Path -LiteralPath $SourceDirectory).Path
$buildDirectory = Join-Path $root "artifacts/build/$Platform"
$nativeRoot = Join-Path $root "artifacts/native"
$outputDirectory = Join-Path $nativeRoot $Platform
$options = Join-Path $PSScriptRoot "ThriftCompilerOptions.cmake"

if (Test-Path -LiteralPath $buildDirectory) {
    Remove-Item -LiteralPath $buildDirectory -Recurse -Force
}
if (Test-Path -LiteralPath $outputDirectory) {
    Remove-Item -LiteralPath $outputDirectory -Recurse -Force
}

New-Item -ItemType Directory -Force -Path $buildDirectory, $outputDirectory | Out-Null
$configureArguments = @("-S", $source, "-B", $buildDirectory, "-C", $options)
$buildArguments = @("--build", $buildDirectory, "--target", "thrift-compiler", "--parallel", "2")

if ($Platform.StartsWith("windows_", [StringComparison]::Ordinal)) {
    if ([string]::IsNullOrWhiteSpace($env:FLEX_EXECUTABLE) -or [string]::IsNullOrWhiteSpace($env:BISON_EXECUTABLE)) {
        throw "FLEX_EXECUTABLE and BISON_EXECUTABLE must be set for a Windows build."
    }

    $architecture = switch ($Platform) {
        "windows_x86" { "Win32" }
        "windows_x64" { "x64" }
        "windows_arm64" { "ARM64" }
    }
    $configureArguments += @(
        "-G", "Visual Studio 17 2022",
        "-A", $architecture,
        "-DWITH_MT=ON",
        "-DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded",
        "-DFLEX_EXECUTABLE=$($env:FLEX_EXECUTABLE)",
        "-DBISON_EXECUTABLE=$($env:BISON_EXECUTABLE)"
    )
    $buildArguments += @("--config", "Release")
    $compiler = Join-Path $buildDirectory "compiler/cpp/bin/Release/thrift.exe"
    $destination = Join-Path $outputDirectory "thrift.exe"
}
elseif ($Platform.StartsWith("linux_", [StringComparison]::Ordinal)) {
    $configureArguments += @("-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release")
    switch ($Platform) {
        "linux_x86" {
            $configureArguments += @(
                "-DCMAKE_C_COMPILER=gcc",
                "-DCMAKE_CXX_COMPILER=g++",
                "-DCMAKE_C_FLAGS=-m32",
                "-DCMAKE_CXX_FLAGS=-m32",
                "-DCMAKE_EXE_LINKER_FLAGS=-m32 -static-libgcc -static-libstdc++"
            )
        }
        "linux_x64" {
            $configureArguments += @(
                "-DCMAKE_C_COMPILER=gcc",
                "-DCMAKE_CXX_COMPILER=g++",
                "-DCMAKE_EXE_LINKER_FLAGS=-static-libgcc -static-libstdc++"
            )
        }
        "linux_arm64" {
            $configureArguments += @(
                "-DCMAKE_SYSTEM_NAME=Linux",
                "-DCMAKE_SYSTEM_PROCESSOR=aarch64",
                "-DCMAKE_C_COMPILER=aarch64-linux-gnu-gcc",
                "-DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++",
                "-DCMAKE_EXE_LINKER_FLAGS=-static-libgcc -static-libstdc++"
            )
        }
    }
    $compiler = Join-Path $buildDirectory "compiler/cpp/bin/thrift"
    $destination = Join-Path $outputDirectory "thrift"
}
else {
    $architecture = if ($Platform -eq "macosx_x64") { "x86_64" } else { "arm64" }
    $deploymentTarget = if ($Platform -eq "macosx_x64") { "10.15" } else { "11.0" }
    $configureArguments += @(
        "-G", "Ninja",
        "-DCMAKE_BUILD_TYPE=Release",
        "-DCMAKE_OSX_ARCHITECTURES=$architecture",
        "-DCMAKE_OSX_DEPLOYMENT_TARGET=$deploymentTarget"
    )
    $compiler = Join-Path $buildDirectory "compiler/cpp/bin/thrift"
    $destination = Join-Path $outputDirectory "thrift"
}

& cmake @configureArguments
if ($LASTEXITCODE -ne 0) {
    throw "CMake configure failed for $Platform."
}

& cmake @buildArguments
if ($LASTEXITCODE -ne 0) {
    throw "CMake build failed for $Platform."
}

if (-not (Test-Path -LiteralPath $compiler)) {
    throw "The compiler output '$compiler' was not produced."
}

Copy-Item -LiteralPath $compiler -Destination $destination
if (!$Platform.StartsWith("windows_", [StringComparison]::Ordinal)) {
    & chmod +x $destination
    if ($LASTEXITCODE -ne 0) {
        throw "Could not make '$destination' executable."
    }
}

& (Join-Path $PSScriptRoot "Verify-NativeCompiler.ps1") -Path $destination -Platform $Platform
if ($LASTEXITCODE -ne 0) {
    throw "Native compiler verification failed for $Platform."
}

Write-Host "Built $Platform compiler: $destination"
