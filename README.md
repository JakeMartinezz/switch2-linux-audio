# switch2-linux-audio

Use a Linux PC as **Bluetooth headphones for the Nintendo Switch 2**. Game audio plays on
the PC's speakers or headset, the console's volume buttons work, the PC can change the
console's volume, and the PC can **wake the console from sleep**.

Getting there meant working around four undocumented behaviours of the console. Each one
is written up with packet captures in [`docs/`](docs).

| | Problem | Workaround |
|---|---|---|
| 1 | The console only lists *audio* devices, and drops the link when offered too many stream endpoints | Audio/Video Class of Device; a single SBC sink endpoint |
| 2 | It pairs with *No Bonding*, so BlueZ never stores the link key and reconnecting fails | Capture the key with `btmon` and store it |
| 3 | It hides its AVRCP records from the SDP browse group, so BlueZ rejects absolute volume | Inject the console's AVRCP 1.6 record into BlueZ's SDP cache |
| 4 | Bluetooth audio cannot wake it from sleep | Replay a Joy-Con 2 BLE wake advertisement from a separate advertising set |

## What you get

```
switch-audio            connect to the console (wakes it if it is asleep)
switch-audio 120        open a pairing window
sudo switch-bond        pair and make the pairing permanent
sudo switch-wake        wake the console
switch-vol +5 / -5      change the console's volume
```

## Requirements

- BlueZ (tested 5.87) with `btmon`, `btmgmt`, `hcitool`, plus `bluez-tools` (`bt-agent`)
- PipeWire + WirePlumber 0.5 (tested 1.6.11 / 0.5.19)
- A Bluetooth adapter with LE extended advertising, for the wake feature (tested: Intel)
- A Joy-Con 2 paired with the console, for the wake feature

## Setup

### NixOS

```nix
imports = [ /path/to/switch2-linux-audio/config/nixos/switch2-audio.nix ];
switch2Audio.user = "alice";
```

### Other distributions

1. Add `Class = 0x000404` to `[General]` in `/etc/bluetooth/main.conf`
   ([snippet](config/generic/main.conf.snippet)) and restart `bluetooth`.
2. Copy [`config/generic/90-switch2.conf`](config/generic/90-switch2.conf) to
   `~/.config/wireplumber/wireplumber.conf.d/` and restart `wireplumber`.
3. Install the scripts: `sudo install -m 755 scripts/* /usr/local/bin/`.
4. Optional: [sudoers rule](config/generic/switch-wake.sudoers), so `switch-audio` can wake
   the console without a password prompt.

### Pair

```sh
sudo switch-bond
```

On the console: *System Settings > Bluetooth Audio > Pair Device*, and pick the PC.
The first attempts may fail; keep trying until it connects. The script waits for a
working connection and stores the right key.

### Wake from sleep (optional)

```sh
sudo tools/capture-wake.sh        # console asleep, press a button on a detached Joy-Con
sudo cp config/generic/switch2-bt.conf.example /etc/switch2-bt.conf
sudoedit /etc/switch2-bt.conf     # paste the three printed lines
```

## Limitations

- **Codec:** SBC only. Expect roughly 160-300 ms end to end, most of it on the console
  side ([breakdown](docs/01-a2dp-sink.md#15-latency)). Fine for most games, noticeable
  in rhythm and fighting games.
- **No Bluetooth output on the PC:** with only `a2dp_sink` enabled, the PC cannot send
  audio to Bluetooth headphones or speakers.
- **Controllers:** while Bluetooth audio is active, the console limits how many controllers
  can be connected.
- **Fresh pairing means a new key:** re-run `switch-bond` after removing and re-pairing.
- **Re-paired Joy-Con:** its address may change; capture the wake values again.
- **Fully powered off** consoles cannot be woken, only sleeping ones.
- Based on reverse engineering of one console on one firmware. A system update may
  change any of this.

## Documentation

1. [Getting the Switch 2 to see and accept the PC](docs/01-a2dp-sink.md)
2. [Making the pairing survive a disconnect](docs/02-bonding.md)
3. [Absolute volume (AVRCP)](docs/03-avrcp-volume.md)
4. [Waking the console from the PC](docs/04-wake-from-sleep.md)
5. [Troubleshooting](docs/troubleshooting.md)

## Credits

The wake advertisement format was documented by
[alexvnesta/switch2controller](https://github.com/alexvnesta/switch2controller),
[mwshannon/switch2-wake-up](https://github.com/mwshannon/switch2-wake-up) and
[ndeadly/switch2_controller_research](https://github.com/ndeadly/switch2_controller_research).

Not affiliated with or endorsed by Nintendo. "Nintendo Switch" and "Joy-Con" are
trademarks of Nintendo.

## License

[MIT](LICENSE)
