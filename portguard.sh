#!/usr/bin/env bash
# PortGuard - All-in-One Linux Port Inspector and Process Manager
# Single-file, pure ASCII, zero external dependencies.

set -u

SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "$SCRIPT_PATH")"

if [ -t 1 ]; then
    C_RESET="\033[0m"
    C_GREEN="\033[0;32m"
    C_CYAN="\033[0;36m"
    C_YELLOW="\033[0;33m"
    C_RED="\033[0;31m"
    C_WHITE="\033[1;37m"
    C_GRAY="\033[0;90m"
else
    C_RESET=""; C_GREEN=""; C_CYAN=""; C_YELLOW=""; C_RED=""; C_WHITE=""; C_GRAY=""
fi

has_cmd() { command -v "$1" >/dev/null 2>&1; }

ORIG_USER="${SUDO_USER:-$(id -un)}"
ORIG_HOME="$(eval echo "~$ORIG_USER" 2>/dev/null || echo "$HOME")"

pause_return() {
    printf "\n${C_GRAY}Press Enter to return to menu...${C_RESET}"
    read -r _
}

show_header() {
    clear 2>/dev/null || true
    local badge="[USER]"
    [ "${EUID:-$(id -u)}" -eq 0 ] && badge="[ROOT]"
    printf "${C_GREEN}==================================================================${C_RESET}\n"
    printf "${C_GREEN}       PortGuard - Port Inspector & Process Manager  %-7s      ${C_RESET}\n" "$badge"
    printf "${C_GREEN}==================================================================${C_RESET}\n"
    printf "${C_GRAY}  Time: %s${C_RESET}\n\n" "$(date '+%Y-%m-%d %H:%M:%S')"
}

# Outputs normalized rows: PROTO|PORT|ADDR|PID|PROCESS|STATE
get_port_rows() {
    if has_cmd ss; then
        ss -tulnp 2>/dev/null | awk '
        NR>1 {
            proto = toupper($1)
            state = $2
            local_addr = $5
            proc_col = $7
            if (proto !~ /^(TCP|UDP)/) next
            n = split(local_addr, a, ":")
            port = a[n]
            sub(/%.*$/, "", port)
            if (port !~ /^[0-9]+$/) next
            addr = local_addr
            sub(/:[^:]+$/, "", addr)
            pid = "-"
            pname = "unknown"
            if (match(proc_col, /pid=[0-9]+/)) {
                pid = substr(proc_col, RSTART+4, RLENGTH-4)
            }
            if (match(proc_col, /\("[^"]+"/)) {
                pname = substr(proc_col, RSTART+2, RLENGTH-3)
            }
            printf "%s|%s|%s|%s|%s|%s\n", proto, port, addr, pid, pname, state
        }' | sort -t'|' -k2,2n -k1,1
    elif has_cmd lsof; then
        lsof -i -P -n 2>/dev/null | awk '
        NR>1 && ($8=="TCP" || $8=="UDP") {
            proto=$8; pname=$1; pid=$2; name=$9; state=$10
            gsub(/[()]/, "", state)
            if (state=="") state="OPEN"
            n=split(name, a, ":"); port=a[n]
            if (port !~ /^[0-9]+$/) next
            addr=name; sub(/:[^:]+$/, "", addr)
            printf "%s|%s|%s|%s|%s|%s\n", proto, port, addr, pid, pname, state
        }' | sort -t'|' -k2,2n -k1,1
    elif has_cmd netstat; then
        netstat -tulnp 2>/dev/null | awk '
        NR>2 && ($1 ~ /^tcp/ || $1 ~ /^udp/) {
            proto=toupper(substr($1,1,3))
            local_addr=$4
            state=($1 ~ /^tcp/) ? $6 : "OPEN"
            pp=($1 ~ /^tcp/) ? $7 : $6
            n=split(local_addr, a, ":"); port=a[n]
            if (port !~ /^[0-9]+$/) next
            addr=local_addr; sub(/:[^:]+$/, "", addr)
            split(pp, p, "/")
            pid=(p[1] ~ /^[0-9]+$/) ? p[1] : "-"
            pname=(p[2] != "") ? p[2] : "unknown"
            printf "%s|%s|%s|%s|%s|%s\n", proto, port, addr, pid, pname, state
        }' | sort -t'|' -k2,2n -k1,1
    fi
}

print_table() {
    local input="$1"
    local limit="${2:-80}"
    if [ -z "$input" ]; then
        printf "  ${C_YELLOW}No matching ports found.${C_RESET}\n"
        return
    fi
    printf "  ${C_YELLOW}%-5s %-7s %-20s %-8s %-20s %s${C_RESET}\n" "PROTO" "PORT" "LOCAL ADDRESS" "PID" "PROCESS" "STATE"
    printf "  ${C_GRAY}--------------------------------------------------------------------------${C_RESET}\n"
    local count=0
    while IFS='|' read -r proto port addr pid pname state; do
        [ -z "$proto" ] && continue
        count=$((count + 1))
        if [ "$count" -le "$limit" ]; then
            printf "  ${C_CYAN}%-5s${C_RESET} ${C_WHITE}%-7s${C_RESET} %-20.20s %-8s %-20.20s %s\n" \
                "$proto" "$port" "$addr" "$pid" "$pname" "$state"
        fi
    done <<< "$input"
    if [ "$count" -gt "$limit" ]; then
        printf "\n  ${C_GRAY}... showing %d of %d entries. Use search [2]/[3] to filter.${C_RESET}\n" "$limit" "$count"
    fi
}

kill_pid_safe() {
    local target="$1"
    if [[ ! "$target" =~ ^[0-9]+$ ]] || [ "$target" -le 1 ]; then
        printf "${C_RED}[BLOCKED] Invalid or critical system PID: %s${C_RESET}\n" "$target"
        return
    fi
    if ! kill -0 "$target" 2>/dev/null; then
        printf "${C_YELLOW}[WARN] Process PID %s not accessible or already exited.${C_RESET}\n" "$target"
        return
    fi
    local pname
    pname="$(ps -p "$target" -o comm= 2>/dev/null || echo 'unknown')"
    printf "${C_YELLOW}[*] Target: %s (PID %s)${C_RESET}\n" "$pname" "$target"
    printf "Terminate this process? (Y/N): "
    read -r ans
    if [[ ! "$ans" =~ ^[Yy]$ ]]; then
        printf "${C_GRAY}[CANCELLED] Process kept running.${C_RESET}\n"
        return
    fi
    if kill "$target" 2>/dev/null; then
        sleep 1
        if kill -0 "$target" 2>/dev/null; then
            kill -9 "$target" 2>/dev/null || true
        fi
        printf "${C_GREEN}[SUCCESS] Process %s (PID %s) terminated.${C_RESET}\n" "$pname" "$target"
    else
        printf "${C_RED}[ERROR] Permission denied. Try running with sudo.${C_RESET}\n"
    fi
}

action_list_all() {
    show_header
    printf "${C_WHITE}--- [1] ALL LISTENING TCP / UDP PORTS ---${C_RESET}\n\n"
    print_table "$(get_port_rows)" 100
    pause_return
}

action_find_by_port() {
    show_header
    printf "${C_WHITE}--- [2] FIND PROCESS BY PORT ---${C_RESET}\n\n"
    printf "Enter port number (e.g. 3000, 8080, 5432): "
    read -r p
    if [[ ! "$p" =~ ^[0-9]+$ ]]; then
        printf "${C_RED}[WARN] Invalid port number.${C_RESET}\n"
        pause_return
        return
    fi
    local matches
    matches="$(get_port_rows | awk -F'|' -v p="$p" '$2==p')"
    printf "\n"
    print_table "$matches" 50
    if [ -n "$matches" ]; then
        printf "\nEnter PID to kill, or press Enter to skip: "
        read -r kpid
        [ -n "$kpid" ] && kill_pid_safe "$kpid"
    fi
    pause_return
}

action_find_by_process() {
    show_header
    printf "${C_WHITE}--- [3] FIND PORTS BY PROCESS NAME ---${C_RESET}\n\n"
    printf "Enter process keyword (e.g. node, python, nginx): "
    read -r q
    [ -z "$q" ] && { pause_return; return; }
    local matches
    matches="$(get_port_rows | grep -i -- "$q" || true)"
    printf "\n"
    print_table "$matches" 60
    pause_return
}

action_common_dev_ports() {
    show_header
    printf "${C_WHITE}--- [4] COMMON DEV & SERVICE PORTS DASHBOARD ---${C_RESET}\n\n"
    local rows
    rows="$(get_port_rows)"
    local common=(
        "22|SSH"
        "80|HTTP"
        "443|HTTPS"
        "1433|SQL Server"
        "3000|Node / React / Next.js"
        "3001|Dev Server Alt"
        "3306|MySQL / MariaDB"
        "4200|Angular"
        "5000|Flask / .NET"
        "5173|Vite"
        "5432|PostgreSQL"
        "6379|Redis"
        "8000|Django / FastAPI"
        "8080|HTTP Alt / Tomcat"
        "8443|HTTPS Alt"
        "9000|PHP-FPM / MinIO"
        "27017|MongoDB"
    )
    printf "  ${C_YELLOW}%-7s %-26s %-10s %s${C_RESET}\n" "PORT" "SERVICE" "STATUS" "USED BY"
    printf "  ${C_GRAY}--------------------------------------------------------------------------${C_RESET}\n"
    for entry in "${common[@]}"; do
        local port="${entry%%|*}"
        local label="${entry#*|}"
        local hit
        hit="$(printf '%s\n' "$rows" | awk -F'|' -v p="$port" '$2==p {print $5 " (PID " $4 ")"; exit}')"
        if [ -n "$hit" ]; then
            printf "  ${C_WHITE}%-7s${C_RESET} %-26s ${C_RED}%-10s${C_RESET} ${C_CYAN}%s${C_RESET}\n" "$port" "$label" "IN USE" "$hit"
        else
            printf "  ${C_GRAY}%-7s %-26s${C_RESET} ${C_GREEN}%-10s${C_RESET} ${C_GRAY}-${C_RESET}\n" "$port" "$label" "FREE"
        fi
    done
    pause_return
}

action_kill_by_port() {
    show_header
    printf "${C_RED}--- [5] KILL PROCESS BY PORT NUMBER ---${C_RESET}\n\n"
    printf "Enter port number to free: "
    read -r p
    if [[ ! "$p" =~ ^[0-9]+$ ]]; then
        printf "${C_RED}[WARN] Invalid port number.${C_RESET}\n"
        pause_return
        return
    fi
    local matches
    matches="$(get_port_rows | awk -F'|' -v p="$p" '$2==p')"
    if [ -z "$matches" ]; then
        printf "${C_GREEN}[OK] Port %s is already free.${C_RESET}\n" "$p"
        pause_return
        return
    fi
    print_table "$matches" 40
    printf "\n"
    local pids
    pids="$(printf '%s\n' "$matches" | awk -F'|' '$4 ~ /^[0-9]+$/ {print $4}' | sort -u)"
    if [ -z "$pids" ]; then
        printf "${C_YELLOW}[WARN] PID hidden. Re-run with: sudo bash portguard.sh${C_RESET}\n"
    else
        for id in $pids; do
            kill_pid_safe "$id"
        done
    fi
    pause_return
}

action_kill_by_pid() {
    show_header
    printf "${C_RED}--- [6] KILL PROCESS BY PID ---${C_RESET}\n\n"
    printf "Enter PID to terminate: "
    read -r pid
    kill_pid_safe "$pid"
    pause_return
}

action_check_conflicts() {
    show_header
    printf "${C_WHITE}--- [7] CHECK PORT CONFLICTS ---${C_RESET}\n\n"
    local conflicts
    conflicts="$(get_port_rows | awk -F'|' '$1 ~ /^TCP/ && $4 ~ /^[0-9]+$/ {
        key=$2; if (seen[key]=="") { seen[key]=$4 } else if (seen[key] != $4) { dup[key]=1 }
    } END { for (k in dup) print k }' | sort -n)"
    if [ -z "$conflicts" ]; then
        printf "${C_GREEN}[OK] No TCP port conflicts (multiple PIDs sharing a port) detected.${C_RESET}\n"
    else
        printf "${C_YELLOW}[WARN] Multiple PIDs are listening on these ports:${C_RESET}\n"
        for p in $conflicts; do
            printf "\n  ${C_RED}Port %s:${C_RESET}\n" "$p"
            print_table "$(get_port_rows | awk -F'|' -v p="$p" '$2==p')" 20
        done
    fi
    pause_return
}

action_live_watch() {
    show_header
    printf "${C_WHITE}--- [8] LIVE PORT WATCH ---${C_RESET}\n\n"
    printf "Optional port filter (leave blank for all): "
    read -r filter
    while true; do
        clear 2>/dev/null || true
        printf "${C_GREEN}==================================================================${C_RESET}\n"
        printf "${C_GREEN}       PortGuard - LIVE PORT WATCH  (Press ANY key to stop)       ${C_RESET}\n"
        printf "${C_GREEN}==================================================================${C_RESET}\n"
        printf "${C_GRAY}  Updated: %s${C_RESET}\n\n" "$(date '+%H:%M:%S')"
        local rows
        rows="$(get_port_rows)"
        if [[ "$filter" =~ ^[0-9]+$ ]]; then
            rows="$(printf '%s\n' "$rows" | awk -F'|' -v p="$filter" '$2==p')"
        fi
        print_table "$rows" 30
        if read -r -t 2 -n 1 -s _; then
            break
        fi
    done
}

action_create_shortcut() {
    show_header
    printf "${C_WHITE}--- [9] CREATE DESKTOP SHORTCUT ---${C_RESET}\n\n"
    local app_dir="$ORIG_HOME/.local/share/applications"
    local desktop_file="$app_dir/portguard.desktop"
    mkdir -p "$app_dir"
    cat > "$desktop_file" <<EOF
[Desktop Entry]
Type=Application
Name=PortGuard
Comment=Port Inspector and Process Manager
Exec=sudo bash "$SCRIPT_PATH"
Icon=$SCRIPT_DIR/assets/logo.png
Terminal=true
Categories=System;Development;Network;
EOF
    chmod +x "$desktop_file"
    chown "$ORIG_USER":"$ORIG_USER" "$desktop_file" 2>/dev/null || true
    printf "${C_GREEN}[SUCCESS] Launcher created: %s${C_RESET}\n" "$desktop_file"
    if [ -d "$ORIG_HOME/Desktop" ]; then
        cp -f "$desktop_file" "$ORIG_HOME/Desktop/portguard.desktop"
        chmod +x "$ORIG_HOME/Desktop/portguard.desktop"
        chown "$ORIG_USER":"$ORIG_USER" "$ORIG_HOME/Desktop/portguard.desktop" 2>/dev/null || true
        printf "${C_GREEN}[SUCCESS] Desktop shortcut created: %s/Desktop/portguard.desktop${C_RESET}\n" "$ORIG_HOME"
    fi
    pause_return
}

while true; do
    show_header
    printf "  ${C_GREEN}[1]${C_RESET} List All Listening TCP / UDP Ports\n"
    printf "  [2] Find Process by Port Number\n"
    printf "  [3] Find Ports by Process Name\n"
    printf "  ${C_CYAN}[4]${C_RESET} Common Dev & Service Ports Dashboard\n"
    printf "  ${C_YELLOW}[5]${C_RESET} Kill Process by Port Number\n"
    printf "  [6] Kill Process by PID\n"
    printf "  [7] Check Port Conflicts (Duplicate Bindings)\n"
    printf "  [8] Live Port Watch\n"
    printf "  [9] Create Desktop Shortcut with PortGuard Icon\n"
    printf "  ${C_GRAY}[0] Exit${C_RESET}\n\n"
    printf "${C_GREEN}==================================================================${C_RESET}\n"
    printf "Select an option (0-9): "
    read -r choice
    case "$choice" in
        1) action_list_all ;;
        2) action_find_by_port ;;
        3) action_find_by_process ;;
        4) action_common_dev_ports ;;
        5) action_kill_by_port ;;
        6) action_kill_by_pid ;;
        7) action_check_conflicts ;;
        8) action_live_watch ;;
        9) action_create_shortcut ;;
        0) printf "${C_GRAY}Bye.${C_RESET}\n"; exit 0 ;;
        *) printf "${C_RED}[WARN] Invalid selection: '%s'${C_RESET}\n" "$choice"; sleep 1 ;;
    esac
done
