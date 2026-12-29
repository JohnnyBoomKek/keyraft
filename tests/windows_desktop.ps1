# Use a disposable GitHub-hosted Windows VM. No desktop automation on self-hosted systems.
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {
    throw "This trial requires a GitHub-hosted Windows runner."
}
Write-Host "Runner session $((Get-Process -Id $PID).SessionId) on $([Environment]::OSVersion.Version)"
$report = Join-Path $PWD "desktop-result.log"
if (Test-Path $report) { throw "A stale desktop result exists." }
$python = (Get-Command python.exe).Source
if ($python -match '\s' -or $PWD.Path -match '\s') { throw "Expected conventional runner paths." }
$test = Join-Path $PWD "tests\windows_desktop.py"
& runas.exe /showtrustlevels
& runas.exe /trustlevel:0x20000 "$python $test"
if ($LASTEXITCODE -ne 0) { throw "Windows could not start the basic-user process." }
for ($i = 0; $i -lt 45; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $report) {
        $lines = @(Get-Content $report)
        if ($lines -contains "PASS" -or $lines -contains "FAIL") { break }
    }
}
if (!(Test-Path $report)) { throw "No desktop result." }
Get-Content $report
if ((Get-Content $report -Tail 1) -ne "PASS") { throw "Unverified input delivery." }
