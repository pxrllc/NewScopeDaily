# Registers (or replaces) the Windows scheduled task that runs
# ensure-daily-update.ps1 at 09:50 and 11:30 local time (JST) every day.
# Runs only while the user is logged on (no stored password). If the PC was
# asleep/off at those times, StartWhenAvailable runs it as soon as possible.
#
# Usage:   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\register-daily-task.ps1
# Remove:  Unregister-ScheduledTask -TaskName 'NewsScopeDaily ensure update' -Confirm:$false
# Keep this file ASCII-only (Windows PowerShell 5.1).

$ErrorActionPreference = 'Stop'
$TaskName = 'NewsScopeDaily ensure update'
$script   = Join-Path $PSScriptRoot 'ensure-daily-update.ps1'

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`"" `
    -WorkingDirectory (Split-Path -Parent $PSScriptRoot)

$triggers = @(
    (New-ScheduledTaskTrigger -Daily -At '09:50'),
    (New-ScheduledTaskTrigger -Daily -At '11:30')
)

$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 10) `
    -MultipleInstances IgnoreNew

$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $triggers `
    -Settings $settings -Principal $principal `
    -Description 'Starts the NewScopeDaily GitHub workflow if today''s news is not published yet.' `
    -Force | Out-Null

Get-ScheduledTask -TaskName $TaskName | Get-ScheduledTaskInfo |
    Select-Object TaskName, NextRunTime | Format-List
