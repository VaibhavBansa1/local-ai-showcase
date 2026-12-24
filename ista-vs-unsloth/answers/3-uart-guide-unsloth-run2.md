# Identifying and Tapping a 4‑Pin UART Header on a Router

A quick note up front: opening the case usually voids the warranty, and you'll be probing a live board. Work on a non‑conductive surface, touch a grounded metal object before handling anything, and if possible power the router from a bench supply with a current limit set to ~300–500 mA. If it shorts, you lose a fuse instead of a SoC.

Also note: a 4‑pin header is **not guaranteed to be UART**. It could be SPI (to a flash chip), JTAG, or an unpopulated/debug placeholder. Confirm before you connect anything.

---

## Phase 1 — Visual inspection (do this before powering up)

1. **Find pin 1.** Look for a square solder pad, a small dot/triangle in the silkscreen, a thick line, or a bevelled corner on the plastic shroud. Square pad = pin 1 almost always.
2. **Look for silkscreen labels** near the pins: `GND`, `VCC`, `TX`, `RX`, `TXD`, `RXD`, `3V3`, `T`, `R`. These are frequently printed in tiny text *between* the pins or on the underside of the PCB — use a bright light and a mirror, or a phone camera with zoom.
3. **Follow the traces** with a strong light and a magnifier (or a phone camera):
   - **GND** traces are usually the widest copper and merge into a large copper pour or a shielding can.
   - **VCC** traces are also fairly wide and typically go to one or more decoupling capacitors, a via to a plane, or through a component labelled `R0`, `L1`, `F1` (0 Ω link, inductor, fuse).
   - **TX/RX** traces are thin and run to the SoC's pins or to a small level‑shifter chip (a tiny 8‑pin part with BSS138 FETs, or a part like TXS0104/TXB0104).
4. **Find a known ground point** on the board you can trust: the metal shell of the Ethernet jacks, the USB connector shell, the outer sleeve of the DC barrel jack, the antenna connector's metal body, or a mounting screw.
5. **Identify the SoC** (read the chip marking, look up its datasheet) — this tells you the I/O voltage (usually 3.3 V, sometimes 1.8 V) and the UART pin names, which lets you sanity‑check your findings.

---

## Phase 2 — Find GND (power OFF)

Set the multimeter to **continuity / diode mode**.

1. Put the black probe on your trusted ground point (jack shell, screw, USB shell).
2. Touch each header pin in turn with the red probe.
3. The pin that **beeps / reads ~0 Ω** (typically under 2 Ω) is GND.

Caveats: on some boards the jack shell is connected through a 0 Ω link, a ferrite bead, or a capacitor, so it may read open or high resistance. Cross‑check with two or three different ground points. Also, if *two* pins beep, you may have found a mounting/ground pin rather than the signal ground — pick the one with the widest trace.

---

## Phase 3 — Find VCC and TX/RX (power ON)

⚠️ **Only now apply power**, and only to the pins you've identified. Do not connect the USB adapter yet.

Set the meter to **DC volts**, black probe on confirmed GND.

1. **Measure each remaining pin.** Note the steady-state voltage.
   - ~3.3 V → almost certainly VCC, or an idle-high TX/RX.
   - ~1.8 V → likely a 1.8 V logic family; be very careful.
   - ~5 V → could be a 5 V rail *or* 5 V logic. Check the SoC's VDDIO before assuming.
   - 0 V or floating/erratic → probably RX (pull-up present but idle).

2. **Distinguish VCC from TX/RX.** Here's the trick: TX and RX idle high (UART line is "mark" = high when idle), so a quiet TX/RX can read the same as VCC. Use these discriminators:
   - **Boot activity.** Power-cycle the router and watch the display on a candidate pin. The router's **TX pin will burst with activity** as the bootloader prints — the reading will flicker, show intermediate values (e.g., wandering between 0.8 V and 3.3 V), or an average around 1.5–2.8 V. **VCC stays rock‑steady.** This is the single most useful test.
   - **Decoupling caps.** VCC will have a ceramic cap right next to it, and often a via to a plane.
   - **Series resistors.** TX/RX often have a 0 Ω–1 kΩ resistor in the trace near the SoC or near the header.
   - **Diode-mode check (power off).** From VCC to GND you'll usually see the meter's charging behaviour and a relatively low final resistance (caps in parallel). TX/RX to GND typically read higher.

3. **Confirm the level.** Once you're confident which pin is VCC, note its voltage — that's your target logic level for the adapter. If VCC reads 5 V but the SoC is 3.3 V, there is a level shifter between them and you need to know which side the header is on.

4. **Rule out non‑UART.** If one pin shows a clean square-wave burst at a few MHz with the router idle, it's likely SPI/JTAG, not UART. UART TX idles high and only bursts during boot/console traffic.

---

## Phase 4 — Set up the USB‑to‑UART adapter

Most adapters (CP2102, CH340, FT232RL, PL2303) have a **3.3 V / 5 V selector** — usually a small jumper or a solder bridge near the VCC pin.

1. **Do not connect the adapter to the router yet.** Plug the adapter into USB only.
2. Set the jumper/bridge to the voltage you measured in Phase 3 (usually 3.3 V).
3. **Measure the adapter's own outputs with the multimeter** to verify what you actually have:
   - Black probe on the adapter's GND.
   - Red probe on the adapter's VCC pin → confirm it reads the expected voltage.
   - Red probe on the adapter's **TXD** pin → this tells you the adapter's logic high level. On many cheap modules TX/RX output follows the VCC selection; on others (notably some FTDI boards) the logic is fixed at 3.3 V regardless. **Trust the measurement, not the label.**
4. **Critical rule:** the adapter's TX/RX output high level must be **≤ the router's I/O level**. If you can't confirm 3.3 V logic on the adapter, don't connect a 5 V setting.
5. **Never use an RS‑232 adapter.** Some "serial" adapters output ±12 V levels. Only use a **TTL** level adapter (3.3 V / 5 V).

---

## Phase 5 — Wiring

With the router **powered off**, wire it:

| Router header | USB‑UART adapter |
|---|---|
| GND | GND |
| TX (router's transmit output) | **RX** |
| RX (router's receive input) | **TX** |
| VCC | **leave unconnected** |

Key points:

- **Cross over TX and RX.** The router's TX goes to the adapter's RX, and vice versa. This is the #1 mistake.
- **Do not connect VCC.** The router is powered by its own supply. Feeding the router's rail back into the adapter's 3.3 V regulator (or vice versa) causes back‑powering, brown‑outs, unreliable boots, and can damage either regulator. If your adapter needs a reference, it doesn't — it only needs GND.
- **Common ground is mandatory.** Without it, the RX floats and you get garbage or nothing.
- Keep wires **short** (under ~20–30 cm). If you can, twist the TX/RX/GND together or use a ribbon with GND between the signals.
- **Insurance tip:** put a 1 kΩ series resistor in each of the TX and RX lines between adapter and router. It costs nothing and limits current if you've got the levels wrong.
- **Connect and disconnect wires with the router powered off** whenever possible. Hot‑plugging can drive pins below ground and inject current through the SoC's ESD protection diodes.

---

## Phase 6 — Test

1. Power the router on, then open a serial terminal (PuTTY, `screen`, `minicom`, Tera Term).
2. Try **115200 8N1** first — that's the most common bootloader/console rate. If nothing, try 9600, 38400, 57600, 500000, etc. Turn flow control off.
3. You should see boot text. If you get garbled characters, it's usually a baud mismatch or a level problem.
4. **If you see nothing at all:** you've almost certainly got TX and RX swapped. Power down, swap the two wires, retry. This is safe *because* you already confirmed GND and the logic level.
5. If you still get nothing, re‑verify your pin identification — you may have mis‑identified VCC as TX, or the header may not be UART at all.

---

## Mistakes that cause damage

1. **Logic level mismatch.** Driving a 3.3 V router input with a 5 V adapter TX exceeds the pin's absolute maximum rating and can destroy the SoC's I/O. Always match levels.
2. **Reversing VCC and GND.** Instant, often fatal, to the router or the adapter.
3. **Back‑powering through VCC.** Connecting the adapter's 3.3 V pin while the router is on its own PSU makes two supplies fight. Causes latch‑up, partial power, and can kill either regulator.
4. **Mistaking VCC for TX/RX and connecting them together.** If you tie the router's 3.3 V rail to the adapter's TX output (a push‑pull driver), you get output contention and excessive current. **This is why you must positively identify VCC first.**
5. **Bridging adjacent pins.** 4‑pin headers are often 2.54 mm or 2.0 mm pitch. A stray probe tip or a sloppy solder blob shorts VCC to a signal pin. Use a proper connector or careful test points.
6. **Assuming the header is UART.** Connecting to an SPI or JTAG header and driving unknown voltages into it can damage the SoC.
7. **Using a long, unshielded ground‑less run.** Not destructive, but produces unreliable data and can pick up enough noise to confuse the RX.
8. **Hot‑plugging live.** Voltage transients and pin‑below‑ground conditions stress ESD diodes.
9. **ESD.** A static zap from your hand can destroy the SoC's UART pins even when nothing is connected. Use a wrist strap or touch grounded metal regularly.
10. **Forgetting the adapter's own ground reference.** Some people connect only TX and RX and wonder why it doesn't work — or worse, use a ground path through the USB cable's shield in a way that creates a ground loop.

---

## Quick sanity checklist before first power‑up

- [ ] GND identified by continuity to a known chassis ground
- [ ] VCC identified and its voltage measured (confirm 3.3 V vs 5 V vs 1.8 V)
- [ ] TX identified by boot‑time activity
- [ ] Adapter logic level measured and matched to the router
- [ ] TX/RX crossed, VCC unconnected, common ground present
- [ ] Wires connected with router power off
- [ ] Terminal set to 115200 8N1

If you get stuck, a $10 logic analyzer with a free decoder (sigrok/PulseView) is far more forgiving than a multimeter — it will show you the actual waveform and let you confirm baud rate and polarity without any guesswork.