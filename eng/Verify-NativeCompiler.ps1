[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Path,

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

    [switch] $CanExecute
)

$ErrorActionPreference = "Stop"
$resolvedPath = (Resolve-Path -LiteralPath $Path).Path
$bytes = [System.IO.File]::ReadAllBytes($resolvedPath)

if ($bytes.Length -lt 64) {
    throw "Native compiler '$resolvedPath' is too small to be valid."
}

switch -Wildcard ($Platform) {
    "windows_*" {
        if ($bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A) {
            throw "Native compiler '$resolvedPath' is not a PE executable."
        }

        $peOffset = [BitConverter]::ToInt32($bytes, 0x3C)
        $actualMachine = [BitConverter]::ToUInt16($bytes, $peOffset + 4)
        $expectedMachine = switch ($Platform) {
            "windows_x86" { 0x014C }
            "windows_x64" { 0x8664 }
            "windows_arm64" { 0xAA64 }
        }
    }
    "linux_*" {
        if ($bytes[0] -ne 0x7F -or $bytes[1] -ne 0x45 -or $bytes[2] -ne 0x4C -or $bytes[3] -ne 0x46) {
            throw "Native compiler '$resolvedPath' is not an ELF executable."
        }

        $actualMachine = [BitConverter]::ToUInt16($bytes, 18)
        $expectedMachine = switch ($Platform) {
            "linux_x86" { 3 }
            "linux_x64" { 62 }
            "linux_arm64" { 183 }
        }
    }
    "macosx_*" {
        if ($bytes[0] -ne 0xCF -or $bytes[1] -ne 0xFA -or $bytes[2] -ne 0xED -or $bytes[3] -ne 0xFE) {
            throw "Native compiler '$resolvedPath' is not a 64-bit Mach-O executable."
        }

        $actualMachine = [BitConverter]::ToUInt32($bytes, 4)
        $expectedMachine = switch ($Platform) {
            "macosx_x64" { 0x01000007 }
            "macosx_arm64" { 0x0100000C }
        }
    }
}

if ($actualMachine -ne $expectedMachine) {
    throw "Native compiler '$resolvedPath' has machine type 0x$($actualMachine.ToString('X')), expected 0x$($expectedMachine.ToString('X')) for $Platform."
}

if ($CanExecute) {
    $version = & $resolvedPath -version
    if ($LASTEXITCODE -ne 0 -or "$version" -notmatch "0\.24\.0") {
        throw "Native compiler '$resolvedPath' did not report Apache Thrift 0.24.0. Output: $version"
    }
}

Write-Host "Verified $Platform compiler: $resolvedPath"
