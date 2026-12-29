@echo off
setlocal
title PortGuard - Port Inspector and Process Manager
set "SELF_BAT=%~f0"

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [INFO] Requesting Administrator privileges...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath $env:SELF_BAT -Verb RunAs"
    if %errorlevel% neq 0 (
        echo [WARN] Running without Administrator rights (some process details may be hidden).
        powershell -NoProfile -ExecutionPolicy Bypass -Command "$raw = [System.IO.File]::ReadAllText($env:SELF_BAT, [System.Text.Encoding]::ASCII); $parts = [regex]::Split($raw, '(?m)^#__PS_START__\r?$'); if ($parts.Length -lt 2) { Write-Host '[ERROR] Marker not found.'; pause; exit 1 }; Invoke-Expression $parts[1]"
        exit /b
    )
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -Command "$raw = [System.IO.File]::ReadAllText($env:SELF_BAT, [System.Text.Encoding]::ASCII); $parts = [regex]::Split($raw, '(?m)^#__PS_START__\r?$'); if ($parts.Length -lt 2) { Write-Host '[ERROR] Marker not found.'; pause; exit 1 }; Invoke-Expression $parts[1]"
exit /b

#__PS_START__
$ErrorActionPreference = "SilentlyContinue"
$Host.UI.RawUI.WindowTitle = "PortGuard - Port Inspector and Process Manager"

function Pause-Return {
    Write-Host ""
    Write-Host "Press any key to return to menu..." -ForegroundColor DarkGray
    $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
}

function Show-Header {
    Clear-Host
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $badge = if ($isAdmin) { "[ADMIN]" } else { "[USER]" }
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host ("       PortGuard - Port Inspector & Process Manager  " + $badge) -ForegroundColor Green
    Write-Host "==================================================================" -ForegroundColor Green
    Write-Host ("  Time: " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss")) -ForegroundColor DarkGray
    Write-Host ""
}

function Get-PortRows {
    $procMap = @{}
    Get-Process | ForEach-Object { $procMap[$_.Id] = $_.ProcessName }
    $rows = @()

    $tcp = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue
    foreach ($c in $tcp) {
        $pName = if ($procMap.ContainsKey($c.OwningProcess)) { $procMap[$c.OwningProcess] } else { "unknown" }
        $rows += [pscustomobject]@{
            Protocol = "TCP"
            Port     = [int]$c.LocalPort
            Address  = $c.LocalAddress
            PID      = [int]$c.OwningProcess
            Process  = $pName
            State    = "LISTEN"
        }
    }

    $udp = Get-NetUDPEndpoint -ErrorAction SilentlyContinue
    foreach ($u in $udp) {
        $pName = if ($procMap.ContainsKey($u.OwningProcess)) { $procMap[$u.OwningProcess] } else { "unknown" }
        $rows += [pscustomobject]@{
            Protocol = "UDP"
            Port     = [int]$u.LocalPort
            Address  = $u.LocalAddress
            PID      = [int]$u.OwningProcess
            Process  = $pName
            State    = "OPEN"
        }
    }

    return ($rows | Sort-Object Port, Protocol, PID)
}

function Show-RowsTable {
    param([array]$Rows, [int]$Limit = 80)
    if (-not $Rows -or $Rows.Count -eq 0) {
        Write-Host "  No matching ports found." -ForegroundColor Yellow
        return
    }
    Write-Host ("  {0,-5} {1,-7} {2,-18} {3,-8} {4,-24} {5}" -f "PROTO", "PORT", "LOCAL ADDRESS", "PID", "PROCESS", "STATE") -ForegroundColor Yellow
    Write-Host ("  " + ("-" * 74)) -ForegroundColor DarkGray
    $shown = $Rows | Select-Object -First $Limit
    foreach ($r in $shown) {
        $pColor = if ($r.Protocol -eq "TCP") { "Cyan" } else { "DarkCyan" }
        $addr = if ($r.Address.Length -gt 17) { $r.Address.Substring(0, 17) } else { $r.Address }
        $proc = if ($r.Process.Length -gt 23) { $r.Process.Substring(0, 23) } else { $r.Process }
        Write-Host ("  {0,-5} " -f $r.Protocol) -NoNewline -ForegroundColor $pColor
        Write-Host ("{0,-7} " -f $r.Port) -NoNewline -ForegroundColor White
        Write-Host ("{0,-18} {1,-8} {2,-24} {3}" -f $addr, $r.PID, $proc, $r.State) -ForegroundColor Gray
    }
    if ($Rows.Count -gt $Limit) {
        Write-Host ""
        Write-Host ("  ... showing $Limit of $($Rows.Count) entries. Use search [2]/[3] to filter.") -ForegroundColor DarkGray
    }
}

function Stop-ProcessSafe {
    param([int]$TargetPid)
    if ($TargetPid -le 4) {
        Write-Host "[BLOCKED] Refusing to stop critical system PID $TargetPid." -ForegroundColor Red
        return
    }
    $proc = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    if (-not $proc) {
        Write-Host "[WARN] Process with PID $TargetPid no longer exists." -ForegroundColor Yellow
        return
    }
    Write-Host ("[*] Target: {0} (PID: {1})" -f $proc.ProcessName, $TargetPid) -ForegroundColor Yellow
    $ans = Read-Host "Terminate this process? (Y/N)"
    if ($ans -notin @("Y", "y")) {
        Write-Host "[CANCELLED] Process kept running." -ForegroundColor Gray
        return
    }
    try {
        Stop-Process -Id $TargetPid -Force -ErrorAction Stop
        Write-Host "[SUCCESS] Process $($proc.ProcessName) (PID $TargetPid) terminated." -ForegroundColor Green
    } catch {
        Write-Host "[ERROR] Failed to stop PID $TargetPid : $($_.Exception.Message)" -ForegroundColor Red
    }
}

function Action-ListAllPorts {
    Show-Header
    Write-Host "--- [1] ALL LISTENING TCP / UDP PORTS ---" -ForegroundColor White
    Write-Host ""
    $rows = Get-PortRows
    Show-RowsTable -Rows $rows -Limit 100
    Pause-Return
}

function Action-FindByPort {
    Show-Header
    Write-Host "--- [2] FIND PROCESS BY PORT ---" -ForegroundColor White
    Write-Host ""
    $p = (Read-Host "Enter port number (e.g. 3000, 8080, 5432)").Trim()
    if ($p -notmatch '^\d+$') {
        Write-Host "[WARN] Invalid port number." -ForegroundColor Red
        Pause-Return
        return
    }
    $portNum = [int]$p
    $matches = @(Get-PortRows | Where-Object { $_.Port -eq $portNum })
    Write-Host ""
    Show-RowsTable -Rows $matches
    if ($matches.Count -gt 0) {
        Write-Host ""
        $uniqPids = @($matches.PID | Select-Object -Unique)
        $ans = (Read-Host "Kill process on port $portNum? Enter PID or press Enter to skip").Trim()
        if ($ans -match '^\d+$') {
            Stop-ProcessSafe -TargetPid ([int]$ans)
        }
    }
    Pause-Return
}

function Action-FindByProcess {
    Show-Header
    Write-Host "--- [3] FIND PORTS BY PROCESS NAME ---" -ForegroundColor White
    Write-Host ""
    $q = (Read-Host "Enter process name keyword (e.g. node, python, nginx)").Trim()
    if (-not $q) {
        Write-Host "[WARN] Empty search query." -ForegroundColor Yellow
        Pause-Return
        return
    }
    $matches = @(Get-PortRows | Where-Object { $_.Process -like "*$q*" })
    Write-Host ""
    Show-RowsTable -Rows $matches
    Pause-Return
}

function Action-CommonDevPorts {
    Show-Header
    Write-Host "--- [4] COMMON DEV & SERVICE PORTS DASHBOARD ---" -ForegroundColor White
    Write-Host ""
    $common = @(
        @{ Port = 22;    Label = "SSH" }
        @{ Port = 80;    Label = "HTTP" }
        @{ Port = 443;   Label = "HTTPS" }
        @{ Port = 1433;  Label = "SQL Server" }
        @{ Port = 3000;  Label = "Node / React / Next.js" }
        @{ Port = 3001;  Label = "Dev Server Alt" }
        @{ Port = 3306;  Label = "MySQL / MariaDB" }
        @{ Port = 4200;  Label = "Angular" }
        @{ Port = 5000;  Label = "Flask / .NET" }
        @{ Port = 5173;  Label = "Vite" }
        @{ Port = 5432;  Label = "PostgreSQL" }
        @{ Port = 6379;  Label = "Redis" }
        @{ Port = 8000;  Label = "Django / FastAPI" }
        @{ Port = 8080;  Label = "HTTP Alt / Tomcat" }
        @{ Port = 8443;  Label = "HTTPS Alt" }
        @{ Port = 9000;  Label = "PHP-FPM / Sonar / MinIO" }
        @{ Port = 27017; Label = "MongoDB" }
    )
    $all = Get-PortRows | Where-Object { $_.Protocol -eq "TCP" }
    Write-Host ("  {0,-7} {1,-26} {2,-10} {3}" -f "PORT", "SERVICE", "STATUS", "USED BY") -ForegroundColor Yellow
    Write-Host ("  " + ("-" * 74)) -ForegroundColor DarkGray
    foreach ($item in $common) {
        $hit = $all | Where-Object { $_.Port -eq $item.Port } | Select-Object -First 1
        if ($hit) {
            Write-Host ("  {0,-7} {1,-26} " -f $item.Port, $item.Label) -NoNewline -ForegroundColor White
            Write-Host ("{0,-10} " -f "IN USE") -NoNewline -ForegroundColor Red
            Write-Host ("{0} (PID {1})" -f $hit.Process, $hit.PID) -ForegroundColor Cyan
        } else {
            Write-Host ("  {0,-7} {1,-26} " -f $item.Port, $item.Label) -NoNewline -ForegroundColor DarkGray
            Write-Host ("{0,-10} " -f "FREE") -NoNewline -ForegroundColor Green
            Write-Host "-" -ForegroundColor DarkGray
        }
    }
    Pause-Return
}

function Action-KillByPort {
    Show-Header
    Write-Host "--- [5] KILL PROCESS BY PORT NUMBER ---" -ForegroundColor Red
    Write-Host ""
    $p = (Read-Host "Enter TCP/UDP port number to free").Trim()
    if ($p -notmatch '^\d+$') {
        Write-Host "[WARN] Invalid port number." -ForegroundColor Red
        Pause-Return
        return
    }
    $portNum = [int]$p
    $matches = @(Get-PortRows | Where-Object { $_.Port -eq $portNum })
    if ($matches.Count -eq 0) {
        Write-Host "[OK] Port $portNum is already free." -ForegroundColor Green
        Pause-Return
        return
    }
    Show-RowsTable -Rows $matches
    Write-Host ""
    $pids = @($matches.PID | Select-Object -Unique)
    foreach ($id in $pids) {
        Stop-ProcessSafe -TargetPid $id
    }
    Pause-Return
}

function Action-KillByPid {
    Show-Header
    Write-Host "--- [6] KILL PROCESS BY PID ---" -ForegroundColor Red
    Write-Host ""
    $p = (Read-Host "Enter PID to terminate").Trim()
    if ($p -notmatch '^\d+$') {
        Write-Host "[WARN] Invalid PID." -ForegroundColor Red
        Pause-Return
        return
    }
    Stop-ProcessSafe -TargetPid ([int]$p)
    Pause-Return
}

function Action-CheckPortConflicts {
    Show-Header
    Write-Host "--- [7] CHECK PORT CONFLICTS & DUPLICATE BINDINGS ---" -ForegroundColor White
    Write-Host ""
    $rows = Get-PortRows | Where-Object { $_.Protocol -eq "TCP" }
    $grouped = $rows | Group-Object Port | Where-Object { ($_.Group.PID | Select-Object -Unique).Count -gt 1 }
    if (-not $grouped) {
        Write-Host "[OK] No TCP port conflicts (multiple PIDs sharing a port) detected." -ForegroundColor Green
    } else {
        Write-Host "[WARN] Multiple PIDs are listening on the same port:" -ForegroundColor Yellow
        foreach ($g in $grouped) {
            Write-Host ""
            Write-Host ("  Port " + $g.Name + ":") -ForegroundColor Red
            Show-RowsTable -Rows $g.Group
        }
    }
    Pause-Return
}

function Action-LiveWatch {
    Show-Header
    Write-Host "--- [8] LIVE PORT WATCH (Press ANY key to stop) ---" -ForegroundColor White
    Write-Host ""
    $filter = (Read-Host "Optional port filter (leave blank for all TCP LISTEN)").Trim()
    while (-not [Console]::KeyAvailable) {
        Clear-Host
        Write-Host "==================================================================" -ForegroundColor Green
        Write-Host "       PortGuard - LIVE PORT WATCH  (Press ANY key to stop)       " -ForegroundColor Green
        Write-Host "==================================================================" -ForegroundColor Green
        Write-Host ("  Updated: " + (Get-Date -Format "HH:mm:ss")) -ForegroundColor DarkGray
        Write-Host ""
        $rows = Get-PortRows | Where-Object { $_.Protocol -eq "TCP" }
        if ($filter -match '^\d+$') {
            $rows = @($rows | Where-Object { $_.Port -eq [int]$filter })
        }
        Show-RowsTable -Rows $rows -Limit 30
        Start-Sleep -Seconds 2
    }
    while ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true) }
}

function Action-CreateShortcut {
    Show-Header
    Write-Host "--- [9] CREATE DESKTOP SHORTCUT WITH PORTGUARD ICON ---" -ForegroundColor White
    Write-Host ""
    $scriptPath = $env:SELF_BAT
    $scriptDir = Split-Path -Parent $scriptPath
    $iconPath = Join-Path $scriptDir "assets\icon.ico"
    $shortcutPath = Join-Path ([Environment]::GetFolderPath("Desktop")) "PortGuard.lnk"

    $wsh = New-Object -ComObject WScript.Shell
    $sc = $wsh.CreateShortcut($shortcutPath)
    $sc.TargetPath = $scriptPath
    $sc.WorkingDirectory = $scriptDir
    $sc.Description = "PortGuard - Port Inspector and Process Manager"
    if (Test-Path $iconPath) { $sc.IconLocation = "$iconPath,0" }
    $sc.Save()

    $bytes = [System.IO.File]::ReadAllBytes($shortcutPath)
    $bytes[0x15] = $bytes[0x15] -bor 0x20
    [System.IO.File]::WriteAllBytes($shortcutPath, $bytes)

    Write-Host "[SUCCESS] Desktop shortcut created: $shortcutPath" -ForegroundColor Green
    Pause-Return
}

while ($true) {
    Show-Header
    Write-Host "  [1] List All Listening TCP / UDP Ports" -ForegroundColor Green
    Write-Host "  [2] Find Process by Port Number"
    Write-Host "  [3] Find Ports by Process Name"
    Write-Host "  [4] Common Dev & Service Ports Dashboard" -ForegroundColor Cyan
    Write-Host "  [5] Kill Process by Port Number" -ForegroundColor Yellow
    Write-Host "  [6] Kill Process by PID"
    Write-Host "  [7] Check Port Conflicts (Duplicate Bindings)"
    Write-Host "  [8] Live Port Watch"
    Write-Host "  [9] Create Desktop Shortcut with PortGuard Icon"
    Write-Host "  [0] Exit" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "==================================================================" -ForegroundColor Green
    $choice = (Read-Host "Select an option (0-9)").Trim()

    switch ($choice) {
        "1" { Action-ListAllPorts }
        "2" { Action-FindByPort }
        "3" { Action-FindByProcess }
        "4" { Action-CommonDevPorts }
        "5" { Action-KillByPort }
        "6" { Action-KillByPid }
        "7" { Action-CheckPortConflicts }
        "8" { Action-LiveWatch }
        "9" { Action-CreateShortcut }
        "0" { Write-Host "Bye." -ForegroundColor Gray; exit 0 }
        default { Write-Host "[WARN] Invalid selection: '$choice'" -ForegroundColor Red; Start-Sleep -Seconds 1 }
    }
}
