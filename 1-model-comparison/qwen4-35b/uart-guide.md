# Identifying and connecting to an unlabeled 4‑pin serial header

**Reality check up front:** with a multimeter alone you can reliably find **GND** and **VCC** (and therefore the logic voltage). Separating **TX from RX** with only a meter is possible but not 100 % certain — the last step is usually "try it, swap if it doesn't work," which is completely harmless as long as you never connect the adapter's VCC.

---

## 0. Before you touch anything

- Note the router's SoC part number (the big chip under the RF shield, e.g. MT7620, MT7621, QCA9531, BCM5357). If you get stuck, its datasheet settles TX/RX definitively.
- Look for orientation clues first: a **square/rectangular pad**, a small **triangle, dot or "1"** in the silkscreen, a bevelled edge on the connector, or the words `TX`/`RX`/`VCC`/`GND` on the underside or edge of the board. Pin 1 is often nearest the board edge, an Ethernet jack, or a corner component like C1.
- Have ESD habits: touch a grounded metal object (or the router's metal shield) before handling pins.
- Never use continuity/ohms mode on a powered board.

---

## 1. Find GND (power OFF)

1. Unplug the router's power adapter, wait ~30 s for bulk capacitors to bleed down.
2. Set the meter to **continuity (beep) or lowest ohms range**.
3. Put one probe on a solid **chassis ground**: the metal can of an RF shield, the shell of an Ethernet/USB port, a mounting screw, or the **negative lead of a large electrolytic capacitor** (the stripe side is negative).
4. Probe each of the four header pins. The pin(s) that read ~0 Ω / beep are **GND**.
5. If more than one pin is GND, note which — a 4‑pin header with two grounds is unusual but exists; keep the one that sits at a corner of the likely group.

> If nothing beeps, your "ground" reference is bad. Try the shield can of the Wi-Fi module or the drain wire of a coax connector.

---

## 2. Find VCC and measure the logic voltage (power ON)

1. Reassemble carefully so nothing can short, plug the router in, let it boot.
2. Meter on **DC volts (20 V range)**. Black probe on the GND pin you just found.
3. Touch each remaining pin:
   - **~3.3 V (3.2–3.4 V), steady** → almost certainly **VCC**, and the logic family is 3.3 V. This is the most common case.
   - **~1.8 V** → logic is 1.8 V. **Do not** connect a 3.3 V adapter directly; you need a bidirectional level shifter or an adapter with a 1.8 V output setting.
   - **~5.0 V** → some older/cheap boards; check the SoC datasheet before driving it with 5 V logic.
   - **0 V or a floating/random value** → that pin is probably TX or RX with no pull-up, or the header is powered from a rail that's off.
   - **A few hundred mV** → suspicious; likely going through a diode or a divider. Don't assume.
4. The pin that reads a **stable** rail voltage while the others fluctuate slightly is VCC.

Mark that pin (photo, tape, notebook). You now know the voltage level your adapter must use.

---

## 3. Separate TX from RX

Do this **while the board is powered**, meter on DC volts, black probe on GND.

**Test A — the boot-chatter test (most useful).**
Watch the candidate pins, then unplug/replug the router's power while you watch. During boot the CPU prints its bootloader log, so:

- The pin whose average voltage **dips below the rail** (e.g. wanders between 3.05 V and 3.25 V instead of sitting rock-steady at 3.3 V) is **TX** — it's being actively driven low by the UART.
- The pin that stays **pinned at the rail** the whole time is almost certainly **RX** (idle high, held by a pull-up).

If the console is quiet or the bootloader prints nothing, this test tells you nothing — go to Test B.

**Test B — pull-up clue.**
Power off, meter in ohms, measure between the two candidates and VCC. The RX pin usually has a **pull-up resistor (typically 4.7 k–100 kΩ)** to VCC somewhere on the board; TX is usually a direct push-pull output with maybe a 0–1 kΩ series resistor. A reading in the tens-of-kilohms range toward VCC suggests RX. In-circuit measurements are fuzzy, so treat this as a hint, not proof.

**Test C — empirical (do this anyway).**
Wire the adapter up with your best guess, open a terminal, reset the router. Nothing appears? **Power down, swap the two wires, power up.** Trying TX/RX in either order cannot damage anything as long as the voltage levels match and VCC stays disconnected.

⚠️ **Also verify it's actually UART.** A 4-pin header could be JTAG, I²C, an SPI flash programming header, or an LED/switch connector. Two pins sitting at exactly the same steady voltage with no boot chatter is a hint you're on the wrong header. Look elsewhere on the board.

---

## 4. Set the adapter's voltage

- Most CP2102 / CH340 / FTDI boards have a jumper or switch labelled **3.3 V / 5 V** on the **VCC** side. That selector sets **the adapter's output logic levels and its VCC pin** — set it to **3.3 V** if step 2 measured 3.3 V.
- On adapters with a separate **VIO** pin, VIO determines the logic levels; tie it to the router's 3.3 V.
- **Do not power the router from the adapter.** Router boards draw hundreds of mA to several amps; a USB-UART's 3.3 V regulator supplies maybe 50–150 mA (some clones far less). You'll brown it out, or overheat/kill the adapter's regulator. Power the router from its own supply.
- Leave the adapter's **VCC wire unconnected entirely** unless you have a specific reason and have verified both sides.

---

## 5. Wiring

| Adapter pin | Router header pin |
|---|---|
| GND | GND (found in step 1) |
| TXD | **RX** (from step 3) |
| RXD | **TX** (from step 3) |
| VCC | **leave empty / cap it** |

Crossed over — adapter's transmit goes to the router's receive. Use short leads; twist or pair the ground with a signal line if you can. Keep the router powered from its own PSU.

---

## 6. Sanity checks and first connection

1. **Loopback test first:** with nothing connected to the router, short the adapter's own TX to RX, open a terminal, and type. Your characters should echo. This proves the adapter and driver work.
2. Connect, open a serial terminal at **115200 8N1** (the most common default; try 57600, 38400, 9600, 19200, 250000 if you get garbage or silence).
3. Power-cycle the router and watch for the bootloader log.
4. Garbage characters → wrong baud rate. Total silence → swap TX/RX, or the console is disabled in firmware.

---

## 7. Mistakes that actually destroy things

| Mistake | What it does |
|---|---|
| **5 V logic into a 3.3 V RX pin** | Exceeds the SoC pin's absolute maximum; kills that pin, sometimes the whole chip. The single most common failure. |
| **Reversing VCC and GND** | Reverse-polarity: blown regulator, cooked capacitors, sometimes dead board. |
| **Connecting adapter VCC to a powered board** | Two supplies fighting; back-feeds the router's 3.3 V rail into the adapter, often killing the adapter's regulator. |
| **Connecting adapter VCC to power the router** | Adapter regulator overheats/fails; router browns out and boots repeatedly. |
| **No common ground, or connecting ground last/while powered** | Signals float or current flows through the chips' ESD diodes; garbage output, latent damage. |
| **Driving signals while the router is unpowered (or unplugging USB while the router is on)** | Current back-powers through protection diodes → latch-up in the SoC or a dead adapter. Rule: **ground first, signals next; power the router before attaching, disconnect signals before powering off.** |
| **Probe slip bridging adjacent pins** | Header pins are 1.27–2.54 mm apart; a slipped tip can short VCC to TX/RX or to GND. Use a fine tip or hook clips, and don't lean on a live board. |
| **Multimeter in current (mA/µA) mode across VCC–GND** | Near-short through the meter; blows its fuse and can collapse the router's rail. |
| **Assuming 5 V tolerance in reverse** | If the router's UART really is 5 V and your adapter is set to 3.3 V, the *adapter's* RX input can be damaged. Check the SoC datasheet. |
| **Assuming the header is UART** | Shorting the wrong pins on a JTAG/power header can be fatal. Verify voltages before connecting anything but GND. |

---

## 8. If it still won't talk

- Re-check the ground continuity — a broken DuPont wire or a bad crimp is the usual culprit.
- Try every common baud rate.
- Some firmware ships with the console disabled; you may need to interrupt the bootloader (often by holding the reset button at power-on) or read the flash another way.
- Post the board photos and SoC part number on a forum — the pinout is usually known for that model.
