# Troubleshooting

Always look at the actual traffic first:

```sh
sudo btmon -w /tmp/trace.snoop     # reproduce, Ctrl+C, then: btmon -r /tmp/trace.snoop
journalctl -u bluetooth -f
wpctl status
```

| Symptom | Likely cause | See |
|---|---|---|
| PC not listed on the console | Class of Device is not Audio/Video | [1.1](01-a2dp-sink.md#11-the-console-only-lists-audio-devices) |
| Console spins, then "Unable to connect" | no agent, or the agent did not answer the service authorization | [1.2](01-a2dp-sink.md#12-pairing-needs-an-agent-that-answers-on-its-own) |
| Disconnects about 0.1 s after `AVDTP Discover` | too many stream endpoints | [1.3](01-a2dp-sink.md#13-too-many-stream-endpoints-make-the-console-disconnect) |
| Works once, never reconnects; `Bonded: no` | "No Bonding" pairing, key not stored | [2](02-bonding.md) |
| `switch-bond` says no key captured | pairing never completed with a live connection | [2.3](02-bonding.md#23-fix-capture-the-key-and-store-it-ourselves) |
| Volume buttons on the console make audio quieter / volume collapses | `SetAbsoluteVolume not supported`: AVRCP record not cached | [3](03-avrcp-volume.md) |
| Volume works, then breaks after `switch-audio` reconnects | `RefreshDiscovery` re-browse dropped the AVRCP record | [3.4](03-avrcp-volume.md#keep-bluez-from-throwing-the-record-away) |
| `switch-vol` does nothing | not connected yet, or no audio transport (play some sound) | [3.5](03-avrcp-volume.md#35-controlling-the-consoles-volume-from-the-pc) |
| `switch-audio` cannot wake the console | wrong or outdated `/etc/switch2-bt.conf`, or the console is fully powered off | [4](04-wake-from-sleep.md) |
| Bluetooth adapter `PowerState: off-blocked` | rfkill soft block | `rfkill unblock bluetooth` |

## Starting over

1. On the console: remove the PC from the paired devices.
2. `sudo switch-bond` and pair again.
3. Back up `/var/lib/bluetooth` again (it contains the new key).
