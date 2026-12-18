param(
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$Destination,
    [string]$Arch = 'msvc2022_64',
    [string[]]$Modules = @('qtbase', 'qtsvg', 'qttools', 'qttranslations', 'qtimageformats')
)

# Installs prebuilt shared Qt from the official online repository. Qt 6.12 moved
# its packages into per-architecture folders (qt6_6120/qt6_6120_<arch>/), a
# layout aqtinstall 3.3.0 cannot read, so the archives are fetched directly.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$flat = $Version -replace '\.', ''
$repo = "https://download.qt.io/online/qtsdkrepository/windows_x86/desktop/qt6_$flat/qt6_${flat}_$Arch"
[xml]$updates = (Invoke-WebRequest -Uri "$repo/Updates.xml" -UseBasicParsing).Content

$packages = $updates.Updates.PackageUpdate | Where-Object {
    $_.Name -like "qt.qt6.$flat.*win64_$Arch" -and $_.Name -notmatch 'debug_info'
}
$downloads = foreach ($package in $packages) {
    foreach ($archive in ($package.DownloadableArchives -split ',\s*' | Where-Object { $_ })) {
        $module = ($archive -split '-')[0]
        if ($Modules -contains $module) {
            "$repo/$($package.Name)/$($package.Version)$archive"
        }
    }
}
$found = $downloads | ForEach-Object { ((Split-Path $_ -Leaf) -replace '^[^a-z]*', '' -split '-')[0] }
$missing = $Modules | Where-Object { $found -notcontains $_ }
if ($missing) { throw "Qt $Version ($Arch) has no archive for: $($missing -join ', ')" }

New-Item -ItemType Directory -Force -Path $Destination | Out-Null
$temp = Join-Path ([IO.Path]::GetTempPath()) "qt-$flat-archives"
New-Item -ItemType Directory -Force -Path $temp | Out-Null
foreach ($url in $downloads) {
    $file = Join-Path $temp (Split-Path $url -Leaf)
    Write-Host "Downloading $(Split-Path $url -Leaf)"
    Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing
    Invoke-WebRequest -Uri "$url.sha1" -OutFile "$file.sha1" -UseBasicParsing
    $expected = ((Get-Content -Raw "$file.sha1").Trim() -split '\s+')[0]
    $actual = (Get-FileHash -Algorithm SHA1 $file).Hash
    if ($actual -ne $expected) { throw "SHA1 mismatch for $file" }
    & 7z x -y -bso0 -bsp0 "-o$Destination" $file
    if ($LASTEXITCODE -ne 0) { throw "7z failed for $file" }
}
Remove-Item -Recurse -Force $temp

if (-not (Test-Path (Join-Path $Destination 'lib/cmake/Qt6/Qt6Config.cmake'))) {
    throw "Qt6Config.cmake not found under $Destination"
}
