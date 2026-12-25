# Identifying an unlabeled 4-pin header (UART) with a multimeter

## 0. Before you touch anything

- **Tools:** DMM with continuity/beep and diode-test function, fine probes or test hooks (alligator clips slip and short things), USB-to-UART adapter, ideally a 4-channel logic analyzer or a second USB adapter later.
- **Power state:** Do all continuity/resistance probing with the router **unplugged**. Wait ~30 s after unplugging (bulk caps hold charge). Touch a metal point on the board first to discharge yourself (ESD kills SoC pins).
- **Reality check:** A 4-pin header is *usually* a UART console (GND, VCC, TX, RX) but it can also be JTAG, an I2C/SPI bus, a power header, or an LED/button header. Never assume a pin is 3.3 V — **measure every pin before connecting anything.**

---

## 1. Find GND (power OFF, continuity mode)

1. Set the meter to continuity/ohms.
2. Find a known ground reference on the board:
   - the **metal shell** of the USB or Ethernet jacks (usually bonded to GND, sometimes through a 0 Ω/1 MΩ link),
   - a **shielding can**,
   - a **mounting screw hole / PCB mounting tab**,
   - the outer shell of a coax connector (Wi-Fi antenna).
3. Probe each header pin against that reference. The pin that reads **~0 Ω / beeps** is GND. Typically only one of the four pins does.
4. Sanity check: reverse-probe (meter doesn't care) and confirm the other three pins show open loop or a high, unstable resistance.

If two pins beep, one may be a second ground or a shield stitch — cross-check by measuring the pin-to-pin resistance among all four pins and noting the pattern.

---

## 2. Find VCC (power ON, DC volts)

1. Reassemble/position the board so you can safely probe the header while powered (use hooks or grab the header with a female Dupont connector on a pin; don't let clips bridge two pins).
2. Black probe on GND, red probe on each remaining pin. Record DC volts.
3. Interpretation:
   - **~3.2–3.4 V** → almost certainly the 3.3 V rail = **VCC** (most common).
   - **~1.7–1.9 V** → 1.8 V rail (found on newer/low-power SoCs). This also means the UART logic is **1.8 V**, not 3.3 V.
   - **~4.8–5.2 V** → 5 V rail; this header is probably a *power* header, not a console. Stop and re-identify.
   - **0 V** → not VCC (or the board isn't fully powered).
   - **~3.3 V steady but also on another pin** → that other pin is likely TX (idles high, pulled up).
4. Optional confirmation with the meter in **resistance** mode (power off): the VCC pin usually reads a few hundred Ω to a few kΩ to GND, and the reading *creeps upward* because the meter is charging the nearby decoupling capacitor. TX/RX pins read high/open or show a semiconductor junction.

**Mark GND and VCC now** — with these two known, the remaining two pins are TX and RX.

---

## 3. Separate TX from RX

Voltage alone cannot reliably distinguish them (both idle high or float). Use one of these:

**Method A — boot-log flicker (best multimeter-only method).**
1. Meter in DC volts, black probe on GND.
2. Power-cycle the router and watch pin candidates. A UART **TX** pin transmits the bootloader log, so its average voltage **dips below the idle high** for a fraction of a second (e.g. 3.3 V → 2.9–3.2 V) and may flicker repeatedly. RX only receives, so it stays quiet.
3. The pin that dips/flickers on power-up is **TX** (transmit = board → adapter).

**Method B — trial and error at the terminal (definitive).**
1. Connect the adapter's **RX** to candidate pin A, GND to GND, nothing else.
2. Open a terminal at **115200 8N1** (also try 9600, 38400, 57600), power-cycle the router.
3. Boot garbage/text appearing → pin A is **TX**. No output → swap to pin B.
4. Then wire the adapter's **TX** to the remaining pin, type Enter, and see if you get a prompt/`login`/U-Boot response. That confirms RX.

**Method C — visual aid (optional).** TX/RX traces run toward the SoC (often through a small series resistor or a transistor level-shifter); VCC runs to a capacitor or regulator. Cheap and quick if you can see the copper.

---

## 4. Which voltage to set on the USB-to-UART adapter

**Rule: the adapter's logic level must equal the router's UART logic level — measured in step 2.**

- Router rail = 3.3 V → set the adapter to **3.3 V**.
- Router rail = 1.8 V → set the adapter to **1.8 V** (most common cheap adapters *cannot* do 1.8 V; you need a proper level shifter/adapter).
- If you're not certain, **use a bidirectional 4-channel logic-level shifter** between adapter and router. It costs pennies and removes the single most common way people kill a board.

How to set it:
- **FTDI-style cables** (FT232RL/FT232H): a jumper or slide switch labelled `5V / 3.3V` (on FT232H it's a switch near the VCC pin). Note that on some cables the jumper only selects the *VCC output*, not the logic level — check the silkscreen/datasheet for your specific cable.
- **CP2102 / CH340 / PL2303 "blue pill" modules**: many expose both `3V3` and `5V` pins but run logic at 5 V; some have a level-shifter jumper. Verify with a meter on the adapter's TX pin (idle voltage tells you the logic high level) **before** connecting to the router.
- **Arduino-as-adapter** (`Uno` as USB-TTL): 5 V logic only, unless you use `3.3V` pin *and* the board's regulator/level shifting — on most Unos the 3.3 V pin is power-only, logic stays 5 V. Don't use it directly on a 3.3 V UART.

Practical check: power the adapter alone (no router), meter between its TX pin and its GND → idle reading ≈ the logic high level it uses.

---

## 5. Wiring

Minimum 3 wires, **crossed**:

| Router header | Adapter |
|---|---|
| GND | GND |
| TX (board → adapter) | RXD |
| RX (adapter → board) | TXD |
| VCC | *see below* |

**About the VCC wire — two options:**

- **Leave it disconnected (recommended for a router that's already powered).** Only GND + TX + RX are needed; the router supplies its own reference. This avoids rail conflicts and back-feeding.
- **Connect it** only if you need the adapter to power a *bare* board or to force a common reference. Then the adapter's VCC must be set to exactly the rail voltage, and the adapter must be able to source the current — most USB-TTL adapters deliver only ~30–100 mA, and a router draws 0.3–1 A. It will brown-loop, and you risk the adapter's regulator. **Never connect VCC while the router's own supply is attached unless the voltages are identical** (two regulators fighting on one rail).

Physical tips: keep leads under ~10–15 cm, twist or bundle GND with the signal wires, don't let them run next to the Wi-Fi radio/power section. Ground first, signals last.

---

## 6. Terminal settings and what "success" looks like

- Typical: **115200 8N1, no flow control**. Fallbacks: 9600, 19200, 38400, 57600.
- On power-cycle you should see U-Boot/CFS/Boot-monitor text, then a prompt or `login:`.
- Garbage/random characters → wrong baud rate, not wrong wiring.
- Nothing at all on the correct pin → check GND, try the other baud rates, and confirm the header is really UART.

---

## 7. Mistakes that can damage the router or the adapter

**Kills the SoC / board:**
1. **5 V logic into a 3.3 V (or 1.8 V) UART.** The single most common fatal error. Non-5 V-tolerant pins degrade immediately.
2. **Connecting the adapter's VCC (5 V) to a 3.3 V pin.** Direct rail conflict — cooks the 3.3 V regulator or the SoC.
3. **Reversing pin order** (reading the header backwards) so GND lands on VCC or on a signal pin. Always verify pin 1 orientation, and verify with the meter *after* assembly, before powering.
4. **Probing the wrong header** — a 5 V, 12 V, or battery/LED header mistaken for a 3.3 V console. Measure first.
5. **Back-powering the router through the adapter's TX/RX protection diodes** while the router is unpowered. It partially powers the board, causes latch-up-like states, and can damage pins.
6. **Slipping a probe across VCC and GND** while powered → short, blown trace, dead regulator.
7. **ESD** from handling the SoC pins or the header while dry.

**Damages the adapter:**
8. Trying to power the router from the adapter's 3.3 V/5 V pin (current overload → thermal failure of the regulator).
9. Connecting the adapter's outputs to a pin carrying a voltage higher than its own supply (e.g. a 12 V header) — reverse/current injection through the adapter's pins.

**System-level hazards (not damage to the chip, but real risk):**
10. **Ground reference conflicts.** If the router's PSU is non-isolated, or if you later add a scope whose probe ground is earth-referenced, "GND" can sit at mains potential → shock and instant destruction of the USB adapter (and possibly your PC). Verify the router's supply is isolated (continuity from DC-negative to earth pin of the outlet should be open) before bonding grounds.
11. **Hot-plugging** signal wires while powered — transients can latch up the UART.
12. Long, unshielded leads → corrupted console output (annoying, not damaging).

---

## 8. Condensed checklist

1. Power off → continuity to jack shells/screw holes → **GND**.
2. Power on → DC to GND → **VCC** (expect 3.3 V; note if 1.8 V).
3. Power-cycle → the pin whose voltage dips = **TX**; the other = **RX** (confirm by trial at the terminal).
4. Set adapter logic voltage = measured rail voltage (3.3 V in most cases); verify the adapter's own idle TX high level with the meter first.
5. Wire: GND–GND, TX–RXD, RX–TXD, VCC **optional/unconnected**.
6. Terminal 115200 8N1, power-cycle, read the boot log.
7. If anything is uncertain about levels, insert a bidirectional level shifter — it's the cheapest insurance you'll ever buy.