#!/bin/bash

# -----------------
# Captures pre/post temp and throttle state around each test (WiFi, CPU, RAM speed, throughput, latency)
# Designed to determine if the Pi was thermally or electrically stressed
# -----------------

start_datetime=$(date -u "+%Y-%m-%dT%H:%M:%SZ")
start=$(date +%s.%N)

# --- Identity (for CSV keying)
pi_serial_n=$(cat /proc/cpuinfo | awk '/Serial/ {print $3}')
pi_hostname=$(hostname)


echo -e "\n" 

echo -e "\e[3;33m大丈夫ですか?"
echo -e "Are you okay?\e[0m"

echo -e "\e[1;96mPi Snapshot: Sys Performance Stress Tester"

# ============================================================
### Internet Speed
echo -e "\n"
echo -e "\e[1;93mInternet Speed Test\e[0m"

# Tests real-world download/upload throughput and latency
# Useful for verifying WiFi/network quality under load
# speedtest-cli connects to nearest Speedtest.net server

pre_speedtest_temp_c=$(awk '{printf "%.2f", $1/1000}' /sys/class/thermal/thermal_zone0/temp)
pre_speedtest_throttle=$(vcgencmd get_throttled)

speedtest_results=$(speedtest-cli --simple)

post_speedtest_temp_c=$(awk '{printf "%.2f", $1/1000}' /sys/class/thermal/thermal_zone0/temp)
post_speedtest_throttle=$(vcgencmd get_throttled)

speedtest_ping=$(echo "$speedtest_results" | awk '/Ping/ {print $2}')
speedtest_ping_unit=$(echo "$speedtest_results" | awk '/Ping/ {print $3}')
speedtest_down=$(echo "$speedtest_results" | awk '/Download/ {print $2}')
speedtest_down_unit=$(echo "$speedtest_results" | awk '/Download/ {print $3}')
speedtest_up=$(echo "$speedtest_results" | awk '/Upload/ {print $2}')
speedtest_up_unit=$(echo "$speedtest_results" | awk '/Upload/ {print $3}')

echo -e "\e[94mPing: $speedtest_ping $speedtest_ping_unit"
echo -e "Download: $speedtest_down $speedtest_down_unit"
echo -e "Upload: $speedtest_up $speedtest_up_unit"
echo -e "Pre-test temp (C): $pre_speedtest_temp_c"
echo -e "Post-test temp (C): $post_speedtest_temp_c"
echo -e "Pre-test throttle: $pre_speedtest_throttle"
echo -e "Post-test throttle: $post_speedtest_throttle\e[0m"

# ----------------------------------------------------------
### CPU Dummy Stress
echo -e "\n"
echo -e "\e[1;93mCPU Stress Test (sysbench)\e[0m"

# Notes ##
# Measures CPU integer performance by finding prime numbers up to a limit
    # --num-threads=4 uses all 4 cores of the Pi Zero 2W simultaneously
    # --cpu-max-prime=5000 controls workload intensity
# Latency here = time per prime-finding operation (lower = faster CPU)
# If post throttle differs from pre ==> CPU was thermally or voltage limited during test

pre_cpu_temp_c=$(awk '{printf "%.2f", $1/1000}' /sys/class/thermal/thermal_zone0/temp)
pre_cpu_throttle=$(vcgencmd get_throttled)

cpu_stress_results=$(sysbench --num-threads=4 --validate=on --test=cpu --cpu-max-prime=5000 run)

post_cpu_temp_c=$(awk '{printf "%.2f", $1/1000}' /sys/class/thermal/thermal_zone0/temp)
post_cpu_throttle=$(vcgencmd get_throttled)

cpu_stress_time=$(echo "$cpu_stress_results" | awk '/total time:/ {print $3}')
cpu_stress_min_ms=$(echo "$cpu_stress_results" | awk '/min:/ {print $2}')
cpu_stress_avg_ms=$(echo "$cpu_stress_results" | awk '/avg:/ {print $2}')
cpu_stress_max_ms=$(echo "$cpu_stress_results" | awk '/max:/ {print $2}')

echo -e "\e[94mTotal time: $cpu_stress_time"
echo -e "Min latency (ms): $cpu_stress_min_ms"
echo -e "Avg latency (ms): $cpu_stress_avg_ms"
echo -e "Max latency (ms): $cpu_stress_max_ms"
echo -e "Pre-test temp (C): $pre_cpu_temp_c"
echo -e "Post-test temp (C): $post_cpu_temp_c"
echo -e "Pre-test throttle: $pre_cpu_throttle"
echo -e "Post-test throttle: $post_cpu_throttle\e[0m"

# ----------------------------------------------------------
### Memory Dummy Stress
echo -e "\n"
echo -e "\e[1;93mMemory Stress Test (sysbench)\e[0m"

# Notes ##
# Measures RAM throughput by repeatedly reading/writing memory blocks
    # --memory-block-size=1K simulates small frequent operations (e.g. sensor data writes)
    # --memory-total-size=3G total data transferred across the test
    # --memory-access-mode=seq tests sequential access (predictable, cache-friendly)
# Transferred (MB/s) = memory bandwidth ==> how fast RAM can move data to/from CPU
# If post throttle differs from pre ==> memory pressure caused thermal or voltage issues

pre_mem_temp_c=$(awk '{printf "%.2f", $1/1000}' /sys/class/thermal/thermal_zone0/temp)
pre_mem_throttle=$(vcgencmd get_throttled)

mem_stress_results=$(sysbench --num-threads=4 --validate=on --test=memory \
    --memory-block-size=1K --memory-total-size=3G --memory-access-mode=seq run)

post_mem_temp_c=$(awk '{printf "%.2f", $1/1000}' /sys/class/thermal/thermal_zone0/temp)
post_mem_throttle=$(vcgencmd get_throttled)

mem_stress_ops=$(echo "$mem_stress_results" | awk '/Operations/ {print $2}')
mem_stress_transferred=$(echo "$mem_stress_results" | awk '/transferred/ {print $2}')
mem_stress_transferred_unit=$(echo "$mem_stress_results" | awk '/transferred/ {print $3}')
mem_stress_time=$(echo "$mem_stress_results" | awk '/total time:/ {print $3}')
mem_stress_min_ms=$(echo "$mem_stress_results" | awk '/min:/ {print $2}')
mem_stress_avg_ms=$(echo "$mem_stress_results" | awk '/avg:/ {print $2}')
mem_stress_max_ms=$(echo "$mem_stress_results" | awk '/max:/ {print $2}')

echo -e "\e[94mOperations: $mem_stress_ops"
echo -e "Transferred: $mem_stress_transferred $mem_stress_transferred_unit"
echo -e "Total time: $mem_stress_time"
echo -e "Min latency (ms): $mem_stress_min_ms"
echo -e "Avg latency (ms): $mem_stress_avg_ms"
echo -e "Max latency (ms): $mem_stress_max_ms"
echo -e "Pre-test temp (C): $pre_mem_temp_c"
echo -e "Post-test temp (C): $post_mem_temp_c"
echo -e "Pre-test throttle: $pre_mem_throttle"
echo -e "Post-test throttle: $post_mem_throttle\e[0m"

# ============================================================
### Script End!
end_datetime=$(date -u "+%Y-%m-%dT%H:%M:%SZ")
total_time_sec=$(echo "$(date +%s.%N) - $start" | bc)

echo -e "\n"
echo -e "\e[96mStart: $start_datetime"
echo -e "End:   $end_datetime"
echo -e "Total time (sec): $total_time_sec\e[0m"

# -----------------
### Build JSON
echo -e "\n"
echo -e "\e[1;93mBuilding JSON...\e[0m"

json_blob=$(cat << EOF
{
    "meta": {
        "start_datetime": "$start_datetime",
        "end_datetime": "$end_datetime",
        "total_time_sec": "$total_time_sec"
    },
    "speedtest": {
        "ping_ms": "$speedtest_ping",
        "download": "$speedtest_down",
        "download_unit": "$speedtest_down_unit",
        "upload": "$speedtest_up",
        "upload_unit": "$speedtest_up_unit",
        "pre_temp_c": "$pre_speedtest_temp_c",
        "post_temp_c": "$post_speedtest_temp_c",
        "pre_throttle": "$pre_speedtest_throttle",
        "post_throttle": "$post_speedtest_throttle"
    },
    "cpu_stress": {
        "total_time": "$cpu_stress_time",
        "min_ms": "$cpu_stress_min_ms",
        "avg_ms": "$cpu_stress_avg_ms",
        "max_ms": "$cpu_stress_max_ms",
        "pre_temp_c": "$pre_cpu_temp_c",
        "post_temp_c": "$post_cpu_temp_c",
        "pre_throttle": "$pre_cpu_throttle",
        "post_throttle": "$post_cpu_throttle"
    },
    "mem_stress": {
        "operations": "$mem_stress_ops",
        "transferred": "$mem_stress_transferred",
        "transferred_unit": "$mem_stress_transferred_unit",
        "total_time": "$mem_stress_time",
        "min_ms": "$mem_stress_min_ms",
        "avg_ms": "$mem_stress_avg_ms",
        "max_ms": "$mem_stress_max_ms",
        "pre_temp_c": "$pre_mem_temp_c",
        "post_temp_c": "$post_mem_temp_c",
        "pre_throttle": "$pre_mem_throttle",
        "post_throttle": "$post_mem_throttle"
    }
}
EOF
)

echo -e "\e[94mJSON built\e[0m"

# -----------------
### Export to CSV
csv_dir="/home/sensai/snapshots/stress"
csv_file="$csv_dir/stress.csv"

mkdir -p "$csv_dir"

json_escaped=$(echo "$json_blob" | tr -d '\n' | sed 's/"/""/g')

if [ ! -f "$csv_file" ]; then
    echo "last_updated,pi_id,stress_snapshot" > "$csv_file"
fi

echo "$start_datetime,$pi_serial_n,\"$json_escaped\"" >> "$csv_file"

echo -e "\e[94mSaved to: $csv_file\e[0m"
