# ROG Hub — Omarchy Bar Plugin

Unified ASUS ROG laptop hardware management for [Omarchy](https://omarchy.org/). Control CPU boost, custom fan curves, power profiles, GPU mode, and AniMe Matrix from a single modern bar widget.

## Features

- **CPU Boost** — Toggle turbo boost on/off with instant read-back verification
- **Fan Curves** — Aggressive cooling, silent, turbo (100%), or ASUS factory defaults
- **Power Profiles** — Quiet / Balanced / Performance (via `asusctl` + `powerprofilesctl`)
- **GPU Mode** — View hybrid/integrated status, switch via Omarchy's GPU toggler
- **AniMe Matrix** — Off / Static logo / Animated GIF on the lid display *(auto-detected, only shown on supported models)*
- **Live Telemetry Cards** — Live CPU temp, GPU temp, and fan RPM in the popup
- **Battery-Smart Polling** — 3s when popup is open, 30s in background

---

## Requirements

### Required

| Dependency | Package (Arch) | Purpose |
| :--- | :--- | :--- |
| [Omarchy](https://omarchy.org/) 4.0+ | `omarchy` | Desktop environment (Hyprland, Quickshell bar) |
| `lm_sensors` | `lm_sensors` | CPU/GPU temperature and fan RPM readings (`sensors` command) |
| `power-profiles-daemon` | `power-profiles-daemon` | Power profile switching (`powerprofilesctl`) |
| `usbutils` | `usbutils` | AniMe Matrix hardware detection (`lsusb`) |

### Recommended

| Dependency | Package (Arch) | Purpose |
| :--- | :--- | :--- |
| [`asusctl`](https://gitlab.com/asus-linux/asusctl) | `asusctl` | ASUS-specific fan curves, power profiles, and AniMe Matrix control |
| `asusctld` (asusd) | `asusctl` | System daemon for `asusctl` — must be running: `systemctl enable --now asusd` |

> **Note:** The plugin works without `asusctl` with graceful degradation:
> - Without `asusctl`: CPU boost, power profiles (via `powerprofilesctl`), GPU mode, and live metrics still work. Fan curves and AniMe Matrix controls will be hidden/disabled.
> - With `asusctl`: Full functionality including custom fan curves and AniMe Matrix.

### Optional (AniMe Matrix only)

The AniMe Matrix section is **automatically hidden** on laptops without the hardware. It is detected via USB device ID (`0b05:193b`) — the single product ID used across all AniMe Matrix models (Zephyrus G14, Strix SCAR 16/18, Zephyrus M16).

---

## Installation

Clone into your Omarchy plugins directory:

```bash
git clone https://github.com/ruijnsilva/omarchy-rog-hub.git \
  ~/.config/omarchy/plugins/ruijnsilva.asus-rog
```

Then add it to your bar:

```bash
omarchy bar add ruijnsilva.asus-rog
```

### AniMe Matrix Setup & Artwork

If your laptop has an AniMe Matrix display, run the bundled installer to set up user services and artwork:

```bash
bash ~/.config/omarchy/plugins/ruijnsilva.asus-rog/contrib/install-services.sh
```

Or manually:

```bash
# 1. Copy user services
cp ~/.config/omarchy/plugins/ruijnsilva.asus-rog/contrib/omarchy-anime-matrix*.service ~/.config/systemd/user/

# 2. Copy bundled logos and animations
mkdir -p ~/.local/share/omarchy/anime-matrix
cp ~/.config/omarchy/plugins/ruijnsilva.asus-rog/assets/anime-matrix/* ~/.local/share/omarchy/anime-matrix/

# 3. Enable background controller
systemctl --user daemon-reload
systemctl --user enable --now omarchy-anime-matrix.service
```

---

## Hardware Permissions & Stability Tweaks

### 1. CPU Boost Permissions (No Root Password Prompts)

Writing to `/sys/devices/system/cpu/cpufreq/boost` requires root permissions. To allow seamless toggling from the widget:

```bash
sudo cp ~/.config/omarchy/plugins/ruijnsilva.asus-rog/contrib/99-cpu-boost.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger
```

### 2. Auto-Recover AniMe Matrix After Sleep (Recommended)

On Linux, `asusd` can occasionally lose its USB HID handle to the lid display during suspend/sleep. Install the sleep resume hook to auto-recover immediately when waking:

```bash
sudo cp ~/.config/omarchy/plugins/ruijnsilva.asus-rog/contrib/asusd-resume.sh /usr/lib/systemd/system-sleep/
sudo chmod +x /usr/lib/systemd/system-sleep/asusd-resume.sh
```

### 3. Disable USB Autosuspend for AniMe Matrix

Prevent Linux power management from putting the AniMe Matrix controller to sleep:

```bash
sudo cp ~/.config/omarchy/plugins/ruijnsilva.asus-rog/contrib/99-asus-anime-usb.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger
```

---

## Troubleshooting

### AniMe Matrix not turning on or showing `usb Input/Output Error`

If `asusctl anime` throws a USB I/O error or hangs after sleep, the daemon's USB socket is stale. Force-restart the daemon:

```bash
sudo pkill -9 asusd
```

*(Systemd will immediately restart a clean instance within 1 second).*

---

## Default Behaviors

The plugin ships with safe defaults that work across any ASUS ROG laptop:

| Setting | Default | Reasoning |
| :--- | :--- | :--- |
| Fan curve | **Factory (ASUS default)** | Lets the firmware handle fan control until you explicitly choose a custom curve |
| CPU boost | **Read from sysfs** | Reflects current system state, does not change it on startup |
| Power profile | **Read from system** | Reflects current `platform_profile`, does not override |
| AniMe Matrix | **Off** | Prevents attempting to display assets that may not be installed yet |
| AniMe auto | **Disabled** | No automatic behavior until the user opts in |

---

## Sensor Compatibility

The plugin reads CPU and GPU temperatures from `sensors` output:
- **AMD**: `Tctl` (CPU), `edge` / `junction` (GPU)
- **Intel**: `Package id 0` (CPU)

Fan RPM is read from `cpu_fan` and `gpu_fan` labels.

---

## Tested Models

- ASUS ROG Zephyrus G14 (GA401IU) — AMD Ryzen 7 4800HS + GTX 1660 Ti

> Contributions and test reports from other ROG models are welcome!

---

## License

MIT — see [LICENSE](LICENSE)

## Author

[ruijnsilva](https://github.com/ruijnsilva)
