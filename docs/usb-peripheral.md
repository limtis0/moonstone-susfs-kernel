# USB peripheral enumeration

## Symptom

With the cable attached, the phone charges but never enumerates: `adb` is absent,
`/sys/class/udc/*/state` reads `not attached`, and `dmesg` shows no peripheral
transition. It happens both when the cable is connected before boot and when it
is plugged while Android is running.

## Cause

The vendor USB HAL writes `0` then `1` to `usb_data_enabled`. While that value is
`0`, `dwc3_msm_vbus_notifier()` and `dwc3_msm_id_notifier()` return before
recording the cable state, so `mdwc->inputs` never receives `B_SESS_VLD` or the
`ID` bit. `dwc3_otg_sm_work()` therefore stays in `DRD_STATE_IDLE` and never
enters `DRD_STATE_PERIPHERAL`.

Nothing replays the cable afterwards: `usb_data_enabled_store()` replays once at
the moment the HAL writes `1`, which is usually before rt-pd-manager has
published the cable, and that replay is itself discarded if data is still
disabled.

## Fix

- The notifiers always record the cable state, even when data is disabled; the
  gate suppresses only the gadget side effects.
- `dwc3_otg_sm_work()` leaves `DRD_STATE_IDLE` only when `usb_data_enabled` is
  set, so the cable stays latched until data is enabled.
- When data is enabled, or the cable/PD state changes, the driver runs one
  non-destructive replay. Only if the UDC is still not attached two seconds
  later does it perform a single reset (disconnect, pause, replay) and stop.
  There is no periodic retry and no teardown of a working link.
- The driver now also listens to the charger's `usb` power supply, which is the
  event that actually fires on plug (`usb online = 1`). Previously only the
  extcon notifier carried that information, and the event was lost before it
  reached the glue driver; the power-supply path schedules the recovery 500 ms
  after the change, so the extcon state has settled by the time it replays.

The former `HACK(coldboot-usb)` one-shot 20 s timer is gone; recovery is
event-driven and works the same at boot and during use.

## Verification

| Case | Expected |
|---|---|
| cable connected before boot | `adb` appears without touching sysfs |
| cable plugged while running | enumerated within a few seconds |
| charge-only, then data enabled | enumerated on the transition |
| unplug and replug repeatedly | re-enumerates, no retry storm |

`cat /sys/devices/platform/soc/4e00000.ssusb/usb_data_enabled` and
`cat /sys/class/udc/*/state` remain the two values to check when diagnosing.
