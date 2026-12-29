<div align="center">
  <img src="assets/logo.png" alt="PortGuard Logo" width="128" height="128" />
  <h1>PortGuard</h1>
  <p><strong>All-in-One Windows &amp; Linux Port Inspector, Conflict Detector &amp; Process Manager</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Platform-Windows%2010%2F11%20%7C%20Linux-10B981?style=flat-square" alt="Windows and Linux" />
    <img src="https://img.shields.io/badge/Shell-Batch%20%2B%20PowerShell%20%7C%20Bash-5391FE?style=flat-square" alt="Batch + PowerShell | Bash" />
    <img src="https://img.shields.io/badge/Zero%20Dependencies-Single%20File-22C55E?style=flat-square" alt="Zero Dependencies" />
    <img src="https://github.com/AliMalekian/portguard-tool/actions/workflows/validate.yml/badge.svg" alt="CI Status" />

    <img src="https://img.shields.io/badge/License-MIT-F59E0B?style=flat-square" alt="MIT License" />
  </p>
</div>

---

## Why PortGuard?

Tired of hitting `EADDRINUSE` or wondering which background app is hogging port `3000`, `8080`, or `5432`?

**PortGuard** is a **single-file, zero-dependency** terminal utility for both **Windows** and **Linux** that lets you inspect listening ports, spot conflicts, view a common developer-port dashboard, watch ports live, and safely terminate stubborn processes in seconds.

---

## Features

| Option | Feature | Description |
| :---: | :--- | :--- |
| **`1`** | **List All Listening Ports** | Shows active TCP/UDP sockets with local address, PID, process name, and state. |
| **`2`** | **Find Process by Port** | Look up what owns any port and optionally terminate it right away. |
| **`3`** | **Find Ports by Process** | Search all ports opened by a process keyword (e.g., `node`, `python`, `nginx`). |
| **`4`** | **Common Dev Ports Dashboard** | At-a-glance `FREE` / `IN USE` status for `22`, `80`, `443`, `1433`, `3000`, `3001`, `3306`, `4200`, `5000`, `5173`, `5432`, `6379`, `8000`, `8080`, `8443`, `9000`, `27017`. |
| **`5`** | **Kill Process by Port** | Safely frees a port with explicit `Y/N` confirmation (blocks critical system PIDs). |
| **`6`** | **Kill Process by PID** | Stop a specific PID with confirmation. |
| **`7`** | **Check Port Conflicts** | Detects multiple PIDs bound to the same TCP port. |
| **`8`** | **Live Port Watch** | Auto-refreshing port monitor (optionally filtered to a single port). |
| **`9`** | **Create Desktop Shortcut** | Creates a Desktop launcher using the custom **PortGuard** icon. |

---

## Getting Started

```bash
git clone https://github.com/AliMalekian/portguard-tool.git
cd portguard-tool
```

### Windows
Double-click **`PortGuard.bat`** (auto-requests Administrator privileges to reveal all process names).

### Linux
```bash
chmod +x portguard.sh
sudo ./portguard.sh
```
*(Works without `sudo`, too; `sudo` reveals PIDs and process names for other users.)*

---

## Structure

```text
portguard-tool/
├── PortGuard.bat       # Windows: Single-file Batch + embedded PowerShell
├── portguard.sh        # Linux: Single-file Bash script (ss / lsof / netstat)
├── assets/
│   ├── logo.png        # High-resolution icon artwork
│   └── icon.ico        # Multi-size Windows icon
├── LICENSE             # MIT License
└── README.md           # Documentation
```

---

## License

Released under the [MIT License](LICENSE).

---

## More Zero-Dependency Tools

| Tool | Description |
| :--- | :--- |
| **[NetFix](https://github.com/AliMalekian/netfix-tool)** | Network repair, proxy/DNS reset, captive portal helper & live speed monitor |
| **[PortGuard](https://github.com/AliMalekian/portguard-tool)** | Port inspector, conflict detector, dev-port dashboard & process manager |
| **[DiskRescue](https://github.com/AliMalekian/diskrescue-tool)** | Storage analyzer, large-file finder & safe temp/dev cache cleaner |
| **[PCInspect](https://github.com/AliMalekian/pcinspect-tool)** | Used PC hardware health checker, battery report & CPU/RAM/Disk benchmark |
| **[SpeedTune](https://github.com/AliMalekian/speedtune-tool)** | Low-resource performance tuner, Hibernate/Sleep & startup app manager |
