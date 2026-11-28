<#
.SYNOPSIS
  Installs the Gradle version this project's wrapper needs, for networks
  where the wrapper's own download times out.

.DESCRIPTION
  `flutter run` / `flutter build apk` start the Gradle wrapper, which
  downloads Gradle from services.gradle.org. That address redirects to
  GitHub (github.com / release-assets.githubusercontent.com); on networks
  that block or throttle GitHub the build fails with
  "java.net.ConnectException: Connection timed out" in
  org.gradle.wrapper.Download.

  This script downloads the same zip (from the official address, a mirror,
  or a file you already have), checks its official SHA-256 checksum, and
  puts it exactly where the wrapper looks for it. The wrapper then skips
  its download. Nothing in the project changes.

  It also checks that the hosts the first build needs are reachable and,
  if Windows uses a proxy (which Java/Gradle ignore by default), offers to
  give Gradle the same proxy.

.PARAMETER ZipPath
  Use a gradle-<version>-bin.zip you already downloaded (e.g. at home or
  over a phone hotspot) instead of downloading.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\setup_gradle.ps1

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\setup_gradle.ps1 -ZipPath D:\Downloads\gradle-9.5.0-bin.zip
#>
param(
  [string]$ZipPath
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = Split-Path -Parent $PSScriptRoot
$propsFile = Join-Path $root 'android\gradle\wrapper\gradle-wrapper.properties'
if (-not (Test-Path $propsFile)) { throw "Not found: $propsFile (run this from the project)" }

# --- read the wrapper settings -------------------------------------------------
$props = @{}
foreach ($line in Get-Content $propsFile) {
  if ($line -match '^\s*([^#=\s]+)\s*=\s*(.*)$') { $props[$Matches[1]] = $Matches[2].Trim() }
}
$distUrl = $props['distributionUrl'] -replace '\\:', ':'
$expectedSha = $props['distributionSha256Sum']
if (-not $distUrl) { throw "distributionUrl missing in $propsFile" }
if ($distUrl -notmatch '^https://') {
  Write-Host "distributionUrl is not a web address ($distUrl); nothing to do." -ForegroundColor Yellow
  exit 0
}
$zipName = Split-Path $distUrl -Leaf                    # gradle-9.5.0-bin.zip
$distName = [IO.Path]::GetFileNameWithoutExtension($zipName)

# --- where the wrapper expects it ---------------------------------------------
# <GRADLE_USER_HOME>\wrapper\dists\<distName>\<base36(md5(url))>\<zip>
function Get-WrapperHash([string]$url) {
  # Base-36 of the MD5 as an unsigned big-endian number (what the wrapper
  # does with java.math.BigInteger), by long division on the 16 bytes so
  # it needs nothing beyond Windows PowerShell 5.1.
  $md5 = [Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($url))
  $num = [int[]]$md5
  $digits = '0123456789abcdefghijklmnopqrstuvwxyz'
  $s = ''
  while (@($num | Where-Object { $_ -ne 0 }).Count -gt 0) {
    $rem = 0
    for ($i = 0; $i -lt $num.Length; $i++) {
      $cur = $rem * 256 + $num[$i]
      $num[$i] = [int][Math]::Floor($cur / 36)
      $rem = $cur % 36
    }
    $s = "$($digits[$rem])$s"
  }
  return $s
}
$gradleHome = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else { Join-Path $env:USERPROFILE '.gradle' }
$targetDir = Join-Path $gradleHome ("wrapper\dists\$distName\" + (Get-WrapperHash $distUrl))
$targetZip = Join-Path $targetDir $zipName

Write-Host "Gradle needed : $distName"
Write-Host "Wrapper cache : $targetDir"

if (Test-Path "$targetZip.ok") {
  Write-Host "Already installed. Gradle will not download anything." -ForegroundColor Green
} else {
  New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
  # A half-finished download from an earlier failed attempt would be used
  # as-is by the wrapper: remove it.
  Remove-Item -Force -ErrorAction SilentlyContinue "$targetZip", "$targetZip.part", "$targetZip.lck"

  function Test-Zip([string]$file) {
    if (-not $expectedSha) { return $true }
    $sha = (Get-FileHash -Algorithm SHA256 $file).Hash.ToLower()
    if ($sha -ne $expectedSha.ToLower()) {
      Write-Host "  checksum mismatch ($sha), file rejected" -ForegroundColor Red
      return $false
    }
    Write-Host "  checksum OK" -ForegroundColor Green
    return $true
  }

  $ok = $false
  if ($ZipPath) {
    if (-not (Test-Path $ZipPath)) { throw "Not found: $ZipPath" }
    Write-Host "Using $ZipPath"
    Copy-Item $ZipPath "$targetZip.tmp" -Force
    $ok = Test-Zip "$targetZip.tmp"
  } else {
    # Official address first (redirects to GitHub), then a public mirror.
    # The checksum check makes any source safe to use.
    $sources = @(
      $distUrl,
      "https://mirrors.cloud.tencent.com/gradle/$zipName"
    )
    foreach ($src in $sources) {
      Write-Host "Downloading $src ..."
      try {
        $ProgressPreference = 'SilentlyContinue'            # much faster in Windows PowerShell
        Invoke-WebRequest -Uri $src -OutFile "$targetZip.tmp" -UseBasicParsing -TimeoutSec 900
        if (Test-Zip "$targetZip.tmp") { $ok = $true; break }
      } catch {
        Write-Host "  failed: $($_.Exception.Message)" -ForegroundColor Yellow
      }
    }
  }

  if (-not $ok) {
    Remove-Item -Force -ErrorAction SilentlyContinue "$targetZip.tmp"
    Write-Host ""
    Write-Host "Could not get $zipName on this network." -ForegroundColor Red
    Write-Host "Download it on another connection (e.g. a phone hotspot):"
    Write-Host "  $distUrl"
    Write-Host "then run:"
    Write-Host "  powershell -ExecutionPolicy Bypass -File tool\setup_gradle.ps1 -ZipPath <path to $zipName>"
    exit 1
  }
  Move-Item -Force "$targetZip.tmp" $targetZip
  Write-Host "Installed. The Gradle wrapper will unpack it instead of downloading." -ForegroundColor Green
}

# --- can the first build download its libraries? ------------------------------
Write-Host ""
Write-Host "Checking the hosts the first Android build downloads from:"
$hosts = @('https://dl.google.com/dl/android/maven2/', 'https://repo.maven.apache.org/maven2/', 'https://plugins.gradle.org/m2/')
$blocked = @()
foreach ($h in $hosts) {
  try {
    Invoke-WebRequest -Uri $h -Method Head -UseBasicParsing -TimeoutSec 20 | Out-Null
    Write-Host "  OK       $h" -ForegroundColor Green
  } catch {
    $code = $_.Exception.Response.StatusCode.value__
    if ($code) { Write-Host "  OK ($code) $h" -ForegroundColor Green }
    else { Write-Host "  BLOCKED  $h" -ForegroundColor Red; $blocked += $h }
  }
}

# --- Windows proxy -> Gradle proxy ---------------------------------------------
# PowerShell and browsers use the Windows proxy automatically; Java does not.
$probe = [Uri]'https://repo.maven.apache.org/'
$proxy = [Net.WebRequest]::GetSystemWebProxy().GetProxy($probe)
if ($proxy -and $proxy.Host -ne $probe.Host) {
  $gradleProps = Join-Path $gradleHome 'gradle.properties'
  $existing = if (Test-Path $gradleProps) { Get-Content $gradleProps -Raw } else { '' }
  Write-Host ""
  Write-Host "Windows uses a proxy: $($proxy.Host):$($proxy.Port). Gradle (Java) ignores it by default." -ForegroundColor Yellow
  if ($existing -match 'systemProp\.https\.proxyHost') {
    Write-Host "  $gradleProps already has proxy settings; left unchanged."
  } else {
    $answer = Read-Host "  Add this proxy to $gradleProps for Gradle? (y/n)"
    if ($answer -match '^[yY]') {
      $lines = @(
        '',
        '# Added by tool/setup_gradle.ps1: same proxy as Windows',
        "systemProp.http.proxyHost=$($proxy.Host)",
        "systemProp.http.proxyPort=$($proxy.Port)",
        "systemProp.https.proxyHost=$($proxy.Host)",
        "systemProp.https.proxyPort=$($proxy.Port)",
        'systemProp.http.nonProxyHosts=localhost|127.*|[::1]'
      )
      Add-Content -Path $gradleProps -Value $lines
      Write-Host "  Added." -ForegroundColor Green
    }
  }
}

Write-Host ""
if ($blocked.Count -gt 0) {
  Write-Host "Gradle is installed, but the hosts marked BLOCKED are unreachable, so the" -ForegroundColor Yellow
  Write-Host "first build will still fail on this network. Run the first build once on" -ForegroundColor Yellow
  Write-Host "another connection (e.g. a phone hotspot); later builds use the cache." -ForegroundColor Yellow
} else {
  Write-Host "Done. Now run:  flutter run" -ForegroundColor Green
}
