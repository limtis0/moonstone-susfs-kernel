# Cold-boot USB workaround (HACK)

Status: **temporary workaround, not a fix.** Marked in code as
`HACK(coldboot-usb)`. Do not ship this as the final behaviour.

## Symptom

After a cold boot with the cable attached, the phone charges but never
enumerates as a USB device. No MTP prompt, no ADB over cable, and the Mac sees
nothing. Wireless ADB works, and `fastboot` is unaffected because it runs in
the bootloader.

```
/sys/class/udc/4e00000.dwc3/state      not attached
/sys/class/typec/port0/data_role       host [device]   (unreliable, see below)
/sys/devices/platform/soc/4e00000.ssusb/usb_data_enabled   enabled
```

`data_role` is not a trustworthy signal: it still prints `host` while USB is
enumerated and working. Use the UDC state and whether the host sees the device.

## Evidence

Instrumented boot with the cable attached:

```
2.305  extcon idx 0 name soc:rt-pd-manager  vbus_nb ret 0
2.305  extcon idx 0 id_nb ret 0 usb 0 host 0
2.631  vbus event 1  vbus_active 0   -> DWC3 exited from low power mode
50.04  vbus event 0                  -> PHY to L2, DWC3 in low power mode
53.02  vbus event 1  vbus_active 0   -> DWC3 exited from low power mode
```

Notifier registration succeeds, cable events are delivered, the handler runs,
the controller wakes, and the UDC still never reaches `attached`.

Two operations repair it immediately and deterministically:

```
echo 0 > /sys/devices/platform/soc/4e00000.ssusb/usb_data_enabled
echo 1 > /sys/devices/platform/soc/4e00000.ssusb/usb_data_enabled
```

```
echo 4e00000.ssusb > /sys/bus/platform/drivers/msm-dwc3/unbind
echo 4e00000.ssusb > /sys/bus/platform/drivers/msm-dwc3/bind
```

Both force a full state pass through the DRD state machine. A plain VBUS
notifier event does not.

## Root cause

Not determined. Ruled out so far: extcon phandle resolution (points at
`soc/rt-pd-manager`), notifier registration (returns 0), cable detection
(`extcon5` reports `USB=1`), and configuration (every `CONFIG_USB_*`,
`CONFIG_TYPEC*`, `CONFIG_PHY*`, `CONFIG_EXTCON*` symbol matches stock).

The failure is downstream of the notifier, inside the resume/DRD path:
`dwc3_msm_resume()` wakes the controller, `dwc3_otg_sm_work()` does not put it
into `DRD_STATE_PERIPHERAL`. The crDroid `17.0` branch contains no fix for this
path; its `dwc3-msm.c` changes concern role-switch gating only.

The vendor USB HAL
(`/vendor/bin/hw/android.hardware.usb@1.3-service-qti`) writes
`usb_data_enabled` during boot. Events that arrive while it is disabled are
dropped by `dwc3_msm_vbus_notifier()`, which contributes to the state but is
not sufficient on its own to explain the failed re-entry.

## What the workaround does

Two parts, both in `drivers/usb/dwc3/dwc3-msm.c`:

1. `usb_data_enabled_store()` replays the current extcon state when data is
   re-enabled (`dwc3_msm_extcon_replay()`), instead of doing nothing.
2. `dwc3_msm_coldboot_hack_work()` runs once, 20 s after probe
   (`DWC3_MSM_COLDBOOT_HACK_DELAY_MS`). It clears `vbus_active`/`id_state`,
   calls `dwc3_ext_event_notify()`, then replays the extcon state. This is the
   in-kernel equivalent of the `echo 0; echo 1` sequence, timed after
   `rt-pd-manager` publishes the cable.

20 s is chosen because `rt-pd-manager` attaches at ~2.4 s and the Android
framework finishes USB configuration later in boot.

## Limitations

- Covers cold boot with the cable attached. It does not make a cable plugged
  in later attach reliably; that still needs the `echo 0; echo 1` sequence or
  a driver rebind.
- One extra kernel thread wakeup and log line per boot.
- Masks the underlying DRD resume defect rather than repairing it.

## Removal criteria

Delete `dwc3_msm_coldboot_hack_work()`, its `delayed_work` field, its
scheduling in `dwc3_msm_extcon_register()`, and the
`DWC3_MSM_COLDBOOT_HACK_DELAY_MS` macro when a VBUS notifier event alone
brings the UDC to `configured`. At that point
`dwc3_msm_extcon_replay()` can stay, since replaying state on enable is
correct behaviour regardless.

## Verification

```
cat /sys/class/udc/4e00000.dwc3/state        # configured
adb devices                                  # USB serial appears
```

Then unplug and replug: the UDC should return to `not attached` and back to
`configured` without any manual step. That second half is the proper fix; the
hack alone is not expected to pass it.
