# Identifying an unlabeled 4-pin header (GND / VCC / TX / RX) with only a multimeter

## 0. Before you touch anything

- **Assume the header is a UART console.** 4 pins is almost always GND, VCC, TX, RX. (Other possibilities: JTAG is usually 5+ pins, SPI would need 5 for CS.)
- **Check the power supply for isolation.** Most router bricks are isolated switch-mode supplies, but if yours is a cheap 2-wire non-isolated "capacitive" supply, the board's GND can sit at mains potential and connecting USB to your PC will destroy the adapter and possibly the PC port.
  - Test: meter on **AC volts**, black probe to a known earth (earth pin of a grounded outlet, metal outlet box), red probe to the router's presumed GND. A reading of tens of volts can be *phantom* voltage from the supply's Y-capacitor, so repeat the measurement through a 1–10 kΩ resistor (or use the meter's LoZ function). If the voltage collapses → isolated, safe. If it holds near 100 V AC and can source current → **non-isolated**: stop, use a USB isolator (ADuM4160/4163 type) or don't do it.
- **ESD:** discharge yourself on the metal of the router's ports before probing. Work on an insulating surface.
- **Do not power the router from the USB adapter.** Routers draw 0.5–2 A; a USB-TTL adapter's 3.3 V regulator supplies ~50 mA.

---

## 1. Find GND (power OFF)

Put the meter in **continuity/beep** mode. One probe on a solid chassis ground point:

- the metal shell of the **USB connector(s)**
- the metal body/sleeve of the **DC jack** or the outer tab of the barrel connector
- RF **shield cans**, coax connector bodies, screw tabs, the metal back of an RJ45 jack (usually)

Probe each of the 4 header pins against those points. The pin that beeps to *all* of them (0 Ω) is **GND**. Confirm by measuring GND-to-each-other-pin resistances — they should all be non-zero and unequal.

*Second confirmation with power OFF, diode mode:* each remaining pin will show roughly 0.5–0.7 V to GND (the SoC's ESD diodes), while GND itself shows nothing.

---

## 2. Find VCC and the logic level (power ON)

Power the router with its own supply. Meter on **DC volts, 20 V range**, black probe on GND, probe each pin:

| Reading | Meaning |
|---|---|
| ~3.3 V, rock steady | VCC — 3.3 V logic |
| ~5.0 V, steady | VCC — 5 V logic |
| ~1.8 V, steady | VCC — 1.8 V logic (needs a level shifter!) |
| 0 V on all four | no VCC pin; header is GND/TX/RX only, or unpowered |

Now you may have **two** pins reading the same steady voltage, because a UART TX line idles *high* (mark state). Separate them:

1. **Watch during boot.** Power-cycle the router and watch the display. **TX** will flicker/dip for a few hundred milliseconds as the boot log bursts out. RX stays dead steady (nothing transmits into it).
2. **Capacitance/resistance behaviour (power off).** The VCC pin sits next to decoupling caps and the 3.3 V regulator; in resistance mode its reading climbs then settles (charging a cap), and it will read ~0 Ω to the regulator's output pin or to a nearby large electrolytic's positive terminal. TX reads a clean diode drop to the SoC.
3. **Sanity check:** find the 3.3 V regulator (3-pin SOT-23 or small IC near the DC jack) and confirm which header pin is continuous with its output.

---

## 3. Decide which of the last two pins is TX

If the boot-flicker test already answered this, you're done. Otherwise use the **two-try method**, which is safe *provided* the logic levels match and you leave VCC disconnected:

- Wire the adapter as described below with its RX on candidate pin A and TX on candidate pin B, open a terminal, power-cycle the router.
- Garbage or readable boot log → correct. Nothing at all → swap the two wires and try again. It cannot be one try out of many; only two combinations exist.

---

## 4. Set and *verify* the adapter voltage

- Most USB-TTL sticks (CP2102, CH340, FT232RL) have a **3.3 V / 5 V jumper or slide switch**. Set it to match the router's measured VCC.
- **Critical:** on many cheap boards that jumper only selects the *supplied* VCC output, **not** the logic level of TXD/RXD. So verify before connecting:
  - Meter on DC volts, probe the adapter's own **TXD pin** against the adapter's **GND** (adapter plugged into the PC, router unconnected). It should read the logic-high level you intend (3.3 V or 5 V), not 5 V when you want 3.3 V.
  - If it's wrong, either set the jumper correctly, or use an adapter with genuinely selectable I/O levels (FTDI boards with 1.8/2.5/3.3/5 V option, or an adapter with an on-board level shifter).
- **Never** apply 5 V or 3.3 V logic to a 1.8 V board. If step 2 gave 1.8 V, use a bidirectional level-shifter module or a 1.8 V-tolerant adapter.

---

## 5. Wiring and power-up order

| USB-TTL adapter | Router header |
|---|---|
| GND | GND |
| RXD | **TX** |
| TXD | **RX** |
| VCC | **leave unconnected** (tape/insulate it) |

- **Cross over**: adapter RX → router TX, adapter TX → router RX. Straight-through never works.
- **Leave VCC unconnected.** This is the single most common source of damage: if the router is powered from its own supply *and* the adapter drives its 3.3 V rail, two regulators fight each other; and if the router is off while the adapter drives VCC, you back-power the SoC through its rails → latch-up.
- Connect **GND first**, then the two signal lines.
- Keep leads short (<15–20 cm). Long flying leads pick up noise and cause garbled output.
- Cheap insurance: put a **1 kΩ resistor in series** with each of the two signal lines. It limits current into ESD diodes if you get a level or ordering wrong.
- Avoid a probe slipping across adjacent pins — use female Dupont connectors or thin hooked probes rather than holding bare probe tips on 2.54 mm pitch pins.

**Power sequence:** connect wiring → power the router → open the terminal. Terminal settings: **115200 8N1** (try 9600, 38400, 57600 if you get garbage — garbage usually means wrong baud, wrong levels means nothing at all).

---

## 6. Mistakes that actually kill hardware

| Mistake | Consequence |
|---|---|
| Swapping VCC and GND (reverse polarity) | Blown regulator, dead SoC, sometimes smoke from a cap |
| 5 V logic into a 3.3 V board (or 3.3 V into a 1.8 V board) | Destroyed SoC I/O pin, sometimes the whole chip |
| Powering the router from the adapter's 3.3 V pin | Brown-outs, corrupted flash, back-feeding an unpowered SoC → latch-up; adapter overheats |
| Connecting VCC while both supplies are live | Regulator contention, over-current on one supply |
| Connecting to a **non-isolated** supply's board | Kills the adapter, the PC's USB port, and is a shock hazard |
| Probe slip bridging VCC–GND | Short, possibly lifted trace or blown polyfuse |
| No common ground / very long leads | Floating reference, garbled or erratic data; ground-loop currents through the adapter |
| Hot-plugging into an unpowered board without series resistors | Current through ESD clamp diodes → degraded or damaged pins |
| Static zap from your body to the header | Latent or fatal damage to the SoC |
| Meter left in current (A/mA) mode across two pins | Direct short, blown fuse or trace |

---

## 7. If it doesn't work

- **Nothing at all on any baud rate:** wrong TX/RX (swap), or you picked the wrong header, or the console is disabled in this firmware.
- **Constant garbage (random bytes):** baud rate mismatch — sweep 9600 / 19200 / 38400 / 57600 / 230400.
- **Garbage only during boot, then silence:** correct, just a low console baud.
- **Output appears but the pin order looks shifted:** you may be on a non-UART header (SPI/JTAG) — re-check the flicker test.
- If you get a shell but the router reboots randomly, add a common, short ground and stop trying to power it from the adapter.

Once you have the console, note the pinout on a label — and if you want to be certain, the board silkscreen/FCC ID plus a search for the PCB revision usually yields a pinout diagram that confirms what the meter told you.