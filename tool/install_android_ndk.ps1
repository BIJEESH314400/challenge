<#
.SYNOPSIS
  Installs the Android NDK and CMake versions this Flutter build needs,
  without sdkmanager.

.DESCRIPTION
  The build needs NDK 28.2.13676358 (pinned by Flutter 3.50) and CMake
  3.22.1 (the `jni` plugin compiles native code). Gradle installs them with
  sdkmanager, but the newer "Android CLI" that replaces sdkmanager splits
  package names at ';' ("ndk;28.2.13676358" -> "ndk" + "28.2.13676358"),
  so the install fails with:
    Package ndk not found. Package 28.2.13676358 not found.
    Android sdkmanager did not install NDK 28.2.13676358 into ...

  This script downloads the same packages from Google's SDK repository
  (dl.google.com, the URLs listed in repository2-3.xml), checks Google's
  SHA-1 checksums, and unpacks them where the Android Gradle Plugin looks:
    <sdk>\ndk\28.2.13676358
    <sdk>\cmake\3.22.1

.PARAMETER SdkPath
  Android SDK folder. Default: ANDROID_HOME, ANDROID_SDK_ROOT, then
  %LOCALAPPDATA%\Android\sdk.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\install_android_ndk.ps1
#>
param(
  [string]$SdkPath
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = 'SilentlyContinue' # much faster downloads in Windows PowerShell

if (-not $SdkPath) {
  $SdkPath = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android\sdk')) |
    Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}
if (-not $SdkPath -or -not (Test-Path $SdkPath)) {
  throw 'Android SDK not found. Pass it with -SdkPath "C:\path\to\Android\sdk".'
}
Write-Host "Android SDK: $SdkPath"

$base = 'https://dl.google.com/android/repository/'
$packages = @(
  @{ Name = 'NDK 28.2.13676358 (r28c)'; Zip = 'android-ndk-r28c-windows.zip'
     Sha1 = '086bba43ff2f5eb0e387b15c8278bb4e0d89ba1d'; SizeMB = 714
     Target = Join-Path $SdkPath 'ndk\28.2.13676358'; Check = 'source.properties' },
  @{ Name = 'CMake 3.22.1'; Zip = 'cmake-3.22.1-windows.zip'
     Sha1 = '292778f32a7d5183e1c49c7897b870653f2d2c1b'; SizeMB = 16
     Target = Join-Path $SdkPath 'cmake\3.22.1'; Check = 'bin\cmake.exe' }
)

$work = Join-Path $env:TEMP 'marineinspect-android-sdk'
New-Item -ItemType Directory -Force -Path $work | Out-Null

foreach ($p in $packages) {
  Write-Host ""
  Write-Host "== $($p.Name)"
  if (Test-Path (Join-Path $p.Target $p.Check)) {
    Write-Host "   already installed: $($p.Target)" -ForegroundColor Green
    continue
  }

  $zip = Join-Path $work $p.Zip
  $haveZip = (Test-Path $zip) -and
    ((Get-FileHash -Algorithm SHA1 $zip).Hash.ToLower() -eq $p.Sha1)
  if (-not $haveZip) {
    Write-Host "   downloading $($p.Zip) (~$($p.SizeMB) MB) ..."
    Invoke-WebRequest -Uri ($base + $p.Zip) -OutFile $zip -UseBasicParsing -TimeoutSec 3600
    $sha = (Get-FileHash -Algorithm SHA1 $zip).Hash.ToLower()
    if ($sha -ne $p.Sha1) {
      Remove-Item -Force $zip
      throw "Checksum mismatch for $($p.Zip) (got $sha). Download rejected; run the script again."
    }
  }
  Write-Host "   checksum OK" -ForegroundColor Green

  # Unpack to a temp folder, then move the package root into place.
  # Short path inside the SDK: keeps deep NDK paths under Windows' 260-char
  # limit, and the final move is a quick rename on the same drive.
  $unpack = Join-Path $SdkPath ('.unpack-' + $packages.IndexOf($p))
  if (Test-Path $unpack) { Remove-Item -Recurse -Force $unpack }
  New-Item -ItemType Directory -Force -Path $unpack | Out-Null
  Write-Host "   unpacking (the NDK has many files, this can take several minutes) ..."
  $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
  if ($tar) {
    & $tar.Source -xf $zip -C $unpack     # Windows 10+ tar handles zip, much faster
    if ($LASTEXITCODE -ne 0) { throw "tar failed to unpack $zip" }
  } else {
    Expand-Archive -Path $zip -DestinationPath $unpack -Force
  }

  # The zip holds either the package files directly or one top folder
  # (android-ndk-r28c\...). Use whichever folder contains the check file.
  $root = $unpack
  if (-not (Test-Path (Join-Path $root $p.Check))) {
    $inner = Get-ChildItem -Directory $unpack | Select-Object -First 1
    if ($inner -and (Test-Path (Join-Path $inner.FullName $p.Check))) { $root = $inner.FullName }
    else { throw "Unexpected layout in $($p.Zip): $($p.Check) not found." }
  }

  if (Test-Path $p.Target) { Remove-Item -Recurse -Force $p.Target } # broken half-install
  New-Item -ItemType Directory -Force -Path (Split-Path $p.Target) | Out-Null
  Move-Item -Path $root -Destination $p.Target
  if (Test-Path $unpack) { Remove-Item -Recurse -Force $unpack -ErrorAction SilentlyContinue }

  if (-not (Test-Path (Join-Path $p.Target $p.Check))) { throw "Install check failed for $($p.Name)." }
  Write-Host "   installed: $($p.Target)" -ForegroundColor Green
}

Write-Host ""
Write-Host "Done. Now run:  flutter build apk --release" -ForegroundColor Green
Write-Host "(Downloaded zips are kept in $work; delete that folder to free space.)"
