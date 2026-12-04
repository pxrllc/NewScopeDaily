# Local backup trigger for the Daily News Update workflow.
#
# GitHub's scheduled runs are best-effort and stopped firing entirely for days
# in 2026-12. Windows Task Scheduler runs this script on the maintainer's PC
# (see scripts/register-daily-task.ps1). It checks whether today's (JST) date
# is already published and, only if not, starts the workflow via
# workflow_dispatch. The workflow's concurrency group + skip-if-exists step make
# an overlap with a GitHub scheduled run harmless.
#
# Log: logs/local-trigger.log (gitignored via *.log)
# Test without starting anything:  .\scripts\ensure-daily-update.ps1 -DryRun
# Keep this file ASCII-only: Windows PowerShell 5.1 misreads BOM-less UTF-8.

param(
    [switch]$DryRun,
    [string]$Date  # override the JST date to check (yyyy-MM-dd), for testing
)

$ErrorActionPreference = 'Stop'
$Repo     = 'pxrllc/NewScopeDaily'
$Workflow = 'daily-update.yml'
$DatesUrl = 'https://pxrllc.github.io/NewScopeDaily/data/daily/available-dates.json'
$Gh       = 'C:\Program Files\GitHub CLI\gh.exe'

$root = Split-Path -Parent $PSScriptRoot
$log  = Join-Path $root 'logs\local-trigger.log'

function Write-TriggerLog([string]$msg) {
    $line = '{0} {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Write-Output $line
    Add-Content -Path $log -Value $line -Encoding UTF8
}

try {
    if (-not $Date) { $Date = (Get-Date).ToUniversalTime().AddHours(9).ToString('yyyy-MM-dd') }
    $prefix = if ($DryRun) { "[dry-run] $Date" } else { $Date }

    # Query string avoids the Pages CDN cache (max-age=600).
    $dates = Invoke-RestMethod -Uri "$DatesUrl`?t=$([DateTime]::UtcNow.Ticks)" -TimeoutSec 30
    if ($dates -contains $Date) {
        Write-TriggerLog "$prefix already published; nothing to do"
        exit 0
    }

    # A GitHub scheduled or earlier manual run may already be underway.
    $runs = & $Gh run list --repo $Repo --workflow $Workflow --limit 5 --json status | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw "gh run list failed (exit $LASTEXITCODE)" }
    $active = @($runs | Where-Object { $_.status -ne 'completed' })
    if ($active.Count -gt 0) {
        Write-TriggerLog "$prefix not published yet, but a run is already $($active[0].status); not starting another"
        exit 0
    }

    if ($DryRun) {
        Write-TriggerLog "$prefix not published; would start $Workflow"
        exit 0
    }

    & $Gh workflow run $Workflow --repo $Repo
    if ($LASTEXITCODE -ne 0) { throw "gh workflow run failed (exit $LASTEXITCODE)" }
    Write-TriggerLog "$prefix not published; started $Workflow"
}
catch {
    Write-TriggerLog "ERROR: $($_.Exception.Message)"
    exit 1
}
