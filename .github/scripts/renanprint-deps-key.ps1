# Prints the key of the prebuilt dependency bundle (vcpkg tree + Qt). Any change
# to the vcpkg manifest, overlays, baseline or Qt pin produces a new bundle tag.
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
Push-Location $repo
try {
    $inputs = @(
        'vcpkg.json', 'vcpkg-configuration.json', 'scripts/bootstrap.ps1', 'scripts/qt-toolchain.json',
        'cmake/vcpkg-windows-triplet-environment.cmake',
        '.github/scripts/renanprint-install-qt.ps1',
        '.github/workflows/renanprint-deps.yml'
    ) + @(Get-ChildItem cmake -File -Filter 'vcpkg-msvc-*.cmake' | ForEach-Object { "cmake/$($_.Name)" }) +
        @(Get-ChildItem cmake/vcpkg-overlay-ports, cmake/vcpkg-overlay-triplets -Recurse -File |
            ForEach-Object { (Resolve-Path -Relative $_.FullName).TrimStart('.', '\', '/').Replace('\', '/') })
    $sha = [Security.Cryptography.SHA256]::Create()
    foreach ($file in ($inputs | Sort-Object -Unique)) {
        $name = [Text.Encoding]::UTF8.GetBytes("$file`n")
        [void]$sha.TransformBlock($name, 0, $name.Length, $null, 0)
        $bytes = [IO.File]::ReadAllBytes((Join-Path $repo $file))
        [void]$sha.TransformBlock($bytes, 0, $bytes.Length, $null, 0)
    }
    [void]$sha.TransformFinalBlock([byte[]]::new(0), 0, 0)
    -join ($sha.Hash[0..7] | ForEach-Object { $_.ToString('x2') })
} finally {
    Pop-Location
}
