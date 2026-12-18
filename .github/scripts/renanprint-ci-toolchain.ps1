[CmdletBinding()]
param([switch]$Nsis)

# Prepares a hosted windows-2025-vs2026 runner for the repository build scripts:
# disk layout, Rust, CMake 4.2+, Ninja, libclang and (optionally) NSIS.
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path

function Add-Env([string]$Name, [string]$Value) {
    Set-Item -Path "Env:$Name" -Value $Value
    "$Name=$Value" | Out-File -FilePath $env:GITHUB_ENV -Append -Encoding utf8
}

# Disk: put the heavy trees on the drive with the most free space.
$drives = @(Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Free -gt 0 } |
    Sort-Object Free -Descending)
$drives | Format-Table Name, @{ n = 'FreeGB'; e = { [int]($_.Free / 1GB) } } | Out-String | Write-Host
$workspaceDrive = $repoRoot.Substring(0, 1)
$bigDrive = $drives[0].Name
$workRoot = "${bigDrive}:\rp-work"
New-Item -ItemType Directory -Force -Path $workRoot | Out-Null
Add-Env RENANPRINT_WORK_ROOT $workRoot
$workspaceFree = (Get-PSDrive -Name $workspaceDrive).Free
if ($bigDrive -ne $workspaceDrive -and $workspaceFree -lt 80GB) {
    foreach ($name in @('.tools', 'build')) {
        $link = Join-Path $repoRoot $name
        if (Test-Path -LiteralPath $link) { continue }
        $target = Join-Path $workRoot $name
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        New-Item -ItemType Junction -Path $link -Target $target | Out-Null
        Write-Host "Linked $link -> $target"
    }
}

# Rust: pin the repository's declared minimum. The code builds with -Dwarnings, and
# newer stable releases deprecate APIs it still uses (e.g. AtomicU64::fetch_update).
$rust = (Get-Content -Raw (Join-Path $repoRoot 'scripts/build-toolchain.json') | ConvertFrom-Json).rustMinimum
& rustup set profile minimal
& rustup toolchain install $rust --no-self-update
if ($LASTEXITCODE) { throw "rustup could not install Rust $rust." }
& rustup default $rust
& rustc -vV

# CMake: the Visual Studio 2026 generator needs CMake 4.2 or newer.
$cmakeOk = $false
$cmake = Get-Command cmake -ErrorAction SilentlyContinue
if ($cmake -and ((& cmake --version | Select-Object -First 1) -match 'version (\d+)\.(\d+)')) {
    $cmakeOk = [int]$Matches[1] -gt 4 -or ([int]$Matches[1] -eq 4 -and [int]$Matches[2] -ge 2)
}
if (-not $cmakeOk) {
    & python -m pip install --disable-pip-version-check --quiet 'cmake>=4.2,<4.4'
    if ($LASTEXITCODE) { throw 'CMake 4.2+ could not be installed.' }
    $scripts = & python -c "import sysconfig; print(sysconfig.get_path('scripts'))"
    $scripts | Out-File -FilePath $env:GITHUB_PATH -Append -Encoding utf8
    $env:Path = "$scripts;$env:Path"
}
& cmake --version | Select-Object -First 1

# Ninja drives the sccache-wrapped MSVC build.
if (-not (Get-Command ninja -ErrorAction SilentlyContinue)) {
    & python -m pip install --disable-pip-version-check --quiet ninja
    if ($LASTEXITCODE) { throw 'Ninja could not be installed.' }
    $scripts = & python -c "import sysconfig; print(sysconfig.get_path('scripts'))"
    $scripts | Out-File -FilePath $env:GITHUB_PATH -Append -Encoding utf8
}

# libclang for Rust bindgen.
foreach ($candidate in @("$env:ProgramFiles\LLVM\bin")) {
    if (Test-Path -LiteralPath (Join-Path $candidate 'libclang.dll')) {
        Add-Env LIBCLANG_PATH $candidate
        break
    }
}

if ($Nsis -and -not (Get-Command makensis -ErrorAction SilentlyContinue) -and
    -not (Test-Path "${env:ProgramFiles(x86)}\NSIS\makensis.exe")) {
    & choco install nsis --yes --no-progress
    if ($LASTEXITCODE) { throw 'NSIS provisioning failed.' }
}
