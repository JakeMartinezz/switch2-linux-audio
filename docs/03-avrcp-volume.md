# 3. Absolute volume (AVRCP)

## 3.1 Symptom

With AVRCP enabled, the console's volume buttons behave erratically: pressing *up* makes
it quieter, and the volume keeps falling back unless you hold the button. Disabling the
plugin (`bluetoothd --noplugin=avrcp`) stops this, and the console then scales the audio
itself. With the plugin disabled, though, the volume cannot be controlled from the PC.

## 3.2 What is really happening

The console, acting as AVRCP Controller, does two things:

- It registers for `EVENT_VOLUME_CHANGED`.
- It sends `SetAbsoluteVolume` on every button press.

BlueZ **rejects** both:

```
> AVRCP: SetAbsoluteVolume  Volume: 12.60% (16/127)
< AV/C: Rejected   Error: 0x01 (Invalid Parameter)
bluetoothd: avrcp.c:avrcp_handle_set_absolute_volume() SetAbsoluteVolume not supported
```

The console then fights the rejection by resending a low value, so the volume collapses.

> When we first read the capture we misread `0a ... 01` as "accepted, volume = 1".
> `0x0a` is the AV/C *REJECTED* response type, and `0x01` is the error code.

## 3.3 Why BlueZ says "not supported"

In BlueZ 5.87 (`profiles/audio/avrcp.c`):

```c
static bool avrcp_volume_supported(struct avrcp_data *data)
{
	if (!data || data->version < 0x0104)
		return false;
	if (btd_opts.avrcp.volume_category &&
			!(data->features & AVRCP_FEATURE_CATEGORY_2))
		return false;
	return true;
}
```

`data->version` comes from the remote's AVRCP Controller SDP record (UUID `0x110e`), looked
up with `btd_device_get_record()`, which reads BlueZ's SDP cache. The bluetoothd debug log
showed:

```
avrcp.c:target_init() version 0x0000
```

No record was cached for the console. A forced browse stored only the PnP record
(`0x1200`), even though the console advertises AVRCP when asked directly. BlueZ's own
AVRCP search sees it:

```
Service Class ID List: A/V Remote Control (0x110e), A/V Remote Control Controller (0x110f)
Protocol Descriptor List: L2CAP PSM 0x0017, AVCTP 0x0104
Bluetooth Profile Descriptor List: A/V Remote Control (0x110e) version 0x0106
Supported Features (0x0311): 0x0002   (Category 2)
```

The console advertises AVRCP **1.6 with Category 2**. It supports absolute volume. Its
AVRCP and A2DP records are just not in the public browse group, so BlueZ's generic SDP
browse (which searches the Public Browse Group) never stores them.

Setting `VolumeCategory = false` in `main.conf` does **not** help. The version check fails
first.

## 3.4 Fix: inject the record into the SDP cache

BlueZ reads `/var/lib/bluetooth/<adapter>/cache/<console>` the first time it needs a
record. We add the console's AVRCP Controller record there, rebuilt byte for byte from
the SDP response above:

```ini
[ServiceRecords]
0xFFFFFFFE=3533090001350619110E19110F0900043510350619010009001735061900170901040900093508350619110E090106090311090002
```

| bytes | meaning |
|---|---|
| `35 33` | data element sequence, 51 bytes |
| `09 0001  35 06 19 110E 19 110F` | Service Class ID List: 0x110e, 0x110f |
| `09 0004  35 10 35 06 19 0100 09 0017 35 06 19 0017 09 0104` | Protocol Descriptors: L2CAP PSM 0x17, AVCTP 1.4 |
| `09 0009  35 08 35 06 19 110E 09 0106` | Profile Descriptor: AVRCP 1.6 |
| `09 0311  09 0002` | Supported Features: Category 2 |

We also add `0000110e-...` to `Services=` in the device `info` file, so BlueZ creates the
AVRCP target service for the device. After a restart:

```
avrcp.c:target_init() version 0x0106
```

The console's volume buttons now work. `MediaTransport1.Volume` follows them (0-127), and
PipeWire applies the volume to the stream.

### Keep BlueZ from throwing the record away

This works until the PC initiates a connection (`bluetoothctl connect`). With the default
`RefreshDiscovery = true`, BlueZ then starts a "passive SDP discovery". That browse again
finds only the PnP record and **replaces the device's in-memory record list** with its
result (`search_cb()` in `src/device.c`), so the injected record is gone:

```
19:28  avrcp.c:target_init() version 0x0106    <- console connected
19:54  avrcp.c:target_init() version 0x0000    <- after a PC-initiated reconnect
```

Set `RefreshDiscovery = false` in `[General]` of `main.conf`.

`switch-bond` writes the record automatically. The record is not specific to one
console (it contains no address), but it was captured on a single unit and firmware.

## 3.5 Controlling the console's volume from the PC

Writing the transport property sends `EVENT_VOLUME_CHANGED` to the console, which
updates its own volume:

```sh
busctl set-property org.bluez /org/bluez/hci0/dev_XX_XX_XX_XX_XX_XX/sep1/fd0 \
    org.bluez.MediaTransport1 Volume q 64
```

`scripts/switch-vol +5|-5` wraps this. Changing the PipeWire stream volume with `wpctl`
does **not** reach the console, because it only changes local software gain.

Example Hyprland bindings (hold Ctrl and turn a volume knob):

```lua
hl.bind("CTRL + XF86AudioRaiseVolume", hl.dsp.exec_cmd("switch-vol +5"), { repeating = true })
hl.bind("CTRL + XF86AudioLowerVolume", hl.dsp.exec_cmd("switch-vol -5"), { repeating = true })
```
