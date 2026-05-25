# Pi System Snapshot Tools

Bash scripts designed to identify and benchmark a single Raspberry Pi for system analyses against other Pi's — each Pi will be keyed by hardware serial number and UTC timestamp. Only develops point-in-time data of system and performance metrics. 

Results display in-real-time inside the terminal window; each script also creates a respective CSV file that appends new rows every time the script is run for manual system maintainance. 

Both scripts export to CSV with the output format:

```
last_updated, pi_id, snapshot
2025-01-15T10:30:00Z, a1b2c3d4e5f6, "{...JSON string...}"
```

The JSON blob is double-quote escaped so it can be stored as a single CSV field. To work with the data, parse out the JSON variables into their own CSV columns. 

---

## Scripts

### `snapshot.sh` — System Metrics Indexer

Captures a point-in-time snapshot of a Pi's identity and health. Run this to get a baseline or to compare Pis across a fleet. For micro-analysis of RAM and CPU usage by any select process (e.g. Raspberry Pi Connect or Tailscale), includes notes on how to find and include it.

| Category | Metrics |
|---|---|
| **Identity** | Hardware serial, model, OS, username, hostname, Tailscale hostname, filesystem creation date |
| **Boot** | Default boot target, boot time (total and multi-user), time difference |
| **Remote Access** | Active RPi Connect sessions (screen/shell), Tailscale ephemeral nodes |
| **Disk** | Physical microSD size, partition size, used bytes, used % |
| **RAM** | Total, used bytes, used % |
| **CPU** | Usage %, core count, uptime, task counts, 1/5/15-min load averages, workload trend |
| **Select Processes** | CPU% and RAM% for `main` (Go app), `rpi-connectd`, and `tailscaled` |
| **Network** | Local/public/Tailscale IPs, gateway reachability, WiFi SSID and signal (dBm + quality score), DNS resolution, ping latency and packet loss |
| **Power** | Core and SDRAM voltage rails, throttle state (current and since-boot): undervolt, frequency cap, throttling |

**Output:** Appends a single-row entry to `~/snapshots/index/snapshots.csv`, timestamp records when the script was last run.

---

### `stress.sh` — System Performance Stress Tester

Runs hardware stress tests and records pre/post temperature and throttle state for each one, a change indicates if the Pi was stressed beyond its limits. Use this to determine whether a Pi is thermally or electrically stressed under load. 

| Test | Tool | What it measures |
|---|---|---|
| **Internet Speed** | `speedtest-cli` | Download/upload throughput (Mbps), ping latency |
| **CPU Stress** | `sysbench` | Prime-number integer workload across all 4 cores; min/avg/max operation latency |
| **Memory Stress** | `sysbench` | Sequential RAM read/write throughput; 3 GB transferred in 1 KB blocks |

**Output:** Appends a single-row entry to `~/snapshots/stress/stress.csv`, timestamp records when the script was last run.

---

## Dependencies

| Dependency | Used by | Install |
|---|---|---|
| `vcgencmd` | Both | Pre-installed on Raspberry Pi OS |
| `tailscale` | `snapshot.sh` | [tailscale.com/download](https://tailscale.com/download) |
| `rpi-connect` | `snapshot.sh` | [connect.raspberrypi.com](https://connect.raspberrypi.com) |
| `tune2fs` | `snapshot.sh` | Pre-installed (`e2fsprogs`) |
| `speedtest-cli` | `stress.sh` | `pip install speedtest-cli` |
| `sysbench` | `stress.sh` | `sudo apt install sysbench` |
| `bc`, `iw`, `host`, `curl` | Both | Pre-installed on Raspberry Pi OS |

---

## Usage

```bash
# Make executable (first time only)
chmod +x snapshot.sh stress.sh

# Run the metrics indexer
sudo ./snapshot.sh

# Run the stress tester
sudo ./stress.sh
```

> **Note:** `sudo` is required for some hardware reads (e.g. `tune2fs`, `vcgencmd`, `iw`). Running without it may produce empty or incorrect values for certain fields.

---


## Outputs 

| Script | CSV path |
|---|---|
| `snapshot.sh` | `~/snapshots/index/snapshots.csv` |
| `stress.sh` | `~/snapshots/stress/stress.csv` |

These directories are created automatically on first run. Following runs, it appends a new row to the same CSV.new

