<#
.SYNOPSIS
  Zero-conflict HarmonyOS (OHOS) build helper for PiliPlus on Windows.

.DESCRIPTION
  1. Keeps upstream `pubspec.yaml`, `lib/`, and `lib/scripts/patch.ps1` 100% clean
     for git & daily upstream sync.
  2. Auto-detects DevEco Studio (`DEVECO_SDK_HOME`, `JAVA_HOME`, `NODE_HOME`,
     `ohpm`, `hvigorw`, `hdc`) and adds them to PATH.
  3. Runs `tool/ohos_pubspec.dart` to generate gitignored `pubspec_overrides.yaml`
     (or an ephemeral OHOS workspace via `-EphemeralWorkspace`, which relaxes
     upstream's exact `flutter: 3.50.4` pin to `>=3.50.0` for `flutter_ohos_350`
     and injects `bili_harmony_native`).
  4. Optionally applies PiliPlus's framework + `material_ui` + `cupertino_ui`
     patches idempotently using OHOS-adapted overrides in `tool/ohos_patches/`
     (`-ApplyFrameworkPatches`).
  5. Runs `<flutter_ohos>\bin\flutter.bat pub get` and `flutter build hap`.

.EXAMPLE
  .\tool\ohos_build.ps1 -ReportOnly -StrictAudit
  .\tool\ohos_build.ps1 -EphemeralWorkspace -ApplyFrameworkPatches -PubGetOnly
  .\tool\ohos_build.ps1 -EphemeralWorkspace -ApplyFrameworkPatches -BuildMode debug -NoCodesign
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
  [string]$DevEcoRoot = $(
    if ($env:DEVECO_HOME) {
      $env:DEVECO_HOME
    } else {
      'C:\Program Files\Huawei\DevEco Studio'
    }
  ),
  [ValidateSet('debug', 'profile', 'release')]
  [string]$BuildMode = 'debug',
  [ValidateSet('arm64-v8a', 'x86_64')]
  [string]$TargetArch = 'arm64-v8a',
  [ValidateSet('', 'ohos-arm64', 'ohos-x64')]
  [string]$TargetPlatform = '',
  [string]$NativeDir = '',
  [switch]$NoCodesign,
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
$DartExe = Join-Path $FlutterOhosRoot 'bin\cache\dart-sdk\bin\dart.exe'
$DartBat = if (Test-Path -LiteralPath $DartExe) { $DartExe } else { Join-Path $FlutterOhosRoot 'bin\dart.bat' }
$OverridesPath = Join-Path $RepoRoot 'pubspec_overrides.yaml'

if ([string]::IsNullOrWhiteSpace($TargetPlatform)) {
  $TargetPlatform = if ($TargetArch -eq 'x86_64') { 'ohos-x64' } else { 'ohos-arm64' }
} elseif ($TargetPlatform -eq 'ohos-x64') {
  $TargetArch = 'x86_64'
} elseif ($TargetPlatform -eq 'ohos-arm64' -and $TargetArch -eq 'x86_64') {
  throw "[ohos_build] Conflicting arguments: -TargetArch x86_64 cannot be combined with -TargetPlatform ohos-arm64."
}

function Get-ExpectedElfMachine {
  param([string]$Arch)
  if ($Arch -eq 'x86_64') { return [uint16]0x3E }
  if ($Arch -eq 'arm64-v8a') { return [uint16]0xB7 }
  throw "[ohos_build] Unsupported architecture: $Arch"
}

function Assert-ElfBytesMatchArch {
  param(
    [byte[]]$Bytes,
    [string]$Arch,
    [string]$Label
  )
  if ($Bytes.Length -lt 20 -or $Bytes[0] -ne 0x7F -or $Bytes[1] -ne 0x45 -or $Bytes[2] -ne 0x4C -or $Bytes[3] -ne 0x46) {
    throw "[ohos_build] '$Label' is not a valid ELF binary."
  }
  $expected = Get-ExpectedElfMachine -Arch $Arch
  $actual = [BitConverter]::ToUInt16($Bytes, 18)
  if ($actual -ne $expected) {
    throw ("[ohos_build] ELF architecture mismatch for '{0}': expected {1} (0x{2:X2}), got 0x{3:X2}." -f $Label, $Arch, $expected, $actual)
  }
}

function Assert-ElfFileMatchArch {
  param(
    [string]$FilePath,
    [string]$Arch
  )
  $stream = [System.IO.File]::OpenRead($FilePath)
  try {
    $buf = New-Object byte[] 20
    $read = $stream.Read($buf, 0, 20)
    if ($read -lt 20) {
      throw "[ohos_build] '$FilePath' is truncated (<20 bytes)."
    }
    Assert-ElfBytesMatchArch -Bytes $buf -Arch $Arch -Label $FilePath
  } finally {
    $stream.Dispose()
  }
}

function Assert-HapNativeArch {
  param(
    [string]$HapPath,
    [string]$Arch
  )
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $zip = [System.IO.Compression.ZipFile]::OpenRead($HapPath)
  try {
    $soEntries = @($zip.Entries | Where-Object { $_.FullName -like '*.so' })
    if ($soEntries.Count -eq 0) {
      throw "[ohos_build] Built HAP '$HapPath' contains no native .so libraries."
    }
    $expectedPrefix = "libs/$Arch/"
    foreach ($entry in $soEntries) {
      if (-not $entry.FullName.StartsWith($expectedPrefix, [System.StringComparison]::Ordinal)) {
        throw "[ohos_build] Built HAP '$HapPath' contains unexpected ABI entry '$($entry.FullName)' (expected prefix '$expectedPrefix')."
      }
      $s = $entry.Open()
      try {
        $buf = New-Object byte[] 20
        $offset = 0
        while ($offset -lt 20) {
          $n = $s.Read($buf, $offset, 20 - $offset)
          if ($n -le 0) { break }
          $offset += $n
        }
        if ($offset -lt 20) {
          throw "[ohos_build] Built HAP entry '$($entry.FullName)' is truncated (<20 bytes)."
        }
        Assert-ElfBytesMatchArch -Bytes $buf -Arch $Arch -Label "$HapPath::$($entry.FullName)"
      } finally {
        $s.Dispose()
      }
    }
    Write-Host ("[ohos_build] Verified {0} native .so entries in {1} are ELF {2}." -f $soEntries.Count, (Split-Path -Leaf $HapPath), $Arch)
  } finally {
    $zip.Dispose()
  }
}

if ($CleanOverrides) {
  if (Test-Path -LiteralPath $OverridesPath) {
    Remove-Item -Force -LiteralPath $OverridesPath
    Write-Host "[ohos_build] Removed $OverridesPath"
  }
  $ephemeralFull = Join-Path $RepoRoot $EphemeralDir
  if (Test-Path -LiteralPath $ephemeralFull) {
    # Remove any nested junctions cleanly before removing directory tree
    $junctionPaths = Get-ChildItem -LiteralPath $ephemeralFull -Recurse -Force -ErrorAction SilentlyContinue |
      Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint } |
      Sort-Object { $_.FullName.Length } -Descending
    foreach ($jp in $junctionPaths) {
      cmd /c rmdir "$($jp.FullName)" 2>$null | Out-Null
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

function Initialize-DevEcoEnv {
  param([string]$Root, [string]$FlutterRoot)
  $pathEntries = New-Object System.Collections.Generic.List[string]
  $pathEntries.Add((Join-Path $FlutterRoot 'bin'))

  if (Test-Path -LiteralPath $Root) {
    $sdkDir = Join-Path $Root 'sdk'
    $jbrDir = Join-Path $Root 'jbr'
    $nodeDir = Join-Path $Root 'tools\node'
    $ohpmDir = Join-Path $Root 'tools\ohpm'
    $hvigorDir = Join-Path $Root 'tools\hvigor'
    $toolchainsDir = Join-Path $sdkDir 'default\openharmony\toolchains'

    if (Test-Path -LiteralPath $sdkDir) { $env:DEVECO_SDK_HOME = $sdkDir }
    if (Test-Path -LiteralPath $jbrDir) { $env:JAVA_HOME = $jbrDir }
    if (Test-Path -LiteralPath $nodeDir) { $env:NODE_HOME = $nodeDir }
    if (Test-Path -LiteralPath $ohpmDir) { $env:OHPM_HOME = $ohpmDir }
    if (Test-Path -LiteralPath $hvigorDir) { $env:HVIGOR_HOME = $hvigorDir }

    foreach ($p in @(
      (Join-Path $ohpmDir 'bin'),
      (Join-Path $hvigorDir 'bin'),
      $nodeDir,
      (Join-Path $jbrDir 'bin'),
      $toolchainsDir
    )) {
      if (Test-Path -LiteralPath $p) { $pathEntries.Add($p) }
    }
  }

  $env:Path = ($pathEntries -join ';') + ';' + $env:Path
  # GitCode OHOS plugin mirrors include large example LFS binaries (e.g. audio_service
  # example mp4) whose LFS endpoint requires auth; skip LFS smudge during pub get.
  $env:GIT_LFS_SKIP_SMUDGE = '1'
  # If a short PUB_CACHE junction (C:\.pc) exists, prefer it to avoid Windows
  # 260-char MAX_PATH errors on deep monorepo paths in openharmony-sig/flutter_packages.
  if (-not $env:PUB_CACHE -and (Test-Path -LiteralPath 'C:\.pc')) {
    $env:PUB_CACHE = 'C:\.pc'
  }
}

function Assert-PubspecClean {
  param([string]$Stage)
  $diff = & git -C $RepoRoot diff -- pubspec.yaml 2>$null
  if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace(($diff -join "`n"))) {
    throw "[ohos_build] Safety check failed ($Stage): upstream pubspec.yaml has uncommitted changes! Keep pubspec.yaml untouched and use pubspec_overrides.yaml."
  }
}

function Test-OhosSigningConfigured {
  param([string]$OhosRoot)
  $profilePath = Join-Path $OhosRoot 'build-profile.json5'
  if (Test-Path -LiteralPath $profilePath) {
    $raw = Get-Content -Raw -LiteralPath $profilePath
    if ($raw -match '[''"]?signingConfigs[''"]?\s*:\s*\[\s*\{') {
      return $true
    }
  }
  $signFile = Join-Path $OhosRoot '.sign\sign-config.json5'
  if (Test-Path -LiteralPath $signFile) {
    $raw = Get-Content -Raw -LiteralPath $signFile
    if ($raw -match '[''"]?signingConfigs[''"]?\s*:\s*\[\s*\{') {
      return $true
    }
  }
  return $false
}

function Apply-PatchIdempotent {
  param(
    [string]$TargetDir,
    [string]$PatchPath,
    [string]$Label
  )
  $tmpPatch = [System.IO.Path]::GetTempFileName()
  $prevEap = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    $lfContent = ([System.IO.File]::ReadAllText($PatchPath)) -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText($tmpPatch, $lfContent, (New-Object System.Text.UTF8Encoding $false))

    & git -C $TargetDir apply --check -R $tmpPatch 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
      Write-Host "  [patch] already applied: $Label"
      return
    }
    $errOut = & git -C $TargetDir apply $tmpPatch 2>&1
    if ($LASTEXITCODE -ne 0) {
      throw "[ohos_build] Failed to apply patch '$Label' in '$TargetDir': $($errOut -join ' | ')"
    }
    Write-Host "  [patch] applied: $Label"
  } finally {
    $ErrorActionPreference = $prevEap
    Remove-Item -LiteralPath $tmpPatch -Force -ErrorAction SilentlyContinue
  }
}

function Invoke-OhosFrameworkPatches {
  param(
    [string]$FlutterRoot,
    [string]$Repo
  )
  Write-Host "[ohos_build] Applying PiliPlus Flutter SDK patches to $FlutterRoot ..."
  $frameworkPatchNames = @(
    'modal_barrier.patch',
    'text_selection.patch',
    'mouse_cursor.patch',
    'image_anim.patch',
    'layout_builder.patch',
    'navigation_drawer.patch',
    'popup_menu.patch',
    'fab.patch',
    'null_safety_for_selectable_region.patch',
    'selectable_region.patch',
    'editable_text.patch',
    'text_field.patch',
    'scroll_position.patch',
    'scrollable.patch',
    'scrollable_gesture.patch',
    'draggable_scrollable_sheet.patch',
    'scaffold.patch',
    'text.patch',
    'text_painter.patch',
    'sliver.patch',
    'double_tap_gesture.patch',
    'media_query.patch',
    'hero.patch',
    'sliver_list.patch',
    'sliver_persistent_header.patch',
    'bottom_sheet_android.patch',
    'scroll_view.patch',
    'navigator.patch'
  )

  foreach ($name in $frameworkPatchNames) {
    $ohosOverride = Join-Path $Repo "tool\ohos_patches\$name"
    $upstreamPatch = Join-Path $Repo "lib\scripts\$name"
    if (Test-Path -LiteralPath $ohosOverride) {
      Apply-PatchIdempotent -TargetDir $FlutterRoot -PatchPath $ohosOverride -Label "ohos_patches/$name"
    } elseif (Test-Path -LiteralPath $upstreamPatch) {
      Apply-PatchIdempotent -TargetDir $FlutterRoot -PatchPath $upstreamPatch -Label "lib/scripts/$name"
    } else {
      throw "[ohos_build] Missing patch file: $upstreamPatch"
    }
  }
}

function Resolve-PackageDirFromConfig {
  param(
    [string]$PackageName,
    [string]$PkgConfigPath = (Join-Path (Get-Location).Path '.dart_tool\package_config.json')
  )
  if (-not (Test-Path -LiteralPath $PkgConfigPath)) {
    return $null
  }
  try {
    $pkgConfig = Get-Content -Raw -LiteralPath $PkgConfigPath | ConvertFrom-Json
    $pkgEntry = $pkgConfig.packages | Where-Object { $_.name -eq $PackageName } | Select-Object -First 1
    if ($pkgEntry -and $pkgEntry.rootUri) {
      $uriText = [string]$pkgEntry.rootUri
      $candidate = if ($uriText -like 'file://*') {
        ([System.Uri]$uriText).LocalPath
      } else {
        [System.IO.Path]::GetFullPath((Join-Path (Split-Path $PkgConfigPath -Parent) $uriText))
      }
      if (Test-Path -LiteralPath $candidate -PathType Container) {
        return $candidate.TrimEnd('\', '/')
      }
    }
  } catch {
    Write-Warning "[ohos_build] Failed to parse $PkgConfigPath for ${PackageName}: $($_.Exception.Message)"
  }
  return $null
}

function Invoke-OhosPubCachePatches {
  param([string]$Repo)
  $pubCache = if ($env:PUB_CACHE) { $env:PUB_CACHE } else { Join-Path $env:LOCALAPPDATA 'Pub\Cache' }
  $pkgConfigPath = Join-Path (Get-Location).Path '.dart_tool\package_config.json'

  function Resolve-LatestHostedPackageDir {
    param(
      [string]$PubCacheRoot,
      [string]$Prefix
    )
    $hostedParent = Join-Path $PubCacheRoot 'hosted'
    if (-not (Test-Path -LiteralPath $hostedParent)) {
      return $null
    }
    $candidates = Get-ChildItem -LiteralPath $hostedParent -Directory -ErrorAction SilentlyContinue |
      ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue } |
      Where-Object { $_.Name -like "$Prefix*" }
    if (-not $candidates) { return $null }
    $best = $candidates | Sort-Object {
      $verText = $_.Name.Substring($Prefix.Length) -replace '[-+].*$', ''
      try { [version]$verText } catch { [version]'0.0.0' }
    } | Select-Object -Last 1
    if ($best) { return $best.FullName.TrimEnd('\', '/') }
    return $null
  }

  $materialUiDir = Resolve-PackageDirFromConfig -PackageName 'material_ui' -PkgConfigPath $pkgConfigPath
  if (-not $materialUiDir) {
    $materialUiDir = Resolve-LatestHostedPackageDir -PubCacheRoot $pubCache -Prefix 'material_ui-'
  }
  if (-not $materialUiDir) {
    throw "[ohos_build] material_ui package not found in $pkgConfigPath or $pubCache\hosted\* (run flutter pub get first)"
  }
  Write-Host "[ohos_build] Applying material_ui patches to $materialUiDir ..."
  $materialPatchNames = @(
    'modal_barrier_material.patch',
    'navigation_drawer.patch',
    'popup_menu.patch',
    'fab.patch',
    'text_field.patch',
    'scaffold.patch',
    'tabs.patch',
    'hero_controller.patch',
    'app_bar.patch',
    'flexible_space_bar.patch',
    'bottom_sheet_android.patch'
  )
  foreach ($name in $materialPatchNames) {
    $ohosOverride = Join-Path $Repo "tool\ohos_patches\material\$name"
    $upstreamPatch = Join-Path $Repo "lib\scripts\material\$name"
    $chosen = if (Test-Path -LiteralPath $ohosOverride) { $ohosOverride } else { $upstreamPatch }
    Apply-PatchIdempotent -TargetDir $materialUiDir -PatchPath $chosen -Label "material/$name"
  }

  $cupertinoUiDir = Resolve-PackageDirFromConfig -PackageName 'cupertino_ui' -PkgConfigPath $pkgConfigPath
  if (-not $cupertinoUiDir) {
    $cupertinoUiDir = Resolve-LatestHostedPackageDir -PubCacheRoot $pubCache -Prefix 'cupertino_ui-'
  }
  if (-not $cupertinoUiDir) {
    throw "[ohos_build] cupertino_ui package not found in $pkgConfigPath or $pubCache\hosted\* (run flutter pub get first)"
  }
  Write-Host "[ohos_build] Applying cupertino_ui patches to $cupertinoUiDir ..."
  $cupertinoPatchNames = @('nav_bar.patch')
  foreach ($name in $cupertinoPatchNames) {
    $ohosOverride = Join-Path $Repo "tool\ohos_patches\cupertino\$name"
    $upstreamPatch = Join-Path $Repo "lib\scripts\cupertino\$name"
    $chosen = if (Test-Path -LiteralPath $ohosOverride) { $ohosOverride } else { $upstreamPatch }
    Apply-PatchIdempotent -TargetDir $cupertinoUiDir -PatchPath $chosen -Label "cupertino/$name"
  }

  # Add TargetPlatform.ohos arms to exhaustive TargetPlatform switches in pub-cache
  # material_ui / cupertino_ui packages (Flutter-OHOS adds TargetPlatform.ohos).
  $tpScript = Join-Path $Repo 'tool\ohos_patch_target_platform.dart'
  if (Test-Path -LiteralPath $tpScript) {
    & $DartBat $tpScript (Join-Path $materialUiDir 'lib') (Join-Path $cupertinoUiDir 'lib')
    if ($LASTEXITCODE -ne 0) {
      throw "[ohos_build] ohos_patch_target_platform.dart failed on pub cache (exit $LASTEXITCODE)"
    }
  }

  # Patch flutter_inappwebview_ohos to lazily allocate its manager WebviewController
  # instead of initializing ArkWeb eagerly at plugin attachment time.
  $inAppWebViewDir = Resolve-PackageDirFromConfig -PackageName 'flutter_inappwebview_ohos' -PkgConfigPath $pkgConfigPath
  if (-not $inAppWebViewDir) {
    $gitCacheDir = Join-Path $pubCache 'git'
    if (Test-Path -LiteralPath $gitCacheDir) {
      $fallback = Get-ChildItem -LiteralPath $gitCacheDir -Directory -Filter 'flutter_inappwebview-*' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'flutter_inappwebview_ohos' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Container } |
        Select-Object -Last 1
      if ($fallback) {
        $inAppWebViewDir = $fallback.TrimEnd('\', '/')
      }
    }
  }
  if (-not $inAppWebViewDir) {
    $inAppWebViewDir = Resolve-LatestHostedPackageDir -PubCacheRoot $pubCache -Prefix 'flutter_inappwebview_ohos-'
  }
  if (-not $inAppWebViewDir) {
    throw "[ohos_build] flutter_inappwebview_ohos package not found in $pkgConfigPath, $pubCache\git, or $pubCache\hosted\* (run flutter pub get first)"
  }
  $inAppWebViewRoot = Split-Path $inAppWebViewDir -Parent
  $inAppWebViewPatch = Join-Path $Repo 'tool\ohos_patches\inappwebview\lazy_controller.patch'
  if (-not (Test-Path -LiteralPath $inAppWebViewPatch)) {
    throw "[ohos_build] Missing patch file: $inAppWebViewPatch"
  }
  Write-Host "[ohos_build] Applying flutter_inappwebview_ohos patches to $inAppWebViewRoot ..."
  Apply-PatchIdempotent -TargetDir $inAppWebViewRoot -PatchPath $inAppWebViewPatch -Label 'inappwebview/lazy_controller.patch'
}

function Sync-EphemeralLibOverlay {
  param(
    [string]$Repo,
    [string]$WorkDir
  )
  $srcLib = Join-Path $Repo 'lib'
  $dstLib = Join-Path $WorkDir 'lib'

  # If dstLib is a legacy top-level junction, remove only the junction itself.
  if (Test-Path -LiteralPath $dstLib) {
    $item = Get-Item -LiteralPath $dstLib -Force
    if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
      cmd /c rmdir "$dstLib" 2>$null | Out-Null
    }
  }

  function Mount-OverlayLevel {
    param([string]$SrcDir, [string]$DstDir, [string]$DescendName)
    New-Item -ItemType Directory -Force -Path $DstDir | Out-Null
    $srcChildren = @(Get-ChildItem -LiteralPath $SrcDir -Force)
    $expectedNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($child in $srcChildren) {
      [void]$expectedNames.Add($child.Name)
    }
    foreach ($existing in Get-ChildItem -LiteralPath $DstDir -Force -ErrorAction SilentlyContinue) {
      if ($existing.Name -eq $DescendName) {
        continue
      }
      if (-not $expectedNames.Contains($existing.Name)) {
        if ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
          if ($existing.PSIsContainer) {
            cmd /c rmdir "$($existing.FullName)" 2>$null | Out-Null
          } else {
            Remove-Item -Force -LiteralPath $existing.FullName
          }
        } elseif ($existing.PSIsContainer) {
          Remove-Item -Recurse -Force -LiteralPath $existing.FullName
        } else {
          Remove-Item -Force -LiteralPath $existing.FullName
        }
      }
    }
    foreach ($child in $srcChildren) {
      $dstChild = Join-Path $DstDir $child.Name
      if ($child.Name -eq $DescendName) {
        continue
      }
      if ($child.PSIsContainer) {
        if (-not (Test-Path -LiteralPath $dstChild)) {
          New-Item -ItemType Junction -Path $dstChild -Target $child.FullName | Out-Null
        }
      } else {
        Copy-Item -Force -LiteralPath $child.FullName -Destination $dstChild
      }
    }
  }

  Mount-OverlayLevel -SrcDir $srcLib -DstDir $dstLib -DescendName 'common'
  Mount-OverlayLevel -SrcDir (Join-Path $srcLib 'common') -DstDir (Join-Path $dstLib 'common') -DescendName 'widgets'
  Mount-OverlayLevel -SrcDir (Join-Path $srcLib 'common\widgets') -DstDir (Join-Path $dstLib 'common\widgets') -DescendName 'flutter'

  # Also overlay lib/utils/font_utils.dart so dead-code _initWindows() (win32 v6)
  # compiles cleanly alongside openharmony-sig plugins' win32 v5 without touching upstream lib/.
  $srcUtils = Join-Path $srcLib 'utils'
  $dstUtils = Join-Path $dstLib 'utils'
  if (Test-Path -LiteralPath $dstUtils) {
    $uItem = Get-Item -LiteralPath $dstUtils -Force
    if ($uItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
      cmd /c rmdir "$dstUtils" 2>$null | Out-Null
    }
  }
  Mount-OverlayLevel -SrcDir $srcUtils -DstDir $dstUtils -DescendName 'font_utils.dart'
  $srcFontUtils = Join-Path $srcUtils 'font_utils.dart'
  $dstFontUtils = Join-Path $dstUtils 'font_utils.dart'
  $fontRaw = [System.IO.File]::ReadAllText($srcFontUtils)
  $fontPatched = $fontRaw `
    -replace 'GetDC\(null\)', 'GetDC(0)' `
    -replace 'const LPARAM\(0\)', '0' `
    -replace 'ReleaseDC\(null, hdc\)', 'ReleaseDC(0, hdc)'
  [System.IO.File]::WriteAllText($dstFontUtils, $fontPatched, (New-Object System.Text.UTF8Encoding $false))

  # Copy only lib/common/widgets/flutter locally in .ohos_ephemeral so we can add
  # TargetPlatform.ohos arms without touching upstream lib/.
  $srcFlutterWidgets = Join-Path $srcLib 'common\widgets\flutter'
  $dstFlutterWidgets = Join-Path $dstLib 'common\widgets\flutter'
  if (Test-Path -LiteralPath $dstFlutterWidgets) {
    $fwItem = Get-Item -LiteralPath $dstFlutterWidgets -Force
    if ($fwItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
      cmd /c rmdir "$dstFlutterWidgets" 2>$null | Out-Null
    } else {
      Remove-Item -Recurse -Force -LiteralPath $dstFlutterWidgets
    }
  }
  Copy-Item -Recurse -Force -LiteralPath $srcFlutterWidgets -Destination $dstFlutterWidgets

  $tpScript = Join-Path $Repo 'tool\ohos_patch_target_platform.dart'
  if (Test-Path -LiteralPath $tpScript) {
    & $DartBat $tpScript $dstFlutterWidgets
    if ($LASTEXITCODE -ne 0) {
      throw "[ohos_build] ohos_patch_target_platform.dart failed on ephemeral lib overlay (exit $LASTEXITCODE)"
    }
  }
}

function Sync-EphemeralOhosOverlay {
  param(
    [string]$Repo,
    [string]$WorkDir,
    [string]$Arch = 'arm64-v8a',
    [string]$NativeSourceDir = ''
  )
  $srcOhos = Join-Path $Repo 'ohos'
  $dstOhos = Join-Path $WorkDir 'ohos'

  # Remove legacy top-level junction so __dirname inside hvigorfile.ts resolves
  # to .ohos_ephemeral/ohos (and path.dirname(__dirname) resolves to .ohos_ephemeral).
  if (Test-Path -LiteralPath $dstOhos) {
    $item = Get-Item -LiteralPath $dstOhos -Force
    if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
      cmd /c rmdir "$dstOhos" 2>$null | Out-Null
    }
  }

  New-Item -ItemType Directory -Force -Path $dstOhos | Out-Null
  $skipNames = @('oh_modules', 'node_modules', '.hvigor', 'build', '.cxx', 'har', 'local.properties')

  function Place-NativeLib {
    param([string]$SrcPath, [string]$DstPath)
    $parent = Split-Path -Parent $DstPath
    if (-not (Test-Path -LiteralPath $parent)) {
      New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $srcItem = Get-Item -LiteralPath $SrcPath
    if (Test-Path -LiteralPath $DstPath) {
      $existing = Get-Item -LiteralPath $DstPath
      if ($existing.Length -eq $srcItem.Length -and $existing.LastWriteTimeUtc -eq $srcItem.LastWriteTimeUtc) {
        return
      }
      Remove-Item -Force -LiteralPath $DstPath
    }
    try {
      New-Item -ItemType HardLink -Path $DstPath -Target $SrcPath -ErrorAction Stop | Out-Null
    } catch {
      Copy-Item -Force -LiteralPath $SrcPath -Destination $DstPath
    }
  }

  foreach ($child in Get-ChildItem -LiteralPath $srcOhos -Force) {
    if ($skipNames -contains $child.Name) { continue }
    $dstChild = Join-Path $dstOhos $child.Name
    if ($child.Name -eq 'entry') {
      New-Item -ItemType Directory -Force -Path $dstChild | Out-Null
      foreach ($eChild in Get-ChildItem -LiteralPath $child.FullName -Force) {
        if ($skipNames -contains $eChild.Name) { continue }
        $dstEChild = Join-Path $dstChild $eChild.Name
        if ($eChild.Name -eq 'libs') {
          # Hvigor skips Windows directory junctions during ProcessLibs, which drops
          # transitive native deps like libdep.so. Materialize real directories and
          # NTFS hardlinks (or copy fallback) so ProcessLibs packages every .so.
          if (Test-Path -LiteralPath $dstEChild) {
            $libsItem = Get-Item -LiteralPath $dstEChild -Force
            if ($libsItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
              cmd /c rmdir "$dstEChild" 2>$null | Out-Null
            }
          }
          New-Item -ItemType Directory -Force -Path $dstEChild | Out-Null

          if ($Arch -eq 'x86_64') {
            # Remove any arm64-v8a or non-x86_64 directories so Hvigor never mixes ABIs.
            foreach ($abiDir in Get-ChildItem -LiteralPath $dstEChild -Directory -ErrorAction SilentlyContinue) {
              if ($abiDir.Name -ne 'x86_64') {
                Remove-Item -Recurse -Force -LiteralPath $abiDir.FullName
              }
            }
            $dstX64Dir = Join-Path $dstEChild 'x86_64'
            New-Item -ItemType Directory -Force -Path $dstX64Dir | Out-Null

            $srcMpv = Join-Path $NativeSourceDir 'libmpv.so'
            if (-not (Test-Path -LiteralPath $srcMpv)) {
              throw "[ohos_build] Missing x86_64 libmpv.so in -NativeDir '$NativeSourceDir'."
            }
            Assert-ElfFileMatchArch -FilePath $srcMpv -Arch 'x86_64'
            Place-NativeLib -SrcPath $srcMpv -DstPath (Join-Path $dstX64Dir 'libmpv.so')

            $srcDep = Join-Path $NativeSourceDir 'libdep.so'
            $dstDep = Join-Path $dstX64Dir 'libdep.so'
            if (Test-Path -LiteralPath $srcDep) {
              Assert-ElfFileMatchArch -FilePath $srcDep -Arch 'x86_64'
              Place-NativeLib -SrcPath $srcDep -DstPath $dstDep
            } elseif (Test-Path -LiteralPath $dstDep) {
              Remove-Item -Force -LiteralPath $dstDep
            }
          } else {
            # Remove any stale x86_64 directory when building default arm64-v8a.
            $staleX64 = Join-Path $dstEChild 'x86_64'
            if (Test-Path -LiteralPath $staleX64) {
              Remove-Item -Recurse -Force -LiteralPath $staleX64
            }
            $expectedLibs = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($libFile in Get-ChildItem -LiteralPath $eChild.FullName -Recurse -File) {
              $relLib = $libFile.FullName.Substring($eChild.FullName.Length).TrimStart('\')
              [void]$expectedLibs.Add($relLib)
              Place-NativeLib -SrcPath $libFile.FullName -DstPath (Join-Path $dstEChild $relLib)
            }
            foreach ($dstLibFile in Get-ChildItem -LiteralPath $dstEChild -Recurse -File -ErrorAction SilentlyContinue) {
              $dstRelLib = $dstLibFile.FullName.Substring($dstEChild.Length).TrimStart('\')
              if (-not $expectedLibs.Contains($dstRelLib)) {
                Remove-Item -Force -LiteralPath $dstLibFile.FullName
              }
            }
          }
        } elseif ($eChild.PSIsContainer) {
          if (Test-Path -LiteralPath $dstEChild) {
            Remove-Item -Recurse -Force -LiteralPath $dstEChild
          }
          Copy-Item -Recurse -Force -LiteralPath $eChild.FullName -Destination $dstChild
        } else {
          Copy-Item -Force -LiteralPath $eChild.FullName -Destination $dstEChild
        }
      }

      if ($Arch -eq 'x86_64') {
        $entryProfile = Join-Path $dstChild 'build-profile.json5'
        $profileRaw = [System.IO.File]::ReadAllText($entryProfile)
        $profilePatched = [regex]::Replace($profileRaw, '"abiFilters"\s*:\s*\[[^\]]*\]', '"abiFilters": ["x86_64"]')
        [System.IO.File]::WriteAllText($entryProfile, $profilePatched, (New-Object System.Text.UTF8Encoding $false))

        $cmakePath = Join-Path $dstChild 'src\main\cpp\CMakeLists.txt'
        $cmakeRaw = [System.IO.File]::ReadAllText($cmakePath)
        $cmakePatched = $cmakeRaw.Replace(
          'if(NOT OHOS_ARCH STREQUAL "arm64-v8a")',
          'if(NOT OHOS_ARCH STREQUAL "arm64-v8a" AND NOT OHOS_ARCH STREQUAL "x86_64")'
        )
        $hasDep = Test-Path -LiteralPath (Join-Path $dstChild 'libs\x86_64\libdep.so')
        if (-not $hasDep) {
          # Staged x86_64 libmpv.so statically bundles carrier dependencies (no libdep.so).
          $depStart = $cmakePatched.IndexOf('add_library(mpv_dependencies')
          $depEnd = $cmakePatched.IndexOf('add_library(bilimpv')
          if ($depStart -ge 0 -and $depEnd -gt $depStart) {
            $depReplacement = @"
set_target_properties(mpv PROPERTIES IMPORTED_SONAME "libmpv.so")
if(NOT EXISTS "`${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/`${OHOS_ARCH}/libmpv.so")
  message(FATAL_ERROR "Missing reviewed player dependency: libmpv.so")
endif()

"@
            $cmakePatched = $cmakePatched.Substring(0, $depStart) + $depReplacement + $cmakePatched.Substring($depEnd)
          }
        }
        [System.IO.File]::WriteAllText($cmakePath, $cmakePatched, (New-Object System.Text.UTF8Encoding $false))
      }

      # Clear stale CMake caches and build intermediates for other ABIs so Hvigor doesn't reuse mismatched objects.
      $otherAbi = if ($Arch -eq 'x86_64') { 'arm64-v8a' } else { 'x86_64' }
      foreach ($cacheDirName in @('.cxx', 'build')) {
        $cacheDir = Join-Path $dstChild $cacheDirName
        if (Test-Path -LiteralPath $cacheDir) {
          $otherFound = Get-ChildItem -LiteralPath $cacheDir -Recurse -Directory -Filter $otherAbi -ErrorAction SilentlyContinue
          if ($otherFound) {
            Remove-Item -Recurse -Force -LiteralPath $cacheDir
          }
        }
      }
    } elseif ($child.PSIsContainer) {
      if (Test-Path -LiteralPath $dstChild) {
        $dstChildItem = Get-Item -LiteralPath $dstChild -Force
        if ($dstChildItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
          cmd /c rmdir "$dstChild" 2>$null | Out-Null
        } else {
          Remove-Item -Recurse -Force -LiteralPath $dstChild
        }
      }
      Copy-Item -Recurse -Force -LiteralPath $child.FullName -Destination $dstOhos
    } else {
      Copy-Item -Force -LiteralPath $child.FullName -Destination $dstChild
    }
  }

  $rootProfile = Join-Path $dstOhos 'build-profile.json5'
  if (Test-Path -LiteralPath $rootProfile) {
    $rootRaw = [System.IO.File]::ReadAllText($rootProfile)
    $rootModified = $false
    if ((Test-OhosSigningConfigured -OhosRoot $dstOhos) -and ($rootRaw -notmatch '"signingConfig"\s*:')) {
      $rootRaw = [regex]::Replace(
        $rootRaw,
        '("products"\s*:\s*\[\s*\{\s*"name"\s*:\s*"default"\s*,)',
        "`$1`n        `"signingConfig`": `"default`","
      )
      $rootModified = $true
    }
    if (($Arch -eq 'x86_64') -and ($rootRaw -notmatch '"abiFilters"')) {
      $rootRaw = [regex]::Replace(
        $rootRaw,
        '("runtimeOS"\s*:\s*"HarmonyOS")\s*,?',
        "`$1,`n        `"buildOption`": { `"externalNativeOptions`": { `"abiFilters`": [`"x86_64`"] } },",
        1
      )
      $rootModified = $true
    }
    if ($rootModified) {
      [System.IO.File]::WriteAllText($rootProfile, $rootRaw, (New-Object System.Text.UTF8Encoding $false))
    }
  }
}

Initialize-DevEcoEnv -Root $DevEcoRoot -FlutterRoot $FlutterOhosRoot

Push-Location -LiteralPath $RepoRoot
try {
  Write-Host "[ohos_build] Repo:         $RepoRoot"
  Write-Host "[ohos_build] flutter_ohos: $FlutterOhosRoot"
  Write-Host "[ohos_build] DevEco SDK:   $env:DEVECO_SDK_HOME"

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
    Write-Warning "[ohos_build] SDK blocker: '$FlutterOhosRoot' has Flutter $installedFlutter / Dart $installedDart, but PiliPlus requires Flutter >=3.50 & Dart >=$requiredDart."
  } elseif ($installedFlutter -and $requiredFlutter -and ($installedFlutter -ne $requiredFlutter) -and (-not $EphemeralWorkspace)) {
    Write-Warning "[ohos_build] Upstream pubspec.yaml pins exact flutter: $requiredFlutter while SDK reports $installedFlutter. Re-run with -EphemeralWorkspace."
  }

  if ($TargetArch -eq 'x86_64') {
    if (-not $EphemeralWorkspace) {
      throw "[ohos_build] -TargetArch x86_64 requires -EphemeralWorkspace so repository ohos/ remains arm64-v8a."
    }
    if ([string]::IsNullOrWhiteSpace($NativeDir) -or -not (Test-Path -LiteralPath $NativeDir)) {
      throw "[ohos_build] -TargetArch x86_64 requires -NativeDir pointing to a directory containing x86_64 libmpv.so (and optional libdep.so)."
    }
    $NativeDir = (Resolve-Path -LiteralPath $NativeDir).Path
    Write-Host "[ohos_build] TargetArch:   $TargetArch ($TargetPlatform)"
    Write-Host "[ohos_build] NativeDir:    $NativeDir"
  }

  $WorkDir = $RepoRoot
  if ($EphemeralWorkspace) {
    $WorkDir = Join-Path $RepoRoot $EphemeralDir
    Write-Host "[ohos_build] Preparing ephemeral OHOS workspace at $WorkDir ..."
    $dartArgs += @('--ephemeral-dir', $WorkDir, '--sdk', $EphemeralSdk, '--flutter', $EphemeralFlutter)
    & $DartBat @dartArgs
    if ($LASTEXITCODE -ne 0) { throw "ohos_pubspec.dart ephemeral generation failed (exit $LASTEXITCODE)" }

    foreach ($dirName in @('assets', 'ohos_plugins', 'tool')) {
      $src = Join-Path $RepoRoot $dirName
      $dst = Join-Path $WorkDir $dirName
      if ((Test-Path -LiteralPath $src) -and (-not (Test-Path -LiteralPath $dst))) {
        New-Item -ItemType Junction -Path $dst -Target $src | Out-Null
      }
    }
    Sync-EphemeralLibOverlay -Repo $RepoRoot -WorkDir $WorkDir
    Sync-EphemeralOhosOverlay -Repo $RepoRoot -WorkDir $WorkDir -Arch $TargetArch -NativeSourceDir $NativeDir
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

    # Hvigor rejects Windows directory junctions in modules[].srcPath; rewrite
    # short PUB_CACHE junction (C:\.pc) and ephemeral ohos_plugins junction to real paths.
    $pluginDepsPath = Join-Path $WorkDir '.flutter-plugins-dependencies'
    if (Test-Path -LiteralPath $pluginDepsPath) {
      $realPubCache = Join-Path $env:LOCALAPPDATA 'Pub\Cache'
      $realPubCacheEsc2 = $realPubCache.Replace('\', '\\')
      $realPubCacheEsc4 = $realPubCache.Replace('\', '\\\\')
      $ephemeralSeg = ($EphemeralDir.Trim('\', '/')) -replace '/', '\'
      $rawDeps = [System.IO.File]::ReadAllText($pluginDepsPath)
      $fixedDeps = $rawDeps.Replace('C:\\\\.pc\\\\', "$realPubCacheEsc4\\\\")
      $fixedDeps = $fixedDeps.Replace('C:\\.pc\\', "$realPubCacheEsc2\\")
      if (-not [string]::IsNullOrWhiteSpace($ephemeralSeg)) {
        $ephemeralSegEsc2 = $ephemeralSeg.Replace('\', '\\')
        $ephemeralSegEsc4 = $ephemeralSeg.Replace('\', '\\\\')
        $fixedDeps = $fixedDeps.Replace("\\\\${ephemeralSegEsc4}\\\\ohos_plugins\\\\", '\\\\ohos_plugins\\\\')
        $fixedDeps = $fixedDeps.Replace("\\${ephemeralSegEsc2}\\\\ohos_plugins\\\\", '\\ohos_plugins\\\\')
        $fixedDeps = $fixedDeps.Replace("\\${ephemeralSegEsc2}\\ohos_plugins\\", '\\ohos_plugins\\')
      }
      [System.IO.File]::WriteAllText($pluginDepsPath, $fixedDeps, (New-Object System.Text.UTF8Encoding $false))
    }

    if ($ApplyFrameworkPatches) {
      Invoke-OhosFrameworkPatches -FlutterRoot $FlutterOhosRoot -Repo $RepoRoot
      Invoke-OhosPubCachePatches -Repo $RepoRoot
    }

    if ($PubGetOnly) {
      Write-Host "[ohos_build] -PubGetOnly complete."
      exit 0
    }

    $effectiveNoCodesign = $NoCodesign.IsPresent
    if (-not $effectiveNoCodesign -and -not (Test-OhosSigningConfigured -OhosRoot (Join-Path $WorkDir 'ohos'))) {
      Write-Host "[ohos_build] No signingConfigs in ohos/build-profile.json5; enabling --no-codesign."
      $effectiveNoCodesign = $true
    }

    $buildArgs = @('build', 'hap', "--$BuildMode", '--no-pub', '--target-platform', $TargetPlatform, '--dart-define=ENABLE_FLEX_OVERFLOW=false')
    if ($effectiveNoCodesign) {
      $buildArgs += '--no-codesign'
    }

    Write-Host "[ohos_build] Running flutter $($buildArgs -join ' ') ..."
    & $FlutterBat @buildArgs
    if ($LASTEXITCODE -ne 0) { throw "flutter build hap failed (exit $LASTEXITCODE)" }

    $hapCandidates = Get-ChildItem -Recurse -File (Join-Path $WorkDir 'ohos\entry\build') -Filter '*.hap' -ErrorAction SilentlyContinue
    if ($hapCandidates) {
      Write-Host "[ohos_build] Built HAP artifacts:"
      $hapCandidates | ForEach-Object {
        Write-Host "  $($_.FullName) ($($_.Length) bytes)"
        Assert-HapNativeArch -HapPath $_.FullName -Arch $TargetArch
      }
    }
  } finally {
    Pop-Location
  }

  Assert-PubspecClean -Stage 'post-build'
  Write-Host "[ohos_build] Done. Upstream pubspec.yaml verified untouched."
} finally {
  Pop-Location
}
