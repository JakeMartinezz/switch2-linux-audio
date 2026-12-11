# 1. Getting the Switch 2 to see and accept the PC

The Switch 2 can send its audio to Bluetooth headphones (*System Settings > Bluetooth Audio*).
The goal is to make a Linux PC look like a pair of headphones: an **A2DP sink**.

Tested with BlueZ 5.87, PipeWire 1.6.11, WirePlumber 0.5.19, Intel USB adapter.

## 1.1 The console only lists audio devices

A stock Linux PC advertises a *Computer* Class of Device (for example `0x6c010c`), and the
Switch 2 does not list it at all.

Changing the Class of Device to **Audio/Video, headset** makes it show up immediately:

```sh
sudo btmgmt class 4 4          # quick test, lost on restart
```

Permanent: `Class = 0x000404` in the `[General]` section of `/etc/bluetooth/main.conf`.
BlueZ only uses the major/minor bits from it, and the service bits come from the
registered profiles.

## 1.2 Pairing needs an agent that answers on its own

The console pairs with Secure Simple Pairing, *Just Works* (no PIN). BlueZ then asks the
agent twice:

1. `Request authorization`: accept the pairing.
2. `Authorize service 0000110d` (A2DP): accept the audio connection.

If either question is not answered within about a second, the console gives up with
*"Unable to connect"*. A `bluetoothctl` agent fed through a pipe is too slow or misses
the second prompt. What works reliably:

```sh
yes | bt-agent -c NoInputNoOutput     # bt-agent is from bluez-tools
```

## 1.3 Too many stream endpoints make the console disconnect

After pairing, the console sends `AVDTP Discover`. With a default PipeWire setup, the PC
answers with **22 stream endpoints**: sink and source endpoints for SBC, AAC, aptX, aptX HD,
LDAC, Opus and others. About 100 ms later the console terminates the connection:

```
> AVDTP: Discover (0x01) Command
< AVDTP: Discover (0x01) Response Accept
        ACP SEID: 1  SEP Type: SNK ...
        ACP SEID: 2  SEP Type: SRC ...
        ... (22 entries)
> HCI Event: Disconnect Complete
        Reason: Remote User Terminated Connection (0x13)
```

Restricting WirePlumber to a single SBC sink endpoint fixes it:

```
monitor.bluez.properties = {
  bluez5.roles  = [ a2dp_sink ]
  bluez5.codecs = [ sbc ]
}
```

We did not bisect which part the console dislikes: the number of endpoints, the source
endpoints or a specific codec. SBC is also the only codec the console negotiated.

**Side effect:** with only `a2dp_sink` enabled, the PC can no longer act as a source, so
Bluetooth headphones or speakers connected *to the PC* stop working. Bluetooth game
controllers are not affected.

## 1.4 Result

- Codec: SBC, 48 kHz stereo.
- PipeWire node: `bluez_input.<addr>`, a playback stream like any application.
- Latency: see [1.5](#15-latency).
- While Bluetooth audio is active, the console limits how many controllers can be
  connected at the same time.

## 1.5 Latency

Estimated per stage, not measured end to end:

| Stage | Estimate |
|---|---|
| Console: SBC encoding and send buffer | ~100-200 ms (dominant, out of our control) |
| Radio and PipeWire receive/decode buffer | ~20-60 ms |
| PipeWire graph cycle | 21.3 ms at quantum 1024, **2.7 ms at quantum 128** |
| Effects chain (e.g. EasyEffects) | +1 cycle |
| USB audio output | ~10-20 ms |
| Wireless headset (if any) | ~20-30 ms |
| **Total** | **~160-300 ms** with quantum 128 |

The WirePlumber rule in this repo sets `node.force-quantum = 128` on the console's stream
node, so the low quantum only applies while the Switch is streaming. It ran without
xruns through EasyEffects into a USB headset. If you hear crackling, try 256 or 512.
