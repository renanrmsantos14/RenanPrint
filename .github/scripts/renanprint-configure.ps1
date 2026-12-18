param(
    [Parameter(Mandatory)][string]$QtRoot,
    [Parameter(Mandatory)][string]$InstalledDir,
    [string]$BuildDir = 'build/rp',
    [string]$TripletDir,
    [switch]$ManifestInstall
)

# Configures the CI-only snow_shot build. The deps workflow runs it with
# -ManifestInstall to produce the vcpkg tree; the build workflow reuses that tree.
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path.Replace('\', '/')
$QtRoot = $QtRoot.Replace('\', '/')
$InstalledDir = $InstalledDir.Replace('\', '/')
$env:VCPKG_ROOT = "$repo/.tools/vcpkg"
$overlays = (Get-ChildItem "$repo/cmake/vcpkg-overlay-ports" -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'portfile.cmake') } |
    ForEach-Object { $_.FullName.Replace('\', '/') }) -join ';'
if (-not $TripletDir) { $TripletDir = "$repo/cmake/vcpkg-overlay-triplets" }
$TripletDir = $TripletDir.Replace('\', '/')
$manifest = if ($ManifestInstall) { 'ON' } else { 'OFF' }

& cmake -S $repo -B $BuildDir -G Ninja `
    -DCMAKE_BUILD_TYPE=Release `
    "-DCMAKE_TOOLCHAIN_FILE=$repo/.tools/vcpkg/scripts/buildsystems/vcpkg.cmake" `
    -DVCPKG_TARGET_TRIPLET=x64-windows `
    "-DVCPKG_INSTALLED_DIR=$InstalledDir" `
    "-DVCPKG_OVERLAY_PORTS=$overlays" `
    "-DVCPKG_OVERLAY_TRIPLETS=$TripletDir" `
    "-DVCPKG_MANIFEST_INSTALL=$manifest" `
    -DVCPKG_MANIFEST_FEATURES=snow-shot `
    "-DQt6_DIR=$QtRoot/lib/cmake/Qt6" `
    "-DCMAKE_PREFIX_PATH=$QtRoot" `
    -DCMAKE_C_COMPILER_LAUNCHER=sccache `
    -DCMAKE_CXX_COMPILER_LAUNCHER=sccache `
    -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreadedDLL `
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION_RELEASE=OFF `
    -DSNOW_APPS_ENABLE_RELEASE_OPTIMIZATION=OFF `
    -DSNOW_APPS_ENABLE_RELEASE_SIZE_OPTIMIZATION=OFF `
    -DSNOW_APPS_STRICT_COMPILE=ON `
    -DSNOW_APPS_BUILD_TESTS=OFF `
    -DSNOW_APPS_BUILD_BENCHMARKS=OFF `
    -DSNOW_APPS_BUILD_SNOW_SHOT=ON `
    -DSNOW_APPS_BUILD_SNOW_SHOT_MINI=OFF `
    -DSNOW_APPS_RELEASE_STATIC=OFF `
    -DSNOW_APPS_QT_STATIC=OFF `
    -DSNOW_APPS_PACKAGE_SNOW_SHOT=OFF `
    -DSNOW_RUST_RELEASE_PROFILE=release-fast `
    -DSNOW_APPS_API_BASE_URL=https://snowshot.top `
    -DSNOW_APPS_FREE_TRANSLATION_API_BASE_URL=https://index-translate.bilibili.com/v1 `
    -DSNOW_IMAGE_PROFILE=redistributable
if ($LASTEXITCODE) { throw "CMake configure failed ($LASTEXITCODE)" }
