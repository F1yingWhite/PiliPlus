<#
.SYNOPSIS
  Zero-conflict HarmonyOS (OHOS) build helper for PiliPlus on Windows.

.DESCRIPTION
  1. Keeps upstream `pubspec.yaml` 100% clean for git & daily upstream sync.
  2. Runs `tool/ohos_pubspec.dart` to generate gitignored `pubspec_overrides.yaml`
     (or an ephemeral OHOS workspace via `-EphemeralWorkspace`, which relaxes
     upstream's exact `flutter: 3.50.4` pin to `>=3.50.0` for
     `CPF-Flutter/flutter_flutter@oh-3.50.0-preview` and injects
     `bili_harmony_native`).
  3. Optionally applies PiliPlus's `lib/scripts/patch.ps1` framework patches to
     the OHOS Flutter SDK + pub cache (`-ApplyFrameworkPatches`).
  4. Runs `<flutter_ohos>\bin\flutter.bat pub get` and `flutter build hap`.

.EXAMPLE
  .\tool\ohos_build.ps1 -ReportOnly -StrictAudit
  .\tool\ohos_build.ps1 -EphemeralWorkspace -PubGetOnly
  .\tool\ohos_build.ps1 -EphemeralWorkspace -BuildMode debug -TargetPlatform ohos-arm64
  .\tool\ohos_build.ps1 -CleanOverrides
#>
[CmdletBinding()]
param(
  [string]$FlutterOhosRoot = $(
    if ($env:FLUTTER_OHOS_HOME) {
      $env:FLUTTER_OHOS_HOME
    } elseif (Test-Path 'C:\src\flutter_ohos_350\bin\flutter.bat') {
      'C:\src\flutter_ohos_350'
    } else {
      'C:\src\flutter_ohos'
    }
  ),
  [ValidateSet('debug', 'profile', 'release')]
  [string]$BuildMode = 'debug',
  [ValidateSet('ohos-arm64', 'ohos-x64')]
  [string]$TargetPlatform = 'ohos-arm64',
  [switch]$PubGetOnly,
  [switch]$ReportOnly,
  [switch]$StrictAudit,
  [switch]$EphemeralWorkspace,
  [string]$EphemeralDir = '.ohos_ephemeral',
  [string]$EphemeralSdk = '>=3.14.0',
  [string]$EphemeralFlutter = '>=3.50.0',
  [switch]$ApplyFrameworkPatches,
  [switch]$CleanOverrides
)

$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$FlutterBat = Join-Path $FlutterOhosRoot 'bin\flutter.bat'
$DartBat = Join-Path $FlutterOhosRoot 'bin\dart.bat'
$OverridesPath = Join-Path $RepoRoot 'pubspec_overrides.yaml'

if ($CleanOverrides) {
  if (Test-Path -LiteralPath $OverridesPath) {
    Remove-Item -Force -LiteralPath $OverridesPath
    Write-Host "[ohos_build] Removed $OverridesPath"
  }
  $ephemeralFull = Join-Path $RepoRoot $EphemeralDir
  if (Test-Path -LiteralPath $ephemeralFull) {
    # Remove junctions cleanly before removing directory tree
    foreach ($dirName in @('lib', 'assets', 'ohos', 'ohos_plugins', 'tool')) {
      $junc = Join-Path $ephemeralFull $dirName
      if (Test-Path -LiteralPath $junc) {
        cmd /c rmdir "$junc" 2>$null | Out-Null
      }
    }
    Remove-Item -Recurse -Force -LiteralPath $ephemeralFull
    Write-Host "[ohos_build] Removed ephemeral workspace $ephemeralFull"
  }
  exit 0
}

if (-not (Test-Path -LiteralPath $FlutterBat)) {
  throw "flutter_ohos not found at '$FlutterBat'. Set -FlutterOhosRoot or `$env:FLUTTER_OHOS_HOME."
}
if (-not (Test-Path -LiteralPath $DartBat)) {
  throw "dart not found at '$DartBat'."
}

function Assert-PubspecClean {
  param([string]$Stage)
  $diff = & git -C $RepoRoot diff -- pubspec.yaml 2>$null
  if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace(($diff -join "`n"))) {
    throw "[ohos_build] Safety check failed ($Stage): upstream pubspec.yaml has uncommitted changes! Keep pubspec.yaml untouched and use pubspec_overrides.yaml."
  }
}

Push-Location -LiteralPath $RepoRoot
try {
  Write-Host "[ohos_build] Repo:         $RepoRoot"
  Write-Host "[ohos_build] flutter_ohos: $FlutterOhosRoot"

  $versionLines = & $FlutterBat --version
  $versionText = $versionLines -join "`n"
  Write-Host ($versionLines | Select-Object -First 4 | Out-String).TrimEnd()

  $installedFlutter = $null
  if ($versionText -match 'Flutter\s+(\d+\.\d+\.\d+)') {
    $installedFlutter = [version]$Matches[1]
  }
  $installedDart = $null
  if ($versionText -match 'Dart\s+(\d+\.\d+\.\d+)') {
    $installedDart = [version]$Matches[1]
  }
  $pubspecRaw = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot 'pubspec.yaml')
  $requiredDart = $null
  if ($pubspecRaw -match '(?m)^\s+sdk:\s*["'']?[\^>=<\s]*(\d+\.\d+\.\d+)') {
    $requiredDart = [version]$Matches[1]
  }
  $requiredFlutter = $null
  if ($pubspecRaw -match '(?m)^\s+flutter:\s*["'']?[\^>=<\s]*(\d+\.\d+\.\d+)') {
    $requiredFlutter = [version]$Matches[1]
  }

  $dartArgs = @('tool/ohos_pubspec.dart')
  if ($StrictAudit) { $dartArgs += '--strict' }

  if ($ReportOnly) {
    $dartArgs += '--report'
    & $DartBat @dartArgs
    if ($LASTEXITCODE -ne 0) { throw "ohos_pubspec.dart --report failed (exit $LASTEXITCODE)" }
    exit 0
  }

  Assert-PubspecClean -Stage 'pre-build'

  if ($installedDart -and $requiredDart -and ($installedDart -lt $requiredDart)) {
    Write-Warning "[ohos_build] SDK blocker: '$FlutterOhosRoot' has Flutter $installedFlutter / Dart $installedDart, but PiliPlus requires Flutter >=3.50 (material_ui split) & Dart >=$requiredDart (Future.pause)."
    Write-Warning "[ohos_build] Install CPF-Flutter/flutter_flutter branch 'oh-3.50.0-preview' side-by-side at C:\src\flutter_ohos_350 (Flutter 3.50.0 + Dart 3.14.0), then re-run with -EphemeralWorkspace."
  } elseif ($installedFlutter -and $requiredFlutter -and ($installedFlutter -ne $requiredFlutter) -and (-not $EphemeralWorkspace)) {
    Write-Warning "[ohos_build] Upstream pubspec.yaml pins exact flutter: $requiredFlutter while SDK reports $installedFlutter. Re-run with -EphemeralWorkspace to relax to '$EphemeralFlutter' without touching pubspec.yaml."
  }

  $WorkDir = $RepoRoot
  if ($EphemeralWorkspace) {
    $WorkDir = Join-Path $RepoRoot $EphemeralDir
    Write-Host "[ohos_build] Preparing ephemeral OHOS workspace at $WorkDir ..."
    $dartArgs += @('--ephemeral-dir', $WorkDir, '--sdk', $EphemeralSdk, '--flutter', $EphemeralFlutter)
    & $DartBat @dartArgs
    if ($LASTEXITCODE -ne 0) { throw "ohos_pubspec.dart ephemeral generation failed (exit $LASTEXITCODE)" }

    foreach ($dirName in @('lib', 'assets', 'ohos', 'ohos_plugins', 'tool')) {
      $src = Join-Path $RepoRoot $dirName
      $dst = Join-Path $WorkDir $dirName
      if ((Test-Path -LiteralPath $src) -and (-not (Test-Path -LiteralPath $dst))) {
        New-Item -ItemType Junction -Path $dst -Target $src | Out-Null
      }
    }
    foreach ($fileName in @('analysis_options.yaml', '.metadata')) {
      $src = Join-Path $RepoRoot $fileName
      $dst = Join-Path $WorkDir $fileName
      if (Test-Path -LiteralPath $src) {
        Copy-Item -Force -LiteralPath $src -Destination $dst
      }
    }
  } else {
    $dartArgs += @('--output', $OverridesPath)
    & $DartBat @dartArgs
    if ($LASTEXITCODE -ne 0) { throw "ohos_pubspec.dart failed (exit $LASTEXITCODE)" }
  }

  Push-Location -LiteralPath $WorkDir
  try {
    Write-Host "[ohos_build] Running flutter pub get in $WorkDir ..."
    & $FlutterBat pub get
    if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed (exit $LASTEXITCODE)" }

    if ($ApplyFrameworkPatches) {
      $patchScript = Join-Path $RepoRoot 'lib\scripts\patch.ps1'
      if (Test-Path -LiteralPath $patchScript) {
        Write-Host "[ohos_build] Applying PiliPlus framework patches against FLUTTER_ROOT=$FlutterOhosRoot ..."
        $prevFlutterRoot = $env:FLUTTER_ROOT
        try {
          $env:FLUTTER_ROOT = $FlutterOhosRoot
          & $patchScript android
          if ($LASTEXITCODE -ne 0) { throw "patch.ps1 failed (exit $LASTEXITCODE)" }
        } finally {
          $env:FLUTTER_ROOT = $prevFlutterRoot
        }
      }
    }

    if ($PubGetOnly) {
      Write-Host "[ohos_build] -PubGetOnly complete."
      exit 0
    }

    Write-Host "[ohos_build] Running flutter build hap --$BuildMode --target-platform $TargetPlatform ..."
    & $FlutterBat build hap "--$BuildMode" --target-platform $TargetPlatform
    if ($LASTEXITCODE -ne 0) { throw "flutter build hap failed (exit $LASTEXITCODE)" }

    $hapCandidates = Get-ChildItem -Recurse -File (Join-Path $WorkDir 'ohos\entry\build') -Filter '*.hap' -ErrorAction SilentlyContinue
    if ($hapCandidates) {
      Write-Host "[ohos_build] Built HAP artifacts:"
      $hapCandidates | ForEach-Object { Write-Host "  $($_.FullName) ($($_.Length) bytes)" }
    }
  } finally {
    Pop-Location
  }

  Assert-PubspecClean -Stage 'post-build'
  Write-Host "[ohos_build] Done. Upstream pubspec.yaml verified untouched."
} finally {
  Pop-Location
}
