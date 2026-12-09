# 09 · Menu Bar Monitor (incl. Speed Test, Connected Devices, Health)

**Priority:** P2 · **Milestone:** v0.3 · **CleanMyMac equivalent:** CleanMyMac Menu, Health Monitor, Speed Test, Connected Devices

## User value
A glanceable status of the Mac (CPU, memory pressure, disk, network, battery) with quick actions and alerts when something is wrong (low disk, runaway process, hot or degraded battery).

## Functional requirements
1. A menu bar icon with an optional compact live text (for example CPU % or free disk). The popover has sections:
   - **CPU:** total and per-core load, plus the top 5 processes.
   - **Memory:** pressure (normal, warning, critical), used, compressed, swap, and the top 5 processes. Offers "Quit app" (and "Free up RAM" through Maintenance).
   - **Disk:** free, purgeable, and "Clean junk (x GB)" from the last scan.
   - **Network:** current up/down throughput and the active interface.
   - **Battery:** charge, health (maximum capacity %), cycle count, condition, temperature, and the time-remaining estimate.
   - **Connected devices:** Bluetooth devices with battery level where reported, and mounted external drives with an **Eject** button.
2. **Speed test** button: download, upload, responsiveness (RPM) and latency.
3. **Alerts** (configurable): free space below X GB, memory pressure critical for more than 2 min, a process above 90% CPU for more than 5 min, battery health below 80%, a new login item added. Alerts arrive as notifications.
4. Opens at login (optional) and runs independently of the main window.

## Technical approach
| Metric | API |
|---|---|
| CPU load | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` deltas |
| Memory | `host_statistics64(HOST_VM_INFO64)`; pressure via `DispatchSource.makeMemoryPressureSource` and the `kern.memorystatus_vm_pressure_level` sysctl; swap via the `vm.swapusage` sysctl |
| Top processes | `proc_listallpids` + `proc_pid_rusage(RUSAGE_INFO_V4)` (CPU time deltas, `ri_phys_footprint`) |
| Disk | `URLResourceValues.volumeAvailableCapacityForImportantUsage` |
| Network | `getifaddrs` → `if_data` byte counters (deltas) |
| Battery | IOKit `IOServiceGetMatchingService("AppleSmartBattery")` properties: `CycleCount`, `AppleRawMaxCapacity`, `DesignCapacity`, `Temperature`; `IOPSCopyPowerSourcesInfo` |
| Bluetooth devices | `IOBluetoothDevice.pairedDevices()` + `isConnected()`; battery from the IORegistry `BatteryPercent` where the device reports it |
| External drives | `FileManager.mountedVolumeURLs` + `NSWorkspace.unmountAndEjectDevice` |
| Speed test | macOS built-in `networkQuality -c` (JSON output) run via `Process`, no third-party server |

- The monitor is implemented as a SwiftUI `MenuBarExtra(style: .window)` in the main app, plus a lightweight login-item agent when "keep running without the app" is enabled.
- **Sampling:** every 2 s while the popover is open and every 30 s in the background for alerts, keeping the cost under 1% CPU.
- Temperatures and fan speeds come from SMC, which needs private keys. They are an **optional, clearly labelled** plugin, not part of the core.

## Acceptance criteria
- [ ] Idle CPU usage of the monitor < 1% (Instruments).
- [ ] Values match Activity Monitor within reasonable tolerance.
- [ ] All alerts can be turned off; no alert fires more than once per hour per condition.
