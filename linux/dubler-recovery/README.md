# Dubler USB microphone recovery on Ubuntu

Use this when a Dubler USB microphone disappears from Ubuntu's audio inputs. The installer adds a systemd user timer that checks the microphone roughly once a minute. Run it from a terminal in the Ubuntu desktop session as the signed-in user.

## What the check does

| What the check sees | What it does |
| --- | --- |
| Dubler appears in PipeWire | Selects it as the default input if needed. This can override a different input you selected intentionally. |
| ALSA lists the Dubler, but PipeWire does not | Waits for a second consecutive check, then attempts to restart WirePlumber once. A restart can briefly interrupt audio. If the source returns, a later check restores the default input. |
| ALSA lists the card in `/proc/asound/cards` but `arecord -l` cannot list the recorder | Logs a possible permissions or session issue for manual investigation. |
| The USB ID is present but ALSA does not list the card | Logs that no ALSA capture device is available. |
| The USB ID does not appear | Logs that the device was not detected. Check the cable and port. |

The script looks for the name `Dubler USB` and uses USB vendor/product ID `0d8c:0134` for its USB diagnostic. A microphone can appear as the default source while still capturing silence. Use Ubuntu **Settings → Sound → Input** and speak into the mic to check the input meter. If the meter moves but an app still uses another device, check the app's input selection.

## Install

Requires Bash, a running systemd user session, PipeWire, WirePlumber with `wpctl`, ALSA utilities with `arecord`, and USB utilities with `lsusb`. On Ubuntu, `arecord` is provided by `alsa-utils` and `lsusb` by `usbutils`.

From this directory, run:

```bash
bash dubler-auto-recovery.sh
```

The installer writes `~/.local/bin/dubler-recovery-check` and two unit files under `~/.config/systemd/user/`. It overwrites those three files if they already exist. It enables the timer and runs an immediate check.

## Verify and troubleshoot

```bash
systemctl --user list-timers dubler-recovery.timer
journalctl --user -u dubler-recovery.service -n 30 --no-pager
lsusb -d 0d8c:0134
arecord -l
wpctl status
```

Run `systemctl --user start dubler-recovery.service` to check immediately. The script logs status changes, so a routine run may produce no new message. If Ubuntu shows **Dummy Output** and **No Input Devices**, the three device commands above help identify whether the microphone is visible at the USB, ALSA and PipeWire layers.

## Disable and remove

```bash
systemctl --user disable --now dubler-recovery.timer
systemctl --user stop dubler-recovery.service
rm -f ~/.local/bin/dubler-recovery-check \
  ~/.config/systemd/user/dubler-recovery.service \
  ~/.config/systemd/user/dubler-recovery.timer
systemctl --user daemon-reload
```

Disabling the timer leaves the current default input selected. Change it in Ubuntu's Sound settings if needed.
