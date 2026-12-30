param([ValidateSet('check','test','package','deploy','diagnostics')] [string]$Action='test')
$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot)
$python=$env:SF6_PYTHON
if (!$python) {
    $python="$HOME\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe"
    if (!(Test-Path -LiteralPath $python)) { $python='python' }
}
& $python tools/build.py $Action
exit $LASTEXITCODE
