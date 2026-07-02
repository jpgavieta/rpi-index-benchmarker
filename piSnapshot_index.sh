#! /bin/bash 

# -----------------
# Collects a point-in-time snapshot of system metrics and identity info from a Raspberry Pi.
    # Captures hardware ID, boot config, remote access state, memory, CPU, network, and power/throttle status. 
    # Exports results as a single-row JSON string CSV, keyed by hardware serial no. and UTC timestamp.
# Designed to identify and compare any Pi in the project.
# -----------------

start_datetime=$(date -u "+%Y-%m-%dT%H:%M:%SZ")
start_temp_c=$(vcgencmd measure_temp_c)
start=$(date +%s.%N) # Starting timer for the total runtime of this script

echo -e "\n" 

echo -e "\e[3;33m誰ですか?"
echo -e "Who are you?\e[0m"

echo -e "\e[1;96mPi Snapshot: Sys Metrics Indexer"

# ============================================================
### Id info

# --- Hardware (unique serial number)
pi_serial_n=$(cat /proc/cpuinfo | awk '/Serial/ {print $3}')
pi_model=$(cat /proc/cpuinfo | awk '/Model/ {print substr($0, index($0,$3))}')

# --- Software (boot assigned name/s)
pi_username=$(logname 2>/dev/null || whoami) # so it doesn't return as 'root'
pi_hostname=$(hostname)
pi_os=$(cat /etc/os-release | awk -F= '/PRETTY_NAME/ {gsub(/"/, "", $2); print $2}')
first_datetime=$(tune2fs -l /dev/mmcblk0p2 | awk '/Filesystem created/ {print substr($0, index($0,$3))}') # in utc iso 18601, when the root partition was first formatted
tail_hostname=$(tailscale status --self 2>/dev/null | awk 'NR==1 {print $2}')

# ----------------------------------------------------------
### Boot info
echo -e "\n" # Blank line

echo -e "\e[1;93mBoot Install Info\e[0m"

boot_default_target=$(systemctl get-default) # Is it boot installed headless or desktop?
boot_default_sec=$(systemd-analyze time | awk -F'=' '{print $2}' | awk '{print $1}' | sed 's/s//')
boot_multi_sec=$(systemd-analyze critical-chain multi-user.target | awk '/multi-user.target/ {gsub(/@/, "", $2); gsub(/s/, "", $2); print $2; exit}')
boot_diff_sec=$(echo "$boot_default_sec - $boot_multi_sec" | bc -l)


echo -e "\e[94mDefault boot target: $boot_default_target" 
echo -e "Default boot time (sec): $boot_default_sec"
echo -e "Multi-user boot time (sec): $boot_multi_sec"
echo -e "Time difference (sec): $boot_diff_sec"

# ----------------------------------------------------------
### Remote access
echo -e "\n" # Blank line

echo -e "\e[1;93mActive Browser Access\e[0m"

browser_rpiscreen_n=$(rpi-connect status | awk '/Screen sharing:/ {gsub(/\(|\)/, "", $4); print $4}') # Is it remote accessed via Pi Connect (browser screen or browser shell)?
browser_rpishell_n=$(rpi-connect status | awk '/Remote shell:/ {gsub(/\(|\)/, "", $4); print $4}')
browser_tailshell_n=$(tailscale status | grep 'tailscale-ssh-console' | grep -c 'active') # Is it remote accessed via Tailscale shell (browser)?

echo -e "\e[94mRPi Connect Screen share: $browser_rpiscreen_n"
echo -e "RPi Connect Remote shell: $browser_rpishell_n"
echo -e "Tailscale Ephemeral node (shell): $browser_tailshell_n" # Everytime someone uses the tailscale SSH in browser, and ephemeral node is created as a machine, that causes overhead

# ----------------------------------------------------------
### Memory system
echo -e "\n" 

echo -e "\e[1;93mAllocated Memory Space\e[0m"

disk_microssd_byt=$(lsblk -b -d -o SIZE /dev/mmcblk0 | tail -1) #Find it ### sudo blockdev --getsize64 /dev/mmcblk0
disk_total_byt=$(df --block-size=1 / | awk 'NR==2 {print $2}') # Pi OS installer auto-expands main partition to most SD card
    # Notes ## Leftover sd space is for temp_c files, software installation, etc
disk_used_byt=$(df --block-size=1 / | awk 'NR==2 {print $3}')
disk_used_pct=$(df / | awk 'NR==2 {gsub(/%/, "", $5); print $5}')

echo -e "\e[1;94mDisk storage & usage...\e[0m"
echo -e "\e[94mPhysical microSD (byt): $disk_microssd_byt"
echo -e "Total disk (byt): $disk_total_byt"
echo -e "Used disk (byt): $disk_used_byt"
echo -e "Used disk (%): $disk_used_pct"

# -----------------

ram_total_byt=$(awk '/MemTotal/ {print $2*1024}' /proc/meminfo) # convert KB to B (*1024 if binary-based, *1000 if storage)
    # Shortcut cmd (in bytes B) ### free -b | awk '/^Mem:/{print $2}'
    # Notes ## PiZero2w's builtin RAM memory is ~512 MB, a small portion is reserved for GPU RAM
ram_used_byt=$(awk '/^MemTotal/{total=$2*1024}/^MemFree/{free=$2*1024}/^Buffers/{buffers=$2*1024}/^Cached/{cached=$2*1024} END{print total-free-buffers-cached}' /proc/meminfo)
ram_used_pct=$(awk '/^MemTotal/ { total=$2 } /^MemAvailable/ { avail=$2 } END { printf "%.2f\n", (total-avail)/total*100 }' /proc/meminfo)
    # Shortcut cmd (in mebibytes MiB) ### free -m | awk '/^Mem:/{print $3}'
    # Shortcut cmd (in pct %) ### free -m | awk '/^Mem:/{printf "%.2f", $3/$2*100}'

echo -e "\e[1;94mRAM memory & usage...\e[0m"
echo -e "\e[94mTotal RAM (byt): $ram_total_byt"
echo -e "Used RAM (byt): $ram_used_byt"
echo -e "Used RAM (%): $ram_used_pct"

# Notes ##
# How is RAM and disk used?
    # RAM and disk usage reflect static data allocation, despite constantly reading/writing (aka 'disk I/O' input/output)
    # So, unlike CPU usage measurement, RAM usage measurement is captures one moment
    # during disk I/O operations, data is transferred between RAM and disk (i.e. loading file into mem or saving data)
        # when a program starts tasks, it requests the disk to read stored data, copy to RAM, and the CPU processes that data in RAM
        # when a program saves tasks, it requests the disk to write new data, copied from RAM, and the CPU finishes that process
# What is memory throughput?
    # Refers to the amount to data transferred per second, usually in MB/s or GB/s
    # How much data is read from or written to memory, NOT how many disk I/O operations per second ('IOSP')
    # Per disk I/O operation, the amount of data processed is known as 'block size'
        # Small block size: 1K = 1,024 bytes per operation ==> higher the number of IOPS
            # High IOPS = better for small frequent reads/writes (e.g., databases) 
        # Large block size: 1M = 1 megabytes per operation ==> higher throughput (MB/s)
            # High throughput = faster data transfer for large files; better for large files (e.g. videos, backups)

# ----------------------------------------------------------
### CPU system

echo -e "\n" 

echo -e "\e[1;93mSampled CPU System\e[0m"

cpu_used_pct=$(top -bn2 -d 0.2 | grep "Cpu(s)" | tail -n1 | awk '{print 100 - $8}') # Measures overall CPU usage percentage by calculating the non-idle time across all CPU cores. Captures two samples of the CPU usage, 200 milisec apart (interval sampling)
cpu_cores_n=$(nproc)
cpu_uptime_sec=$(awk '{print int($1)}' /proc/uptime) 
cpu_uptime_min=$((cpu_uptime_sec / 60))
    # Shortcut cmd ### uptime -p

read cpu_load1_min cpu_load5_min cpu_load15_min <<< $(awk '{print $1, $2, $3}' /proc/loadavg | tr '/' ' ') 
cpu_totaltasks_n=$(awk '{split($4, a, "/"); print a[2]}' /proc/loadavg)
cpu_runningtasks_n=$(grep '^procs_running' /proc/stat | awk '{print $2}')
    # Notes ## What are tasks? processes & threads
        # Processes are tasks with their own resources
        # Threads are tasks that shares resources with other tasks in the same thread group (process)
            # There are two kinds of threads: 
                # 1. user thread (aka Lightweight Process LWP) ==> every thread is parented by a process
                    # Goroutes are multi-threaded but managed by Go runtime, not the actual kernel, so it s hidden as one process
                # 2. kernel threads (kthr) ==> kernel schedules threads (not processes), each kthr is counted as one task

cpu_workload_avg=$(echo "scale=2; ($cpu_load1_min + $cpu_load5_min + $cpu_load15_min) / 3" | bc -l)
cpu_workload_trend=$(echo "$cpu_load1_min - $cpu_load15_min" | bc -l)

cpu_load1_pct=$(echo "scale=2; ($cpu_load1_min / $cpu_cores_n) * 100" | bc -l)
cpu_load5_pct=$(echo "scale=2; ($cpu_load5_min / $cpu_cores_n) * 100" | bc -l)
cpu_load15_pct=$(echo "scale=2; ($cpu_load15_min / $cpu_cores_n) * 100" | bc -l)


echo -e "\e[1;94mCurrent capacity & usage...\e[0m"
echo -e "\e[94mTotal used (%): $cpu_used_pct" # Instantaneous usage
echo -e "Total cores (#): $cpu_cores_n"
echo -e "Total uptime (sec): $cpu_uptime_sec" # How long has the CPU been running since last reboot?
echo -e "Total uptime (min): $cpu_uptime_min"
echo -e "Total tasks (#): $cpu_totaltasks_n" 
echo -e "Running tasks (#): $cpu_runningtasks_n" # Should never exceed number of cores
    #If there's 1 running task ==> no other app is demanding processing power at that instance

echo -e "\n" # -----------------

echo -e "\e[1;94mAverage # of running/waiting tasks (workload)...\e[0m" # Includes running, waiting, and uninterruptable tasks (i.e. waiting on disk and network I/O)
echo -e "\e[94mIn last 1min (#): $cpu_load1_min"
echo -e "In last 5min (#): $cpu_load5_min"
echo -e "In last 15min (#): $cpu_load15_min"
echo -e "Smoothed total average (#): $cpu_workload_avg" # Sustained demand
echo -e "Smoothed total trend (#): $cpu_workload_trend" # negative = decreasing, positive = increasing
    # Notes ## Why tasks & loads shouldn't exceed # of cores?
        # If load < 4 — healthy, cores have spare capacity
        # If load = 4 — fully utilized, no spare capacity
        # If load > 4 — overloaded, tasks are waiting for cores

echo -e "\n" # -----------------

echo -e "\e[1;94mCapacity utilization over uptime (workload/cores)...\e[0m" # Workload over capacity
echo -e "\e[94mUsed in last 1min (%): $cpu_load1_pct"
echo -e "Used in last 5min (%): $cpu_load5_pct"
echo -e "Used in last 15min (%): $cpu_load15_pct"

# ----------------------------------------------------------
### Target processes

echo -e "\n" 

echo -e "\e[1;93mProcesses of interest (Sampled CPU% RAM%)\e[0m"

cpu_main_pct=$(top -bn2 -d 0.2 -p $(pgrep main) | tail -1 | awk '{print $9}') # Find it ### ps aux | grep -i go
ram_main_pct=$(top -bn2 -d 0.2 -p $(pgrep main) | tail -1 | awk '{print $10}')

cpu_rpi_pct=$(top -bn2 -d 0.2 -p $(pgrep rpi-connectd) | tail -1 | awk '{print $9}') # Find it ### ps aux | grep -i connect
ram_rpi_pct=$(top -bn2 -d 0.2 -p $(pgrep rpi-connectd) | tail -1 | awk '{print $10}')

cpu_tail_pct=$(top -bn2 -d 0.2 -p $(pgrep tailscaled) | tail -1 | awk '{print $9}') # Find it ### ps aux | grep -i tailscale
ram_tail_pct=$(top -bn2 -d 0.2 -p $(pgrep tailscaled) | tail -1 | awk '{print $10}') 

echo -e "\e[1;94mmain.go\e[0m"
echo -e "\e[94mUsed CPU (%): $cpu_main_pct"
echo -e "Used RAM (%): $ram_main_pct"

echo -e "\e[1;94mrpi-connectd\e[0m" # This should change depending on whether pi connect is via screen share or via remote shell
echo -e "\e[94mUsed CPU (%): $cpu_rpi_pct"
echo -e "Used RAM (%): $ram_rpi_pct"

echo -e "\e[1;94mtailscald\e[0m"
echo -e "\e[94mUsed CPU (%): $cpu_tail_pct"
echo -e "Used RAM (%): $ram_tail_pct"

# ----------------------------------------------------------
### Network Connection 

echo -e "\n"

echo -e "\e[1;93mNetwork Connectivity\e[0m"
# --- IP addresses
ip_interface=$(ip route get 8.8.8.8 2>/dev/null | awk '{print $5; exit}')
ip_local=$(ip route get 8.8.8.8 2>/dev/null | awk '{print $7; exit}')
ip_tail=$(tailscale ip 2>/dev/null | head -1 || echo "None")

ip_public=$(curl -s --max-time 3 https://api.ipify.org \
    || curl -s --max-time 3 https://ifconfig.me \
    || echo "None")

ip_gateway=$(ip route | awk '/default/ {print $3; exit}')
if ping -c 1 -W 1 "$ip_gateway" &>/dev/null; then
    ip_gateway_bool="1" # reachable
else
    ip_gateway_bool="0" # unreachable
fi

# --- WiFi signal
if iwgetid -r &>/dev/null; then 
    wifi_name_ssid=$(iwgetid -r) 
    # 1. sample and average into dBm
    wifi_signal_dBm=$(for i in {1..5}; do
        iw dev wlan0 link | awk '/signal/ {print $2}'
        sleep 0.5
    done | awk '{sum+=$1; n++} END {printf "%.1f", sum/n}')
    # 2. score from the averaged dBm
    wifi_signal_score=$(awk \ 
        'BEGIN { s='"${wifi_signal_dBm:-0}"';
            if (s >= -50) q="Excellent (>=-50 dBm)";
            else if (s >= -67) q="Good (>=-67 dBm)";
            else if (s >= -75) q="Fair (>=-75 dBm)";
            else if (s >= -80) q="Weak (>=-80 dBm)";
            else q="Poor (<-80 dBm)";
            print q }')
    wifi_name_ssid="None"
    wifi_signal_dBm="None"
    wifi_signal_score="None"
fi

# --- Ping with latency + packet loss
_ping_stats() {
    local host=$1
    local result
    result=$(ping -c 4 -q "$host" 2>/dev/null)
    if [ $? -eq 0 ]; then
        local avg=$(echo "$result" | awk -F'/' '/rtt/ {print $5}')
        local loss=$(echo "$result" | awk '/packet loss/ {gsub(/%.*/, ""); print $NF}')
        echo "$avg $loss"
    else
        echo "unreachable 100"
    fi
}

read dns_ping_avg_msec dns_ping_loss_pct <<< $(_ping_stats 8.8.8.8)
read dns_web_avg_msec dns_web_loss_pct <<< $(_ping_stats docs.google.com)

# --- DNS resolution check 
if host google.com &>/dev/null; then
    dns_status_bool="1" # success
else
    dns_status_bool="0" # failed ==> users/apps cant reach webs, or servers without static ip (which is done via dns)
fi

echo -e "\e[1;94mIP addresses...\e[0m"
echo -e "\e[94mLocal: $ip_local"
echo -e "Public: $ip_public"
echo -e "Tailscale: $ip_tail"
echo -e "Interface (access port): $ip_interface"
echo -e "Net gateway (router IP): $ip_gateway"
echo -e "Net gateway (connected/unreachable) $ip_gateway_bool"

echo -e "\e[1;94mWiFi strength...\e[0m"
echo -e "\e[94mNetwork name (SSID): $wifi_name_ssid"
echo -e "Signal (dBm): $wifi_signal_dBm"
echo -e "Signal score: $wifi_signal_score"

echo -e "\e[1;94mLatency & packet loss...\e[0m"
echo -e "\e[94mDNS resolution (success/failed): $dns_status_bool"
echo -e "Ping 8.8.8.8 (Google DNS server): $dns_ping_avg_msec (msec) | loss: ${dns_ping_loss_pct}%"
echo -e "Ping docs.google.com (Google web server): $dns_web_avg_msec (msec) | loss: ${dns_web_loss_pct}%"

# ----------------------------------------------------------
### Power & Voltage

echo -e "\n"

echo -e "\e[1;93mHardware Power & Voltage\e[0m"

pwr_throttle=$(vcgencmd get_throttled)
pwr_throttle_hex=$(echo "$pwr_throttle" | grep -oP '0x[0-9a-fA-F]+')
pwr_core_v=$(vcgencmd measure_volts core | grep -oP '\d+\.\d+')
pwr_sdramC_v=$(vcgencmd measure_volts sdram_c | grep -oP '\d+\.\d+')
pwr_sdramI_v=$(vcgencmd measure_volts sdram_i | grep -oP '\d+\.\d+')
pwr_sdramP_v=$(vcgencmd measure_volts sdram_p | grep -oP '\d+\.\d+')

# Decode throttle bits
pwr_throttle_n=$(printf "%d" "$pwr_throttle_hex")
pwr_undervolt_now=$(( (pwr_throttle_n >> 0) & 1 ))
pwr_freqcap_now=$(( (pwr_throttle_n >> 1) & 1 ))
pwr_throttle_now=$(( (pwr_throttle_n >> 2) & 1 ))
pwr_undervolt_past=$(( (pwr_throttle_n >> 16) & 1 ))
pwr_freqcap_past=$(( (pwr_throttle_n >> 17) & 1 ))
pwr_throttle_past=$(( (pwr_throttle_n >> 18) & 1 ))

echo -e "\e[1;94mVoltage rails...\e[0m"
echo -e "\e[94mCore CPU+GPU voltage (V): $pwr_core_v" 
echo -e "SDRAM Memory Controller voltage (V): $pwr_sdramC_v"
echo -e "SDRAM Memory I/O voltage (V): $pwr_sdramI_v"
echo -e "SDRAM Physical circuit voltage (V): $pwr_sdramP_v"

echo -e "\e[1;94mThrottle status (raw: $pwr_throttle_hex)...\e[0m"
echo -e "\e[94mRight now - Undervolt: $pwr_undervolt_now" # Is voltage currently too low?
echo -e "Right now - CPU Freq capped: $pwr_freqcap_now" # Is CPU speed currently being limited?
echo -e "Right now - Throttled: $pwr_throttle_now" # Is CPU currently being throttled?
echo -e "Since boot - Undervolt: $pwr_undervolt_past" # Was the voltage low at some point since boot?
echo -e "Since boot - CPU Freq capped: $pwr_freqcap_past" # Was the CPU frequency capped at some point since boot?
echo -e "Since boot - Throttled: $pwr_throttle_past" # Was the CPU throttled at some point since boot?

# Notes ## What is throttling?
    # When Pi automatically reduces its own CPU speed to protect itself from damage
    # Through what mechanisms can throttling happen?
        # Undervoltage (power supply cant provide enough voltage) ==> Pi slows down to reduce power consumption ==> slower sensor reading
        # Overheating (CPU gets too hot) ==> Pi slows down to reduce heat generation ==> slower data processing
        # Both at once ==> severe throttling ==> possible data loss

# ----------------------------------------------------------
### Script End! 


# How long did this entire script take?
end_temp_c=$(vcgencmd measure_temp_c)
avg_temp_c=$(echo "scale=2; ($(echo "$start_temp_c" | sed 's/[^0-9.]//g') + $(echo "$end_temp_c" | sed 's/[^0-9.]//g')) / 2" | bc -l)

total_time_sec=$(echo "$(date +%s.%N) - $start" | bc)  # Calculates duration

echo -e "\e[96mCurrent datetime: $start_datetime"
echo -e "Total time (sec): $total_time_sec\e[0m"

echo -e "Start temp (C): $start_temp_c"
echo -e "End temp (C): $end_temp_c"
echo -e "Avg temp (C): $avg_temp_c"

# ============================================================
###  Make JSON variables

# -----------------
### Build JSON

echo -e "\n"
echo -e "\e[1;93mBuilding JSON...\e[0m"

# CORRECTNESS FIX: none of the values below are guaranteed to be JSON-safe (e.g. a WiFi
# SSID, hostname, or Tailscale name can legitimately contain a literal " or \ character).
# Interpolating them into the heredoc unescaped can produce invalid JSON. This function
# escapes each value per the JSON spec (backslash, double-quote, and control chars) before
# it's placed inside a JSON string. Pure bash string substitution, no subprocess forks.
_jsonesc() {
    local s="$1"
    s="${s//\\/\\\\}"   # backslash must be escaped first
    s="${s//\"/\\\"}"   # double quote
    s="${s//$'\t'/\\t}"
    s="${s//$'\r'/\\r}"
    s="${s//$'\n'/\\n}"
    printf '%s' "$s"
}

json_blob=$(cat << EOF
{
    "meta": {
        "start_datetime": "$(_jsonesc "$start_datetime")",
        "total_time_sec": "$(_jsonesc "$total_time_sec")",
        "start_temp_c": "$(_jsonesc "$start_temp_c")",
        "end_temp_c": "$(_jsonesc "$end_temp_c")",
        "avg_temp_c": "$(_jsonesc "$avg_temp_c")"
    },
    "id": {
        "pi_serial_n": "$(_jsonesc "$pi_serial_n")",
        "pi_username": "$(_jsonesc "$pi_username")",
        "pi_hostname": "$(_jsonesc "$pi_hostname")",
        "tail_hostname": "$(_jsonesc "$tail_hostname")",
        "pi_model": "$(_jsonesc "$pi_model")",
        "pi_os": "$(_jsonesc "$pi_os")",
        "first_datetime": "$(_jsonesc "$first_datetime")"
    },
    "boot": {
        "boot_default_target": "$(_jsonesc "$boot_default_target")",
        "boot_default_sec": "$(_jsonesc "$boot_default_sec")",
        "boot_multi_sec": "$(_jsonesc "$boot_multi_sec")",
        "boot_diff_sec": "$(_jsonesc "$boot_diff_sec")"
    },
    "remote_access": {
        "browser_rpiscreen_n": "$(_jsonesc "$browser_rpiscreen_n")",
        "browser_rpishell_n": "$(_jsonesc "$browser_rpishell_n")",
        "browser_tailshell_n": "$(_jsonesc "$browser_tailshell_n")"
    },
    "disk": {
        "disk_microssd_byt": "$(_jsonesc "$disk_microssd_byt")",
        "disk_total_byt": "$(_jsonesc "$disk_total_byt")",
        "disk_used_byt": "$(_jsonesc "$disk_used_byt")",
        "disk_used_pct": "$(_jsonesc "$disk_used_pct")"
    },
    "ram": {
        "ram_total_byt": "$(_jsonesc "$ram_total_byt")",
        "ram_used_byt": "$(_jsonesc "$ram_used_byt")",
        "ram_used_pct": "$(_jsonesc "$ram_used_pct")"
    },
    "cpu": {
        "cpu_used_pct": "$(_jsonesc "$cpu_used_pct")",
        "cpu_cores_n": "$(_jsonesc "$cpu_cores_n")",
        "cpu_uptime_sec": "$(_jsonesc "$cpu_uptime_sec")",
        "cpu_uptime_min": "$(_jsonesc "$cpu_uptime_min")",
        "cpu_totaltasks_n": "$(_jsonesc "$cpu_totaltasks_n")",
        "cpu_runningtasks_n": "$(_jsonesc "$cpu_runningtasks_n")",
        "cpu_load1_min": "$(_jsonesc "$cpu_load1_min")",
        "cpu_load5_min": "$(_jsonesc "$cpu_load5_min")",
        "cpu_load15_min": "$(_jsonesc "$cpu_load15_min")",
        "cpu_load1_pct": "$(_jsonesc "$cpu_load1_pct")",
        "cpu_load5_pct": "$(_jsonesc "$cpu_load5_pct")",
        "cpu_load15_pct": "$(_jsonesc "$cpu_load15_pct")",
        "cpu_workload_avg": "$(_jsonesc "$cpu_workload_avg")",
        "cpu_workload_trend": "$(_jsonesc "$cpu_workload_trend")"
    },
    "pwr": {
        "pwr_throttle_hex": "$(_jsonesc "$pwr_throttle_hex")",
        "pwr_throttle_now": "$(_jsonesc "$pwr_throttle_now")",
        "pwr_throttle_past": "$(_jsonesc "$pwr_throttle_past")",
        "pwr_undervolt_now": "$(_jsonesc "$pwr_undervolt_now")",
        "pwr_freqcap_now": "$(_jsonesc "$pwr_freqcap_now")",
        "pwr_undervolt_past": "$(_jsonesc "$pwr_undervolt_past")",
        "pwr_freqcap_past": "$(_jsonesc "$pwr_freqcap_past")",
        "pwr_core_v": "$(_jsonesc "$pwr_core_v")",
        "pwr_sdramC_v": "$(_jsonesc "$pwr_sdramC_v")",
        "pwr_sdramI_v": "$(_jsonesc "$pwr_sdramI_v")",
        "pwr_sdramP_v": "$(_jsonesc "$pwr_sdramP_v")"
    },
    "net": {
        "ip_local": "$(_jsonesc "$ip_local")",
        "ip_public": "$(_jsonesc "$ip_public")",
        "ip_tail": "$(_jsonesc "$ip_tail")",
        "ip_interface": "$(_jsonesc "$ip_interface")",
        "ip_gateway": "$(_jsonesc "$ip_gateway")",
        "ip_gateway_bool": "$(_jsonesc "$ip_gateway_bool")",
        "wifi_name_ssid": "$(_jsonesc "$wifi_name_ssid")",
        "wifi_signal_dBm": "$(_jsonesc "$wifi_signal_dBm")",
        "wifi_signal_score": "$(_jsonesc "$wifi_signal_score")",
        "dns_status_bool": "$(_jsonesc "$dns_status_bool")",
        "dns_ping_avg_msec": "$(_jsonesc "$dns_ping_avg_msec")",
        "dns_ping_loss_pct": "$(_jsonesc "$dns_ping_loss_pct")",
        "dns_web_avg_msec": "$(_jsonesc "$dns_web_avg_msec")",
        "dns_web_loss_pct": "$(_jsonesc "$dns_web_loss_pct")"
    },
    "procs_interest": {
        "cpu_main_pct": "$(_jsonesc "$cpu_main_pct")",
        "ram_main_pct": "$(_jsonesc "$ram_main_pct")",
        "cpu_rpi_pct": "$(_jsonesc "$cpu_rpi_pct")",
        "ram_rpi_pct": "$(_jsonesc "$ram_rpi_pct")",
        "cpu_tail_pct": "$(_jsonesc "$cpu_tail_pct")",
        "ram_tail_pct": "$(_jsonesc "$ram_tail_pct")"
    }
}
EOF
)

echo -e "\e[94mJSON built\e[0m"

# -----------------
### Export to CSV
csv_dir="/home/sensai/snapshots"
csv_file="$csv_dir/index.csv"

# 1. ensure the directory exists
mkdir -p "$csv_dir"

# 2. prep the JSON for CSV export
json_escaped=$(echo "$json_blob" | tr -d '\n' | sed 's/"/""/g')

# 3. if file doesnt exist yet, create it and add the header row
if [ ! -f "$csv_file" ]; then
    echo "last_updated,pi_id,snapshot" > "$csv_file"
fi

# 4. append the new row to the CSV file
echo "$start_datetime,$pi_serial_n,\"$json_escaped\"" >> "$csv_file"

echo -e "\e[94mSaved to: $csv_file\e[0m"