# 4. Waking the console from the PC

In sleep mode the Switch 2 drops Bluetooth audio, and `bluetoothctl connect` does not
wake it. A paired Joy-Con 2 or Pro Controller 2 does wake it, with a plain **BLE
advertisement**.

Prior work that this builds on:
[alexvnesta/switch2controller](https://github.com/alexvnesta/switch2controller),
[mwshannon/switch2-wake-up](https://github.com/mwshannon/switch2-wake-up) and
[ndeadly/switch2_controller_research](https://github.com/ndeadly/switch2_controller_research).
Those projects use an ESP32 or a Flipper. Here it is done from the PC's own adapter.

## 4.1 The wake advertisement

Captured from a detached Joy-Con 2 (L) while the console slept (`btmon` + `bluetoothctl
--timeout 40 scan le`, then press a button on the Joy-Con):

```
Address type: Public    Address: <joy-con address>
Data[31]:
02 01 06 1b ff 53 05 01 00 03 7e 05 66 20 00 01
81 xx xx xx xx xx xx 0f 00 00 00 00 00 00 00
```

| offset | bytes | meaning |
|---|---|---|
| 0 | `02 01 06` | Flags: LE General Discoverable, BR/EDR not supported |
| 3 | `1b ff` | Manufacturer Specific Data, 27 bytes |
| 5 | `53 05` | Company ID 0x0553 (Nintendo) |
| 7 | `01 00 03` | constant |
| 10 | `7e 05` | USB vendor id 0x057e |
| 12 | `66 20` | product id 0x2066 = Joy-Con 2 (L); 0x2067 = R; 0x2069 = Pro Controller 2 |
| 14 | `00 01` | constant |
| 16 | `81` | **wake flag** |
| 17 | `xx * 6` | console LE address, byte-reversed |
| 23 | `0f 00 ...` | padding |

No encryption and no pairing is involved. The console only reacts if the advertisement
comes from the address of a controller that is paired with it.

The console LE address embedded here was the console's BR/EDR address with the last byte
+1 on our unit.

## 4.2 Replaying it without touching the PC's address

The captured Joy-Con address is *public*, and the PC must keep its own public address,
because the console knows it as the audio device. We could not change it.

Extended advertising lets each advertising set have its own **random** address. The
Joy-Con address `C8:...` happens to be a valid *static random* address too (top two bits
`11`). So we:

1. Create a separate advertising set (handle `0x0B`) with own address type = random.
2. Set that set's random address to the Joy-Con address.
3. Advertise the 31 bytes as a legacy non-connectable PDU, 20 ms interval, for 2 s.

```sh
# LE Set Extended Advertising Parameters
hcitool cmd 0x08 0x0036 0B 10 00 20 00 00 20 00 00 07 01 00 00 00 00 00 00 00 00 7f 01 00 01 00 00
# LE Set Advertising Set Random Address
hcitool cmd 0x08 0x0035 0B <joy-con address, byte-reversed>
# LE Set Extended Advertising Data
hcitool cmd 0x08 0x0037 0B 03 01 1f <31 bytes>
# LE Set Extended Advertising Enable (duration 2 s)
hcitool cmd 0x08 0x0039 01 01 0B c8 00 00
```

**The console wakes up.** It does not check the address *type* (public vs random), only
the address value. The public address of the PC and the audio pairing stay intact.

If the controller's address does not start with a byte whose top two bits are `11`
(`C0`-`FF`), this trick cannot produce it as a static random address, and you would need
to change the adapter's public address instead (not covered here).

## 4.3 Usage

1. `sudo tools/capture-wake.sh`, then press a button on a detached Joy-Con while the
   console sleeps. It prints `SWITCH_LE_ADDR`, `JOYCON_ADDR` and `JOYCON_PID`.
2. Put those lines in `/etc/switch2-bt.conf`.
3. `sudo switch-wake`. Or just run `switch-audio`, which calls it when the console does
   not answer.

If the Joy-Con is paired with the console again, its address may change. Capture it again.
