[CmdletBinding()]
param(
    [string] $Configuration = "Release",
    [string] $PackageVersion = "0.24.0-local",
    [string] $PackagePath,
    [ValidateSet("", "x86", "x64", "arm64")]
    [string] $AdditionalToolCpu = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root "src/Thrift.BuildTools/Thrift.BuildTools.csproj"
$smokeProject = Join-Path $root "tests/Thrift.BuildTools.Smoke/Thrift.BuildTools.Smoke.csproj"
$artifacts = Join-Path $root "artifacts"
$packageOutput = Join-Path $artifacts "package"
$packages = Join-Path $artifacts "packages"
$nugetConfig = Join-Path $PSScriptRoot "NuGet.Test.Config"

New-Item -ItemType Directory -Force -Path $packageOutput, $packages | Out-Null

if ([string]::IsNullOrWhiteSpace($PackagePath)) {
    $existingPackage = Join-Path $packageOutput "Thrift.BuildTools.$PackageVersion.nupkg"
    if (Test-Path -LiteralPath $existingPackage) {
        Remove-Item -LiteralPath $existingPackage -Force
    }

    dotnet pack $project -c $Configuration -p:PackageVersion=$PackageVersion -o $packageOutput
    if ($LASTEXITCODE -ne 0) {
        throw "dotnet pack failed."
    }

    $packageCandidates = @(Get-ChildItem -LiteralPath $packageOutput -Filter "Thrift.BuildTools.$PackageVersion.nupkg")
    if ($packageCandidates.Count -ne 1) {
        throw "Expected exactly one NuGet package but found $($packageCandidates.Count)."
    }
    $package = $packageCandidates[0]
}
else {
    $package = Get-Item -LiteralPath (Resolve-Path -LiteralPath $PackagePath)
    if ($package.Directory.FullName -ne (Resolve-Path -LiteralPath $packageOutput).Path) {
        $destination = Join-Path $packageOutput $package.Name
        Copy-Item -LiteralPath $package.FullName -Destination $destination -Force
        $package = Get-Item -LiteralPath $destination
    }
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead($package.FullName)
try {
    $nuspecEntries = @($archive.Entries | Where-Object FullName -Like "*.nuspec")
    if ($nuspecEntries.Count -ne 1) {
        throw "Expected exactly one nuspec in '$($package.FullName)'."
    }

    $reader = [System.IO.StreamReader]::new($nuspecEntries[0].Open())
    try {
        [xml] $nuspec = $reader.ReadToEnd()
    }
    finally {
        $reader.Dispose()
    }
    $PackageVersion = $nuspec.package.metadata.version

    $requiredEntries = @(
        "buildTransitive/Thrift.BuildTools.props",
        "buildTransitive/Thrift.BuildTools.targets",
        "tools/windows_x86/thrift.exe",
        "tools/windows_x64/thrift.exe",
        "tools/windows_arm64/thrift.exe",
        "tools/linux_x86/thrift",
        "tools/linux_x64/thrift",
        "tools/linux_arm64/thrift",
        "tools/macosx_x64/thrift",
        "tools/macosx_arm64/thrift",
        "README.md",
        "CHANGELOG.md",
        "THIRD-PARTY-NOTICES.md",
        "third-party/apache-thrift/LICENSE",
        "third-party/apache-thrift/NOTICE"
    )

    foreach ($entryName in $requiredEntries) {
        $entry = $archive.GetEntry($entryName)
        if ($null -eq $entry) {
            throw "Package entry '$entryName' is missing."
        }
        if ($entryName.StartsWith("tools/") -and $entry.Length -lt 1024) {
            throw "Packaged compiler '$entryName' is unexpectedly small."
        }
    }
}
finally {
    $archive.Dispose()
}

$cachedBuildToolsPackage = Join-Path $packages "thrift.buildtools/$PackageVersion"
if (Test-Path -LiteralPath $cachedBuildToolsPackage) {
    Remove-Item -LiteralPath $cachedBuildToolsPackage -Recurse -Force
}

dotnet restore $smokeProject `
    -p:UseLocalPackage=true `
    -p:ThriftBuildToolsTestVersion=$PackageVersion `
    --packages $packages `
    --configfile $nugetConfig
if ($LASTEXITCODE -ne 0) {
    throw "Package smoke-test restore failed."
}

dotnet build $smokeProject `
    -c $Configuration `
    --no-restore `
    -p:UseLocalPackage=true `
    -p:ThriftBuildToolsTestVersion=$PackageVersion
if ($LASTEXITCODE -ne 0) {
    throw "Package smoke-test build failed."
}

$targetGuards = [ordered]@{
    "netstandard2.0" = "#if(! NETSTANDARD2_0_OR_GREATER)"
    "netstandard2.1" = "#if(! NETSTANDARD2_0_OR_GREATER)"
    "net8.0" = "#if( NET9_0_OR_GREATER || !NET8_0_OR_GREATER)"
    "net9.0" = "#if( NET10_0_OR_GREATER || !NET9_0_OR_GREATER)"
    "net10.0" = "#if( !NET10_0_OR_GREATER)"
}
$generatedDirectories = @{}
$generatedFiles = @{}
$lastWriteTimes = @{}

foreach ($targetFramework in $targetGuards.Keys) {
    $generatedDirectory = Join-Path $root "tests/Thrift.BuildTools.Smoke/obj/$Configuration/$targetFramework/Generated/Thrift"
    $echoServiceFiles = @(Get-ChildItem -LiteralPath $generatedDirectory -Recurse -Filter "EchoService.cs")
    if ($echoServiceFiles.Count -ne 1) {
        throw "Expected exactly one generated EchoService.cs for $targetFramework but found $($echoServiceFiles.Count)."
    }

    $generatedFile = $echoServiceFiles[0]
    $generatedSource = Get-Content -LiteralPath $generatedFile.FullName -Raw
    if (!$generatedSource.Contains($targetGuards[$targetFramework])) {
        throw "Generated source for $targetFramework does not contain the expected Apache Thrift target guard."
    }

    $generatedDirectories[$targetFramework] = $generatedDirectory
    $generatedFiles[$targetFramework] = $generatedFile.FullName
    $lastWriteTimes[$targetFramework] = $generatedFile.LastWriteTimeUtc
}

dotnet build $smokeProject `
    -c $Configuration `
    --no-restore `
    -p:UseLocalPackage=true `
    -p:ThriftBuildToolsTestVersion=$PackageVersion
if ($LASTEXITCODE -ne 0) {
    throw "Incremental smoke-test build failed."
}

foreach ($targetFramework in $targetGuards.Keys) {
    $generatedFile = Get-Item -LiteralPath $generatedFiles[$targetFramework]
    if ($generatedFile.LastWriteTimeUtc -ne $lastWriteTimes[$targetFramework]) {
        throw "The unchanged Thrift contract was regenerated for $targetFramework during an incremental build."
    }
}

dotnet clean $smokeProject `
    -c $Configuration `
    -p:UseLocalPackage=true `
    -p:ThriftBuildToolsTestVersion=$PackageVersion
if ($LASTEXITCODE -ne 0) {
    throw "Package smoke-test clean failed."
}
foreach ($targetFramework in $targetGuards.Keys) {
    if (Test-Path -LiteralPath $generatedDirectories[$targetFramework]) {
        throw "Generated Thrift files for $targetFramework were not removed by clean."
    }
}

if (![string]::IsNullOrWhiteSpace($AdditionalToolCpu)) {
    dotnet build $smokeProject `
        -c $Configuration `
        --no-restore `
        -p:TargetFramework=net10.0 `
        -p:UseLocalPackage=true `
        -p:ThriftBuildToolsTestVersion=$PackageVersion `
        -p:ThriftToolsCpu=$AdditionalToolCpu
    if ($LASTEXITCODE -ne 0) {
        throw "Additional $AdditionalToolCpu compiler smoke-test failed."
    }

    dotnet clean $smokeProject `
        -c $Configuration `
        -p:UseLocalPackage=true `
        -p:ThriftBuildToolsTestVersion=$PackageVersion
    if ($LASTEXITCODE -ne 0) {
        throw "Additional compiler smoke-test clean failed."
    }
}

foreach ($targetFramework in $targetGuards.Keys) {
    dotnet msbuild $smokeProject `
        -t:Compile `
        -p:TargetFramework=$targetFramework `
        -p:Configuration=$Configuration `
        -p:UseLocalPackage=true `
        -p:ThriftBuildToolsTestVersion=$PackageVersion `
        -p:DesignTimeBuild=true `
        -p:BuildingInsideVisualStudio=true `
        -p:SkipCompilerExecution=true `
        -p:ProvideCommandLineArgs=true `
        -verbosity:minimal
    if ($LASTEXITCODE -ne 0) {
        throw "Design-time smoke-test build failed for $targetFramework."
    }

    $designTimeGeneratedFiles = @(Get-ChildItem -LiteralPath $generatedDirectories[$targetFramework] -Recurse -Filter "*.cs")
    if ($designTimeGeneratedFiles.Count -lt 5) {
        throw "Design-time build for $targetFramework did not generate all expected Thrift sources."
    }
}

dotnet clean $smokeProject `
    -c $Configuration `
    -p:UseLocalPackage=true `
    -p:ThriftBuildToolsTestVersion=$PackageVersion
if ($LASTEXITCODE -ne 0) {
    throw "Final package smoke-test clean failed."
}
foreach ($targetFramework in $targetGuards.Keys) {
    if (Test-Path -LiteralPath $generatedDirectories[$targetFramework]) {
        throw "Design-time generated files for $targetFramework were not removed by clean."
    }
}

Write-Host "Package smoke test passed: $($package.FullName)"
