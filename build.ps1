# Checks, tests and builds BloodBind-Setup.exe. Needs Blood 0.0.22, LLVM, and Visual Studio's C++ tools.
param([switch]$SkipTests)
$ErrorActionPreference = 'Stop'
$env:Path = "$env:LOCALAPPDATA\Programs\Blood\bin;$env:ProgramFiles\LLVM\bin;$env:Path"
Push-Location $PSScriptRoot
try {
    # The version is written in three places; they have to agree.
    $version = [regex]::Match((Get-Content app\update.blood -Raw), 'VERSION: str = "([\d.]+)"').Groups[1].Value
    foreach ($f in 'app\package.blood', 'art\app.rc') { if (-not (Get-Content $f -Raw).Contains("`"$version`"")) { throw "$f doesn't say version $version" } }
    if (-not $SkipTests) {
        blood check;          if ($LASTEXITCODE) { throw 'check failed' }
        blood test bloodbind; if ($LASTEXITCODE) { throw 'tests failed' }
    }
    blood build bloodbind.main -o BloodBind-Setup.exe; if ($LASTEXITCODE) { throw 'build failed (is BloodBind still running?)' }
    # Blood 0.0.22 can only build console programs. Mark this one as a windowed app, so that no
    # console opens: a two-byte field in the program's header, 3 = console, 2 = windowed.
    $path = Join-Path $PSScriptRoot 'BloodBind-Setup.exe'
    $bytes = [IO.File]::ReadAllBytes($path)
    $field = [BitConverter]::ToInt32($bytes, 0x3C) + 0x5C
    if ($bytes[$field] -notin 2, 3) { throw 'unexpected program header' }
    $bytes[$field] = 2
    [IO.File]::WriteAllBytes($path, $bytes)
    # Blood can't embed icons yet either, so add them (and the logo and version) to the finished file.
    llvm-rc /FO "$env:TEMP\bloodbind.res" art\app.rc; if ($LASTEXITCODE) { throw 'resources failed' }
    & "$PSScriptRoot\tools\add-resources.ps1" -Exe $path -Res "$env:TEMP\bloodbind.res"
    $bytes = [IO.File]::ReadAllBytes($path)
    "Built $path ($([math]::Round($bytes.Length / 1MB, 1)) MB)"
} finally { Pop-Location }
