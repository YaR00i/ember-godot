param(
    [Parameter(Mandatory)][string]$GodotConsole,
    [Parameter(Mandatory)][string]$ProjectPath,
    [Parameter(Mandatory)][string]$TestRoot,
    [switch]$ForwardPlus
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath $ProjectPath).ProviderPath
if ((Test-Path -LiteralPath (Join-Path $project '.git')) -or
    -not (Test-Path -LiteralPath (Join-Path $project 'project.godot') -PathType Leaf)) {
    throw 'Use a disposable project copy without Git metadata.'
}
$exe = (Resolve-Path -LiteralPath $GodotConsole).ProviderPath
$runId = 'locked_' + [Guid]::NewGuid().ToString('N')
$results = Join-Path ([IO.Path]::GetFullPath($TestRoot)) $runId
$env:APPDATA = Join-Path $results 'appdata'
$env:LOCALAPPDATA = Join-Path $results 'localappdata'
$env:EMBER_SAVE_SAFETY_DIR = $results
$env:EMBER_SAVE_SAFETY_LOCK_RUN = $runId
New-Item -ItemType Directory -Path $env:APPDATA, $env:LOCALAPPDATA -Force | Out-Null

$test = 'res://tools/test_save_recovery_safety.gd'
& $exe --path $project --headless --script $test 2>&1 |
    Tee-Object -FilePath (Join-Path $results 'recovery-suite.log')
$suiteExit = $LASTEXITCODE
if ($suiteExit -eq 2) { throw 'The recovery test refused its fixture.' }

$seedLog = Join-Path $results 'archive-fixture.log'
& $exe --path $project --headless --script $test -- setup-locked-save 2>&1 |
    Tee-Object -FilePath $seedLog
if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the archive fixture.' }

$sourceLine = Get-Content -LiteralPath $seedLog | Where-Object { $_ -like 'LOCK_SOURCE=*' } | Select-Object -First 1
if (-not $sourceLine) { throw 'The fixture did not report a source path.' }
$source = [IO.Path]::GetFullPath($sourceLine.Substring('LOCK_SOURCE='.Length))
$separator = [IO.Path]::DirectorySeparatorChar
$profilePrefix = [IO.Path]::GetFullPath($env:APPDATA).TrimEnd($separator) + $separator
$fixturePart = $separator + [IO.Path]::Combine('ember-tests', 'save-safety', $runId) + $separator
if (-not $source.StartsWith($profilePrefix, [StringComparison]::OrdinalIgnoreCase) -or
    -not $source.Contains($fixturePart) -or [IO.Path]::GetFileName($source) -cne 'autosave.json') {
    throw 'The source is outside the per-run fixture.'
}

$original = Get-FileHash -LiteralPath $source
$share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
$stream = [IO.File]::Open($source, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, $share)
try {
    $lockLength = [Math]::Min(7, $stream.Length - 2)
    if ($lockLength -le 0) { throw 'The source is too short for the test lock.' }
    $stream.Lock(2, $lockLength)
    try {
        & $exe --path $project --headless --script $test -- archive-locked-save 2>&1 |
            Tee-Object -FilePath (Join-Path $results 'archive-locked-read.log')
        $archiveExit = $LASTEXITCODE
    } finally {
        $stream.Unlock(2, $lockLength)
    }
} finally {
    $stream.Dispose()
}

$survives = (Test-Path -LiteralPath $source -PathType Leaf) -and
    (Get-FileHash -LiteralPath $source).Hash -eq $original.Hash

$env:EMBER_SAVE_SAFETY_DIR = Join-Path $results 'hud'
$env:APPDATA = Join-Path $env:EMBER_SAVE_SAFETY_DIR 'appdata'
$env:LOCALAPPDATA = Join-Path $env:EMBER_SAVE_SAFETY_DIR 'localappdata'
New-Item -ItemType Directory -Path $env:APPDATA, $env:LOCALAPPDATA -Force | Out-Null
$hudTest = 'res://tools/test_save_recovery_hud.gd'
& $exe --path $project --headless --script $hudTest -- seed 2>&1 |
    Tee-Object -FilePath (Join-Path $results 'hud-fixture.log')
if ($LASTEXITCODE -ne 0) { throw 'Could not prepare the HUD fixture.' }
$displayArgs = @('--headless')
if ($ForwardPlus) {
    $displayArgs = @('--rendering-method', 'forward_plus', '--audio-driver', 'Dummy', '--resolution', '1280x720')
}
& $exe --path $project @displayArgs --script $hudTest 2>&1 |
    Tee-Object -FilePath (Join-Path $results 'hud.log')
$hudExit = $LASTEXITCODE

"RESULT suite=$suiteExit archive=$archiveExit archive_original_unchanged=$survives hud=$hudExit logs=$results" |
    Tee-Object -FilePath (Join-Path $results 'summary.txt')
if ($suiteExit -ne 0 -or $archiveExit -ne 0 -or -not $survives -or $hudExit -ne 0) { exit 1 }
exit 0
