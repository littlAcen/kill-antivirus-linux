#!/bin/bash
# kill_antivirus.sh – Terminate common antivirus processes and services on Linux
# Must be run as root.

set -euo pipefail  # strict error handling

# ----------------------------------------------------------------------
# Helper: check for root privileges
if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root. Use sudo." >&2
    exit 1
fi

# ----------------------------------------------------------------------
# Configuration
# List of known antivirus service names (systemd, init.d, etc.)
SERVICES=(
    "clamav-daemon"      # ClamAV
    "clamav-freshclam"
    "freshclam"
    "sav-protect"        # Sophos
    "sav-rms"
    "mfetpd"             # McAfee
    "mfetpd-control"
    "esets"              # ESET
    "eset-daemon"
    "kaspersky"          # Kaspersky Endpoint Security
    "kesl"               # Kaspersky Endpoint Security for Linux
    "bitdefender"        # Bitdefender
    "bdscan"
    "comodo"             # Comodo
    "cavnet"
    "avgd"               # AVG
    "avgfws"
    "avast"              # Avast
    "avast-fss"
    "falcon-sensor"      # CrowdStrike Falcon
    "sentinelagent"      # SentinelOne
)

# Process names (as shown in `ps`) – without the full path
PROCESS_NAMES=(
    "clamd"
    "freshclam"
    "savscan"
    "savprot"
    "mfetpd"
    "esets_daemon"
    "kesl"
    "bitdefender"
    "bdscan"
    "cmdagent"
    "avgd"
    "avast"
    "falcon-sensor"
    "sentinel"
)

# ----------------------------------------------------------------------
# Function: stop systemd services if they exist
stop_services() {
    echo "[*] Stopping known antivirus services..."
    for svc in "${SERVICES[@]}"; do
        if systemctl list-unit-files | grep -q "^${svc}\."; then
            echo "    - Stopping $svc"
            systemctl stop "$svc" 2>/dev/null || true
            systemctl disable "$svc" 2>/dev/null || true
        elif systemctl list-units | grep -q "${svc}.service"; then
            echo "    - Stopping $svc (active)"
            systemctl stop "$svc" 2>/dev/null || true
        elif [ -f "/etc/init.d/${svc}" ]; then
            echo "    - Stopping init.d script $svc"
            "/etc/init.d/${svc}" stop 2>/dev/null || true
        fi
    done
}

# ----------------------------------------------------------------------
# Function: kill processes by name
kill_processes() {
    echo "[*] Killing known antivirus processes..."
    for name in "${PROCESS_NAMES[@]}"; do
        # Use pgrep to find PIDs, then kill
        pids=$(pgrep -x -f "$name" 2>/dev/null || true)
        if [ -n "$pids" ]; then
            echo "    - Found $name (PID: $pids)"
            # Try gentle SIGTERM first
            kill $pids 2>/dev/null || true
            sleep 1
            # Force kill any survivors
            still_alive=$(pgrep -x -f "$name" 2>/dev/null || true)
            if [ -n "$still_alive" ]; then
                echo "    - Force killing $name (PID: $still_alive)"
                kill -9 $still_alive 2>/dev/null || true
            fi
        fi
    done
    # Also kill any process that matches known AV patterns in command line
    known_patterns=("clamav" "sophos" "mcafee" "eset" "kaspersky" "bitdefender" "comodo" "avg" "avast" "falcon" "sentinel")
    for pattern in "${known_patterns[@]}"; do
        pids=$(pgrep -f "$pattern" 2>/dev/null || true)
        if [ -n "$pids" ]; then
            echo "    - Killing processes matching pattern '$pattern' (PID: $pids)"
            kill $pids 2>/dev/null || true
            sleep 1
            kill -9 $pids 2>/dev/null || true
        fi
    done
}

# ----------------------------------------------------------------------
# Function: additional cleanup – remove PID files, etc. (optional)
additional_cleanup() {
    echo "[*] Removing common antivirus lock/PID files..."
    rm -f /var/run/clamav/clamd.pid 2>/dev/null || true
    rm -f /var/run/sav-protect.pid 2>/dev/null || true
    rm -f /var/run/mfetpd.pid 2>/dev/null || true
    rm -f /var/run/kesl.pid 2>/dev/null || true
}

# ----------------------------------------------------------------------
# Main execution
echo "=== Antivirus Termination Script ==="
echo "WARNING: This script will disable antivirus protection on this system."
read -p "Are you sure you want to continue? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 0
fi

stop_services
kill_processes
additional_cleanup

echo "[✓] Done. All known antivirus processes and services have been terminated."
echo "    (Run 'ps aux | grep -iE \"$(IFS=\|; echo "${PROCESS_NAMES[*]}")\"' to verify)"
