# autostart.ps1 - register / unregister FBNeo_LS to start when you sign in to Windows.
# It registers a task "FBNeo_LS" in Task Scheduler (no need to run as administrator).
# A task is used, not a Startup folder shortcut as up to 1.0.1, because a program that replaces
# the Explorer shell may not run the Startup folder.
#   autostart.ps1 -Enable    register
#   autostart.ps1 -Disable   unregister
param(
    [switch]$Enable,
    [switch]$Disable,
    [string]$StartupDir = [Environment]::GetFolderPath('Startup'),  # can be changed for testing
    [string]$TaskName = 'FBNeo_LS'                                  # can be changed for testing
)

$lnkPath = Join-Path $StartupDir 'FBNeo_LS.lnk'   # the shortcut made by 1.0.x
$ps1Path = Join-Path $PSScriptRoot 'FBNeo_LS.ps1'

if ($Enable -eq $Disable) {
    Write-Host "Use -Enable or -Disable."
    exit 2
}

# Removes the 1.0.x Startup shortcut. $true = removed, $false = there was none, $null = could not remove.
function Remove-OldShortcut {
    if (-not (Test-Path -LiteralPath $lnkPath)) { return $false }
    try { Remove-Item -LiteralPath $lnkPath -Force -ErrorAction Stop }
    catch {
        Write-Host "Could not remove the old Startup shortcut: $($_.Exception.Message)"
        Write-Host "  shortcut: $lnkPath"
        return $null
    }
    return $true
}

if ($Enable) {
    if (-not (Test-Path -LiteralPath $ps1Path)) {
        Write-Host "FBNeo_LS.ps1 not found: $ps1Path"
        exit 1
    }
    try {
        # conhost.exe is used so that the window can be hidden even when Windows Terminal is the default terminal.
        $psExe  = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $user   = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $action = New-ScheduledTaskAction -Execute (Join-Path $env:SystemRoot 'System32\conhost.exe') `
            -Argument "`"$psExe`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ps1Path`"" `
            -WorkingDirectory $PSScriptRoot
        $trigger   = New-ScheduledTaskTrigger -AtLogOn -User $user
        $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
        # The defaults would stop the task after 3 days, not run it on battery, and run it below normal priority.
        $settings  = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries `
            -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -Priority 4
        [void](Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal `
            -Settings $settings -Description 'FBNeo_LS (Lossless Scaling for Fightcade FBNeo)' -Force -ErrorAction Stop)
    } catch {
        Write-Host "Could not register the task: $($_.Exception.Message)"
        if (Test-Path -LiteralPath $lnkPath) { Write-Host "The old Startup shortcut was left as it is: $lnkPath" }
        exit 1
    }
    Write-Host "Registered. FBNeo_LS will start when you sign in to Windows."
    Write-Host "  task:   $TaskName (Task Scheduler)"
    Write-Host "  script: $ps1Path"
    if (Remove-OldShortcut) { Write-Host "Removed the Startup shortcut used by older versions." }
    Write-Host "If you move the FBNeo_LS folder, run enable_autostart.bat again."
    Write-Host "To start it now without signing out, run start_FBNeo_LS_hidden.bat."
    exit 0
}

if ($Disable) {
    $found  = $false
    $failed = $false
    try {
        [void](Get-ScheduledTask -TaskName $TaskName -TaskPath '\' -ErrorAction Stop)
        $found = $true
        Unregister-ScheduledTask -TaskName $TaskName -TaskPath '\' -Confirm:$false -ErrorAction Stop
    } catch {
        # "not found" means there is no task. Any other error means it may still be registered.
        if ($_.FullyQualifiedErrorId -notlike 'CmdletizationQuery_NotFound*') {
            Write-Host "Could not remove the task: $($_.Exception.Message)"
            $failed = $true
        }
    }
    $removed = Remove-OldShortcut
    if ($null -eq $removed) { $failed = $true } elseif ($removed) { $found = $true }
    if ($failed) { exit 1 }
    if ($found) { Write-Host "Unregistered. FBNeo_LS will no longer start when you sign in." }
    else { Write-Host "Not registered (no task or Startup shortcut found)." }
    Write-Host "If FBNeo_LS is running now, it keeps running. Use stop_FBNeo_LS.bat to stop it."
    exit 0
}
