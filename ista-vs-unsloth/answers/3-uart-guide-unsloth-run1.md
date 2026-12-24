# Identifying a 4-pin UART header with only a multimeter

## 0. Before you start

- Take a photo of the board and header orientation first — you'll need it if you bridge something by accident.
- Note that a 4-pin header isn't always UART. It can be JTAG, SPI/ISP, an LED/buzzer connector, or a battery pad. Identify the pins *before* connecting the adapter.
- Assume nothing about voltage levels. "It's probably 3.3 V TTL" is how people kill SoCs.
- Have the router's own power supply ready. **You will not power the router from the USB adapter.**

---

## 1. Find GND first (safest step)

Put the meter in continuity/resistance mode. Find a known-good ground reference on the board:

- Metal shield cans of the Ethernet jacks
- The outer sleeve of the DC barrel jack
- The coax shell of the Wi-Fi antenna connector
- The **negative** pad (usually the striped/kinked side) of the large electrolytic capacitors near the DC input
- Any large copper pour with via stitching

Probe each header pin against these. The pin that reads ~0 Ω (beeps) against *all* of them is **GND**. On a 1×4 header this is usually pin 1 or pin 4; on 2×2 it's usually a diagonal corner.

---

## 2. Power the router and find VCC

Use the router's own PSU. Meter on DC volts, black probe clamped to the GND you just found, then probe each remaining pin:

| Reading | Meaning |
|---|---|
| ≈3.3 V, steady | 3.3 V logic (most common) |
| ≈1.8 V, steady | 1.8 V logic — **do not** put 3.3 V on it |
| ≈5 V | 5 V logic (rare on modern boards) |
| Negative (−5 V to −12 V) | **RS-232 levels — stop.** You need a MAX3232, not a direct adapter connection |
| ≈0 V or floating | Likely NC, or a boot-mode strap pin, or not VCC at all |

### Distinguishing VCC from a TX pin (both read high when idle)

A TX line is pulled up through a 1–10 kΩ resistor; VCC is stiff. Two ways to tell:

- **Load test:** momentarily clip a 1 kΩ resistor from the pin to GND. VCC stays near 3.3 V (the regulator holds it). A pull-up-only pin collapses toward 0 V.
- **Power-off resistance test:** with the board unpowered, measure from the pin to the output pin of the 3.3 V regulator or to a big decoupling cap. VCC reads ~0 Ω; TX reads several kΩ.

You can also follow the copper: VCC runs to a capacitor or regulator; TX/RX run toward the SoC.

---

## 3. Identify TX vs RX

Both idle high, so a static reading won't separate them. Options, best first:

**(a) Boot-traffic observation.** Clip the meter (DC volts) on the candidate pin, then power-cycle the router. The **TX** pin will wobble or show a slightly lower, jittery average for the first second or two as the bootloader spits characters out at 115200. **RX** stays rock-solid high. Not bulletproof, but usually works.

**(b) Trace to the SoC.** If you can identify the chip (MT7620/MT7621, QCA95xx, BCM53xx, etc.), the header's TX goes to the SoC's RX pin and vice versa. A 0 Ω series resistor near the header is a hint, but this is often impractical without lifting the chip.

**(c) The empirical method — standard practice and completely safe.** Guess, connect crossed, and look for output. If you get nothing, **swap the two signal wires** and try again. Mis-swapping TX/RX damages nothing; it just produces no data.

---

## 4. Set the adapter's voltage

- **3.3 V router → set the adapter's IO/level jumper to 3.3 V.** On CP2102, CH340, and FT232RL boards this selector sets the *TX output high level* (and the VCC-out pin). This is the setting that matters.
- **1.8 V router →** you need a 1.8 V adapter or a bidirectional level shifter. Do **not** feed 3.3 V into a 1.8 V input unless the datasheet explicitly says the pin is tolerant.
- **Verify before connecting:** with the adapter plugged into USB but nothing else connected, measure adapter TX-to-GND. It should read your set level, not 5 V.

**Do not connect the adapter's VCC output to the router.** The board is already powered; two sources fighting on one rail causes back-feeding and can latch up or destroy the SoC.

---

## 5. Wiring

| USB-UART adapter | Router header |
|---|---|
| GND | GND |
| RXD | TX |
| TXD | RX |
| VCC | **Leave unconnected** (use a 3-wire cable or tape off the pin) |

- Common ground is mandatory — without it you get garbage or nothing.
- Keep leads short (under ~15 cm). Long flying leads pick up noise.
- Use hook clips, or better, solder a mating header/pin header so you're not holding a bare probe against 2.54 mm (or 2.0/1.27 mm) pitch pins.

**Terminal settings:** 3.3 V TTL, 8N1, no flow control. Try 115200 first, then 57600, 38400, 19200, 9600.

- Garbage characters → wrong baud rate (or inverted logic).
- No output at all → TX/RX swapped, wrong pins, or console disabled.

---

## 6. Mistakes that actually cause damage

1. **Voltage mismatch on RX.** 5 V or 3.3 V into a 1.8 V input is the #1 way to kill a router pin.
2. **Connecting adapter VCC to a powered board.** Back-feeds the 3.3 V rail through the SoC's ESD diodes.
3. **Assuming the "VCC" pin is VCC.** On some boards it's a strap pin, a 12 V rail, or an unconnected pad. Measuring first costs 10 seconds.
4. **Bridging adjacent pins.** A slipping probe between VCC and GND shorts the regulator; between VCC and TX can destroy the pin.
5. **Reversing GND and VCC.** Applies the adapter's 3.3 V to ground — shorts the board's regulator.
6. **RS-232 levels into a TTL adapter.** ±12 V will destroy the adapter's RX input instantly.
7. **Trying to power the router from the adapter.** Those small 3.3 V regulators typically source 100–300 mA; a router wants 0.5–2 A. You'll brown out or overheat it.
8. **No/long ground connection.** Floating inputs plus noise, and stress on the adapter's input protection.
9. **Ground loops / leakage.** A non-isolated switch-mode supply can put ~110 V AC (through high impedance) on the board's ground via Y-capacitors. Usually harmless, but a **USB isolator** eliminates the risk and any nasty surprises.
10. **ESD.** Touch grounded metal before handling; avoid shuffling on carpet.
11. **Software bricking (not electrical, but real).** Hitting Ctrl-C in U-Boot during boot can interrupt a flash write. Don't.

---

## Quick pre-flight checklist

- [ ] GND confirmed by continuity to port shields and bulk cap negative
- [ ] Logic level measured and recorded (3.3 / 1.8 / 5 / RS-232)
- [ ] Adapter IO level set to match, and verified with the meter
- [ ] Adapter VCC wire removed or taped off
- [ ] Only three wires connected: GND, adapter RXD→router TX, adapter TXD→router RX
- [ ] Nothing hot-plugged; adapter connected to USB before/after router power as you prefer, consistently

Once you have a console, resist the urge to start typing in the bootloader — read-only exploration first.