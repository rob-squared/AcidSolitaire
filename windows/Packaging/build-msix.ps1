<#
.SYNOPSIS
  Builds the Microsoft Store package (MSIX) for AcidSolitaire Collection.

.DESCRIPTION
  1. dotnet publish (self-contained, so players don't need .NET installed) for each architecture
  2. Adds the Store manifest and tile images, and indexes them with makepri
  3. Packs an .msix per architecture with makeappx, then bundles them into one .msixbundle

  The result is in bin\msix\. Upload the .msixbundle in Partner Center; Microsoft signs it for you.

  Needs the .NET 8 SDK and the Windows SDK (for makeappx/makepri/signtool; it comes with Visual Studio,
  or install "Windows SDK" on its own from https://developer.microsoft.com/windows/downloads/windows-sdk/).

.PARAMETER Architectures
  Which CPUs to build for. Default: x64 and arm64.

.PARAMETER Version
  Package version, four parts ending in 0 (the Store requires that). Default: <Version> in AcidSolitaire.csproj + ".0".

.PARAMETER Sign
  Also sign the packages with a self-signed test certificate so you can install them on this PC before
  uploading. Not needed for the Store, which signs the package itself.

.EXAMPLE
  .\Packaging\build-msix.ps1
  .\Packaging\build-msix.ps1 -Architectures x64 -Sign
#>
param(
    [string[]] $Architectures = @('x64', 'arm64'),
    [string] $Version,
    [switch] $Sign
)

$ErrorActionPreference = 'Stop'
$packaging = $PSScriptRoot
$project   = Split-Path $packaging -Parent
$csproj    = Join-Path $project 'AcidSolitaire.csproj'
$out       = Join-Path $project 'bin\msix'

# ---------------------------------------------------------------- Windows SDK tools
function Find-SdkTool([string] $name) {
    $roots = @("${env:ProgramFiles(x86)}\Windows Kits\10\bin", "$env:ProgramFiles\Windows Kits\10\bin")
    $hostArch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
    $found = foreach ($root in $roots) {
        if (Test-Path $root) {
            Get-ChildItem $root -Directory | Where-Object { $_.Name -match '^10\.' } |
                ForEach-Object { Join-Path $_.FullName "$hostArch\$name" } | Where-Object { Test-Path $_ }
        }
    }
    $tool = $found | Sort-Object { [version](Split-Path (Split-Path (Split-Path $_ -Parent) -Parent) -Leaf) } -Descending |
        Select-Object -First 1
    if (-not $tool) { throw "$name wasn't found. Install the Windows SDK: https://developer.microsoft.com/windows/downloads/windows-sdk/" }
    return $tool
}
$makeappx = Find-SdkTool 'makeappx.exe'
$makepri  = Find-SdkTool 'makepri.exe'

function Invoke-Tool([string] $exe, [string[]] $toolArgs) {
    & $exe @toolArgs
    if ($LASTEXITCODE -ne 0) { throw "$(Split-Path $exe -Leaf) failed (exit code $LASTEXITCODE)" }
}

# ---------------------------------------------------------------- identity and version
$store = Get-Content (Join-Path $packaging 'store.json') -Raw | ConvertFrom-Json
$identityName = $store.identityName
$publisher    = $store.publisher
$forStore = $true
if ($identityName -like '*PASTE*' -or $publisher -like '*PASTE*') {
    Write-Warning ("store.json still has the placeholder identity. Building a test package only. " +
                   "Paste the values from Partner Center > Product identity before building the one you upload.")
    $identityName = 'robsquared.AcidSolitaireTest'
    $publisher    = 'CN=robsquared-test'
    $forStore = $false
}

if (-not $Version) {
    $v = ([xml](Get-Content $csproj)).Project.PropertyGroup | ForEach-Object { $_.Version } | Where-Object { $_ } | Select-Object -First 1
    $parts = @($v.Split('.'))
    while ($parts.Count -lt 3) { $parts += '0' }
    $Version = ($parts[0..2] -join '.') + '.0'
}
if ($Version -notmatch '^\d+\.\d+\.\d+\.0$') { throw "Version must look like 1.2.3.0 (the Store needs the last number to be 0). Got: $Version" }
Write-Host "AcidSolitaire Collection $Version for $($Architectures -join ', ')" -ForegroundColor Cyan

function Escape-Xml([string] $s) { [System.Security.SecurityElement]::Escape($s) }

# ---------------------------------------------------------------- build each architecture
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
$packagesDir = Join-Path $out 'packages'
New-Item $packagesDir -ItemType Directory -Force | Out-Null

$priConfig = Join-Path $out 'priconfig.xml'
Invoke-Tool $makepri @('createconfig', '/cf', $priConfig, '/dq', 'en-US', '/pv', '10.0.0', '/o')

$built = @()
foreach ($arch in $Architectures) {
    Write-Host "`n== $arch ==" -ForegroundColor Cyan
    $stage = Join-Path $out "stage-$arch"

    dotnet publish $csproj -c Release -r "win-$arch" --self-contained true -p:PublishSingleFile=false -p:DebugType=none -o $stage
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed for $arch" }

    Copy-Item (Join-Path $packaging 'Images') (Join-Path $stage 'Images') -Recurse

    $manifest = Get-Content (Join-Path $packaging 'AppxManifest.xml') -Raw
    $manifest = $manifest.Replace('{{IdentityName}}', (Escape-Xml $identityName))
    $manifest = $manifest.Replace('{{Publisher}}', (Escape-Xml $publisher))
    $manifest = $manifest.Replace('{{Version}}', $Version)
    $manifest = $manifest.Replace('{{Arch}}', $arch)
    $manifest = $manifest.Replace('{{DisplayName}}', (Escape-Xml $store.displayName))
    $manifest = $manifest.Replace('{{PublisherDisplayName}}', (Escape-Xml $store.publisherDisplayName))
    $manifest = $manifest.Replace('{{Description}}', (Escape-Xml $store.description))
    [IO.File]::WriteAllText((Join-Path $stage 'AppxManifest.xml'), $manifest, (New-Object Text.UTF8Encoding $false))

    # Index the scaled tile images so Windows picks the right size for each screen
    Invoke-Tool $makepri @('new', '/pr', $stage, '/cf', $priConfig, '/mn', (Join-Path $stage 'AppxManifest.xml'),
                           '/of', (Join-Path $stage 'resources.pri'), '/o')

    $msix = Join-Path $packagesDir "AcidSolitaire_${Version}_$arch.msix"
    Invoke-Tool $makeappx @('pack', '/d', $stage, '/p', $msix, '/o')
    $built += $msix
}

# ---------------------------------------------------------------- optional test signing
$cerPath = $null
if ($Sign) {
    $signtool = Find-SdkTool 'signtool.exe'
    $cert = Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Subject -eq $publisher -and $_.FriendlyName -eq 'AcidSolitaire test signing' } |
        Select-Object -First 1
    if (-not $cert) {
        $cert = New-SelfSignedCertificate -Type Custom -Subject $publisher -KeyUsage DigitalSignature `
            -FriendlyName 'AcidSolitaire test signing' -CertStoreLocation Cert:\CurrentUser\My `
            -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.3', '2.5.29.19={text}')
    }
    $pfx = Join-Path $out 'test-signing.pfx'
    $pfxPassword = ConvertTo-SecureString -String 'acidsolitaire-test' -Force -AsPlainText
    Export-PfxCertificate -Cert $cert -FilePath $pfx -Password $pfxPassword | Out-Null
    $cerPath = Join-Path $out 'test-signing.cer'
    Export-Certificate -Cert $cert -FilePath $cerPath | Out-Null
    foreach ($p in $built) { Invoke-Tool $signtool @('sign', '/fd', 'SHA256', '/f', $pfx, '/p', 'acidsolitaire-test', $p) }
}

# ---------------------------------------------------------------- bundle
$final = $built[0]
if ($built.Count -gt 1) {
    $final = Join-Path $out "AcidSolitaire_$Version.msixbundle"
    Invoke-Tool $makeappx @('bundle', '/d', $packagesDir, '/p', $final, '/bv', $Version, '/o')
    if ($Sign) { Invoke-Tool $signtool @('sign', '/fd', 'SHA256', '/f', $pfx, '/p', 'acidsolitaire-test', $final) }
}

Write-Host "`nDone: $final" -ForegroundColor Green
if ($forStore) {
    Write-Host "Upload that file in Partner Center (Packages step of your submission)."
} else {
    Write-Host "This is a test package (placeholder identity) and can't be uploaded to the Store."
}
if ($Sign) {
    Write-Host "`nTo install it on this PC, trust the test certificate once (in an administrator PowerShell):"
    Write-Host "  Import-Certificate -FilePath '$cerPath' -CertStoreLocation Cert:\LocalMachine\TrustedPeople"
    Write-Host "then double-click the package, or run:  Add-AppxPackage '$final'"
}
