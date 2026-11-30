param(
    [Parameter(Mandatory)][string]$GodotConsole,
    [Parameter(Mandatory)][string]$ProjectPath,
    [Parameter(Mandatory)][string]$TestRoot,
    [ValidateSet('autosave', 'manual', 'refusal-retry', 'recovery', 'isolated-autosave', 'legacy', 'previous', 'ordinary-exit', 'victory-recovery')][string[]]$Case =
        @('autosave', 'manual', 'refusal-retry', 'recovery', 'isolated-autosave', 'legacy', 'previous', 'ordinary-exit', 'victory-recovery'),
    [switch]$ForwardPlus
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath $ProjectPath).ProviderPath
if ((Test-Path -LiteralPath (Join-Path $project '.git')) -or
    -not (Test-Path -LiteralPath (Join-Path $project 'project.godot') -PathType Leaf)) {
    throw 'Use a disposable project copy without Git metadata.'
}
$exe = (Resolve-Path -LiteralPath $GodotConsole).ProviderPath
$test = 'res://tools/test_field_defeat_save_load.gd'
$displayArgs = @('--headless')
if ($ForwardPlus) {
    $displayArgs = @('--rendering-method', 'forward_plus', '--audio-driver', 'Dummy', '--resolution', '1280x720')
}
$failed = $false
$refused = $false
foreach ($scenario in $Case) {
    $run = Join-Path ([IO.Path]::GetFullPath($TestRoot)) ($scenario + '_' + [Guid]::NewGuid().ToString('N'))
    $env:EMBER_FIELD_DEFEAT_TEST_ROOT = $run
    $env:APPDATA = Join-Path $run 'appdata'
    $env:LOCALAPPDATA = Join-Path $run 'localappdata'
    New-Item -ItemType Directory -Path $env:APPDATA, $env:LOCALAPPDATA -Force | Out-Null
    if ($scenario -in @('recovery', 'victory-recovery')) {
        & $exe --path $project --headless --script $test -- seed-recovery 2>&1 |
            Tee-Object -FilePath (Join-Path $run 'seed.log')
        if ($LASTEXITCODE -ne 0) { throw 'Could not seed the recovery fixture.' }
    }
    & $exe --path $project @displayArgs --script $test -- $scenario 2>&1 |
        Tee-Object -FilePath (Join-Path $run 'run.log')
    $exitCode = $LASTEXITCODE
    "$scenario exit=$exitCode log=$run"
    $failed = $failed -or $exitCode -ne 0
    $refused = $refused -or $exitCode -eq 2
}
if ($refused) { exit 2 }
if ($failed) { exit 1 }
exit 0
