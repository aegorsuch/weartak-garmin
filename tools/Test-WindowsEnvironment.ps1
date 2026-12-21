[CmdletBinding()]
param(
    [string]$SdkPath = $env:CONNECTIQ_SDK,
    [string]$DevicePath = (Join-Path $env:APPDATA "Garmin\ConnectIQ\Devices")
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

if ($PSVersionTable.PSVersion -lt [version]"5.1") {
    throw "Windows PowerShell 5.1 or newer is required."
}
if (-not $SdkPath) {
    throw "Set CONNECTIQ_SDK to the SDK 9.2.0 directory, or supply -SdkPath."
}
foreach ($file in @("monkeyc.bat", "monkeydo.bat", "simulator.exe", "shell.exe", "monkeybrains.jar", "version.txt")) {
    if (-not (Test-Path -LiteralPath (Join-Path $SdkPath "bin\$file") -PathType Leaf)) {
        throw "SDK component missing: bin\$file. Complete the SDK Manager installation."
    }
}
if ((Get-Content -Raw -LiteralPath (Join-Path $SdkPath "bin\version.txt")).Trim() -ne "9.2.0") {
    throw "This project requires Connect IQ SDK 9.2.0."
}

$java = Get-Command java -CommandType Application -ErrorAction Stop
$javaVersion = & $java.Source --version 2>&1 | ForEach-Object { "$_" }
if ($LASTEXITCODE -ne 0 -or ($javaVersion -join "`n") -notmatch '(?m)^(?:openjdk|java) 17[.\s]') {
    throw "Java 17 must be on PATH. Detected: $($javaVersion -join ' ')"
}
Write-Host "Java: $($java.Source)"
Write-Host ($javaVersion -join "`n")
& (Join-Path $SdkPath "bin\monkeyc.bat") -v
if ($LASTEXITCODE -ne 0) {
    throw "Connect IQ compiler could not start ($LASTEXITCODE)."
}

[xml]$manifest = Get-Content -Raw -LiteralPath (Join-Path $root "manifest.xml")
$missing = @()
foreach ($product in $manifest.manifest.application.products.product) {
    foreach ($file in @("compiler.json", "simulator.json", "$($product.id).bin")) {
        if (-not (Test-Path -LiteralPath (Join-Path $DevicePath "$($product.id)\$file") -PathType Leaf)) {
            $missing += "$($product.id)\$file"
        }
    }
}
if ($missing.Count -gt 0) {
    throw "Install the manifest devices with SDK Manager. Missing under ${DevicePath}: $($missing -join ', ')"
}
Write-Host "All $(@($manifest.manifest.application.products.product).Count) manifest device profiles are present."

& (Join-Path $PSScriptRoot "Validate-Localization.ps1") -ProjectRoot $root
if (-not $?) {
    throw "Localization validation failed."
}
Write-Host "Key-free environment checks passed. Compilation, simulator tests, physical integration, and release signing are NOT validated by this check."
