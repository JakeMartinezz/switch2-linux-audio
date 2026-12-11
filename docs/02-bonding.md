# 2. Making the pairing survive a disconnect

## 2.1 Symptom

Pairing works, audio works, but after the console disconnects (sleep, Bluetooth toggle)
it can never reconnect. `bluetoothctl info` shows:

```
Paired: yes
Bonded: no
```

After the disconnect, BlueZ forgets the device completely.

## 2.2 Cause: the console pairs with "No Bonding"

`btmon` shows the link key notification arriving with *store hint: no*:

```
> HCI Event: Link Key Notification (0x18)
        Key type: Unauthenticated Combination key from P-256 (0x07)
@ MGMT Event: New Link Key (0x0009)
        Store hint: No (0x00)
```

The kernel only marks a BR/EDR key as persistent if one side asked for bonding. The
console's IO capability exchange requests *No Bonding*, so the key is treated as
temporary. The console itself keeps its copy and tries to reconnect with it, but the
PC no longer has the key, so the connection fails.

## 2.3 Fix: capture the key and store it ourselves

The key is visible in the `MGMT New Link Key` event, so:

1. Run `btmon` during pairing.
2. Wait until the console is paired **and connected**, then take the **last** key.
   Failed attempts also emit keys, and the console keeps the one from the successful
   attempt. We had 2-3 failed attempts before the right one more than once.
3. Write it to BlueZ storage, `/var/lib/bluetooth/<adapter>/<console>/info`:

```ini
[General]
Name=Nintendo Switch 2
Trusted=true

[LinkKey]
Key=<32 hex digits>
Type=7
PINLength=0
```

4. Restart `bluetoothd`. The device now shows `Bonded: yes`, and reconnections in both
   directions work.

`scripts/switch-bond` automates all of this, including recovering a key from an
existing capture (`sudo switch-bond capture.snoop`).

> A *fresh* pairing (removing the PC on the console and pairing again) creates a new key,
> and BlueZ deletes the stored one when the temporary pairing ends. Run `switch-bond`
> again after every fresh pairing.

## 2.4 Connecting from the PC

Once bonded, the PC can initiate the connection, like headphones do when they turn on:

```sh
bluetoothctl connect <console address>
```

The first attempt often fails within about a second (`br-connection-unknown`, the console
drops the link), and an immediate retry succeeds. `switch-audio` retries every second.

## 2.5 Backing up the pairing

The bond lives in `/var/lib/bluetooth`, outside any distro configuration. Back up that
directory to restore the pairing after a reinstall. It only works with the **same
Bluetooth adapter**, because the directory is named after the adapter address. The
files contain link keys in plain text, so never publish them.
