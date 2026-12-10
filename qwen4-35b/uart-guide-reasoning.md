The user asks a technical electronics question: identifying a 4-pin unlabeled UART header on a broadband router with a multimeter only, choosing voltage levels for USB-to-UART adapter, wiring, and avoiding damage. This is legitimate — serial console recovery of a router is common (e.g., OpenWrt flashing). Not a security issue — it's their own device. Provide thorough practical guidance.

Let me write a detailed step-by-step answer.

Key content:

1. Safety/prep: ESD, don't power via both USB adapter and router simultaneously (or at least be careful about back-powering), work on a non-conductive surface, discharge yourself.

2. Identify pin 1 / orientation: look for silkscreen marks, square/rectangular pad, triangle, bevel, "TX" text, keying. Often pin 1 is marked by a square pad or a small triangle/dot; on some boards, pin 1 is nearest a certain edge, or the header row is aligned with the ethernet port / antenna / capacitor C1 / chip pin 1 dot.

3. Finding GND with multimeter in continuity/diode mode:
- Power off, discharge caps. Set meter to continuity/Ω.
- One probe on a big metal shield can (RF shield) solder joint, USB port shell, connector shield, screw hole, or the negative side of a large electrolytic capacitor.
- Probe each pin; the one that beeps (~0 Ω) is GND. Usually more than one pin is GND; if two pins are GND, it's likely TX/RX/VCC pattern of 4 pins... Actually typical 4-pin: VCC, TX, RX, GND.
- Caveat: some headers include GND on two pins. If more than one is GND, look for the one adjacent...

4. Finding VCC:
- Power the router on (carefully, don't short anything). Set meter to DC volts, black probe on GND pin, red probe on other pins.
- The pin showing a steady DC voltage that matches a known rail (1.8 V, 3.3 V, 5 V) is VCC. Common rails: 3.3 V most common; some older routers 5 V; some serial headers are 1.8 V (especially newer SoCs like some Broadcom/MTK... actually 1.8 V logic exists on some).
- Voltage should be stable, not fluctuating. A pin showing 0.7–0.8 V could be a diode drop or through a resistor.
- Note: some routers power the UART header from a switched rail; if 0 V, check if it appears when board is running.

5. Distinguishing TX from RX — this is the hard part with only a multimeter. Methods:

Method A: Logic level/idle & activity. Set meter to DC volts (or better, min/max, or DC mV range for slow signals) on each candidate pin with respect to GND, board powered.
- Idle UART TX sits HIGH at the rail voltage (3.3 V) most of the time — actually with no traffic it's constant high. Idle RX also high (pulled up), but RX has an internal pull-up in the SoC too, so it also reads ~3.3 V. So both read high when idle. Hmm.
- The distinguishing feature: TX toggles when the boot log prints. But you need a load to see activity. Trick: put meter in DC mV range and observe a slight dip/averaging when the router boots (activity). Or observe the average voltage change between quiet state and during boot.
- Better trick: connect a small load. But we only have a multimeter...

Method B: Use the multimeter as a "logic probe" via DC volts with the meter's low input impedance? Not really.

Method C: The classic trick — momentarily pull the pin low through a resistor and see if the router changes behavior. That's not multimeter-only though; the user says "using only a multimeter". But we can suggest using the adapter later.

Method D: Series diode/voltage-drop method: A UART TX idle-high pin, if you connect the adapter's RX... no.

Method E: Measure with the adapter connected in reverse and then correct. Practical approach: connect adapter's RX to candidate pin A and TX to candidate B, power up, open terminal, see if garbled/nothing, then swap. This is the practical way — "trial and error is safe as long as voltage levels match and you don't connect VCC." Actually cross-wiring TX/RX is harmless. So the safe approach: identify GND and VCC (or don't even connect VCC), then guess TX/RX; if no output, swap the two.

Method F: Multimeter-based TX detection: With board powered and meter on DC volts between pin and GND:
- TX pin (SoC output, push-pull): reads exactly rail voltage when idle.
- RX pin (SoC input, typically with pull-up to rail, often through a series resistor): also reads rail voltage.
Difference: On some boards RX line is pulled up to a different rail or has a series resistor to a test point. Not reliable.

Method G: Look at the pin voltage during boot with meter on DC mV: TX will show fluctuating average (e.g., 3.05 V) due to boot chatter; RX stays steady at 3.3 V. This works if there's any traffic. Also, if the router is in a boot loop or has a status LED blinking tied to output, TX shows activity.

Method H: Use the multimeter's diode/continuity to check for series resistors — TX often has a small series resistor (0–1 kΩ) or is directly connected; RX might have a pull-up resistor. Measure resistance from pin to GND with power off: RX typically shows a few kΩ to rail (via pull-up) — but in-circuit resistance measurements to rail are unreliable due to parallel paths. Actually measuring resistance from pin to a rail is not possible with meter easily. But you can measure resistance between the two candidate pins: a pull-up to VCC would show R + parallel stuff. Hmm.

Method I: Identify by tracing to the SoC. If the SoC has a known pinout (e.g., find chip part number, look up datasheet, find UART pins). That's not multimeter-only but is the definitive method. Worth mentioning as the "if all else fails."

Method J: A neat multimeter-only trick: put the meter in DC current (mA) mode? No, dangerous.

Method K: Use the meter to detect the transmit activity by briefly shorting... no.

Actually there's a good multimeter-only trick: Set meter to DC volts and put the probes across the candidate pin and GND. Then, while monitoring, reset the router and watch. TX will show a burst of activity (average voltage drop) during bootloader output. RX will not (unless something drives it). Also, you can send data: if you have the adapter later.

Another: With the meter on the 200 mV or 2 V DC range, AC-coupled? Meters on DC range show average.

Also: TX pin of a UART that is idle high will read ~3.3 V; RX with pull-up also 3.3 V. But if the router's console is disabled/floating, the RX may read a different voltage.

I should be honest: with only a multimeter you can reliably find GND and VCC and the logic voltage; distinguishing TX from RX reliably is not always possible, but here are the practical methods and then the empirical swap.

6. Voltage selection for USB-TTL adapter:
- Must match the logic voltage: 3.3 V most likely. Some routers are 1.8 V (need level shifter or adapter with 1.8 V setting — e.g., FTDI/CP2102 boards with VIO jumper, or a USB-UART with selectable VCC). Many adapters (CP2102, CH340) have a VCC-O selector 5V/3.3V which only sets the adapter's TX/RX output levels and the VCC pin output; note that on many cheap adapters the 3.3V pin output is weak (via a regulator rated ~100 mA or even just a resistor divider on some clones) — better not to power the router from the adapter.
- Set adapter to 3.3 V logic level if router is 3.3 V; 5 V logic will likely damage a 3.3 V SoC UART pin unless the pin is 5 V tolerant (check datasheet).
- If router is 1.8 V, do NOT use 3.3 V TX directly — need a bidirectional level shifter.

7. Wiring:
- Adapter GND → header GND (common ground required).
- Adapter TXD → router RX.
- Adapter RXD → router TX.
- VCC: leave unconnected (router self-powered) unless you want to power something small; never connect VCC if unsure and never feed 5 V into a 3.3 V board.
- If you must use VCC from adapter: only if the adapter's 3.3 V regulator can supply the router (it can't — routers draw hundreds of mA to amps). So don't.
- Terminal settings: typically 3.3 V, 115200 8N1 (some routers 57600, 38400, 9600, 19200, 15200... e.g., some use 57600). Try 115200 first, then 57600/38400/9600.

8. Boot and observe: short the adapter's TX to... no. Test loopback: disconnect adapter from router, short TX to RX on adapter, type — should echo. Good sanity check.

9. Mistakes that cause damage:
- Reversing VCC and GND → reverse polarity, blows regulator/caps.
- Connecting 5 V logic TX into a 3.3 V RX pin → exceeds absolute max ratings, damages SoC pin (sometimes just the pin, sometimes the whole chip).
- Connecting the adapter's 5 V VCC into a 3.3 V rail → same.
- Feeding back into a board that is powered while the adapter is unpowered → current flows through the adapter's protection diodes into adapter's VCC rail; can damage adapter or cause latch-up. Rule: power router first or ensure common ground established, and never have signal lines driven when adapter unpowered. Some adapters have this problem.
- Ground loop / no common ground → floating, garbage, or excessive current through ESD diodes.
- Shorting TX/RX to VCC or GND with a probe slip; the header pins are 2.54 mm or 1.27 mm and easy to bridge.
- Using a multimeter probe while powered and slipping across two pins.
- Static electricity (ESD) — touch a grounded metal object; not a huge risk with a plastic router but possible.
- Using the multimeter in current mode across VCC-GND → short circuit, blows fuse in meter and possibly the router's supply.
- Connecting the adapter's VCC while the router has its own PSU → two sources fighting.
- Hot-plugging while powered can cause arcs; also plugging/unplugging USB while lines connected can send spikes.
- Also: some headers aren't UART at all — could be JTAG, I2C, an LED header, or a proprietary programming header (e.g., some Broadcom boards). Measuring 3.3 V and 0 V doesn't guarantee UART. Signs: two pins with identical idle voltage.
- Also note: some routers put 5 V on the "VCC" pin as a power-out for something else.
- Also: the pin marked with a dot could be pin 1 which might be VCC or TX depending on convention — no universal standard for 4-pin.
- Grounding: don't connect adapter GND to earth-grounded mains equipment in a way that creates a loop... usually fine.
- Don't exceed pin current — series resistors usually protect somewhat.

10. Practical extras: how to find the bootloader log; if you see garbage, baud rate mismatch; if you see nothing, check TX/RX swap, check that console isn't disabled.

Also mention: measuring voltage while the meter is on the wrong range; use DC V range with 10x... no.

Also: identifying GND with power on by measuring voltage between each pin and a known ground (metal shield) — even easier and safer than continuity with power on (never do continuity/ohms on a powered board).

Let me also mention the "diode mode" method for finding the UART TX idle: not needed.

One more multimeter technique to distinguish TX from RX: the "boot chatter average" trick. And the "connect adapter and see if typing causes change" — but that's using the adapter, which they have.

Another distinguishing trick using only the multimeter: momentarily short... no, dangerous.

A good one: Set meter to DC volts, probe candidate pins. Then reset the router while watching. During the boot, the TX line will show a voltage that dips below the rail (e.g., 2.9–3.2 V) as bytes are sent. The RX line stays pinned at the rail (unless the router's own TX is what you're probing). Actually careful: the SoC's RX pin during boot is idle high. So the dipping pin = TX. Good. But if the console outputs nothing, both stay high. Then use the "type into adapter" test after wiring.

Also: another approach — check if the pin is driven: with the router powered, measure resistance/voltage... Actually a nice test: put the meter in DC mV across the pin and GND, then note the reading; then briefly... no.

Another practical trick: If you can find the SoC part number (e.g., MT7621, MT7620, QCA9531, BCM5357), look up the datasheet pinout, find the UART TX/RX pins, and then use the meter in continuity mode (power off) between header pins and... you can't reach SoC pins easily. But you could check for series resistors.

Also mention: on many boards the header pins go through 0 Ω resistors or series resistors near the SoC; the RX pin may have a pull-up resistor visible near the header.

Also mention: if the header has only 3 pins + keying... not relevant.

I should also mention the risk of the router being on and probing: use fine tips, don't slip.

Let me also give expected values: 3.3 V rail → idle pins ~3.3 V; 1.8 V → 1.8 V.

Also: some routers have VCC on the header at 3.3 V but the header is actually a "JTAG" or "SPI" header. Check for 4 pins: UART headers are usually TX, RX, GND, VCC. If you find two GND pins and only 3 distinct...

Also worth: the ordering convention often is [VCC] [TX] [RX] [GND] or [GND] [TX] [RX] [VCC] or [RX] [TX] [GND] [VCC]. Not standardized.

Formatting: Use headings, numbered steps, a table maybe for wiring and for typical mistakes. Should be reasonably detailed but not bloated. This is a technical how-to; moderate-to-long answer with structure is appropriate. Let me aim for a well-organized ~900-1300 words.

Let me draft.

Sections:
0. Before you start (what you need, safety)
1. Step 1 — find GND
2. Step 2 — find VCC and measure the logic voltage
3. Step 3 — tell TX from RX
4. Step 4 — set the adapter voltage
5. Step 5 — wiring
6. Step 6 — first connection & sanity checks
7. Mistakes that damage things (table or list)
8. If it doesn't work

Include caveat about 1.8 V and level shifting, and about not powering the router from the adapter.

Let me write it.

One more detail on the "TX dips during boot" method: use DC volts range; on a 20 V range with 3.3 V signal you'd see 3.28 etc. Resolution is 10 mV, might be enough to see chatter. Better to use a lower range if the meter allows (e.g., 2000 mV won't work for 3.3 V; some meters have 6 V range). Actually many DMMs' 2000 mV range will overload at 3.3 V. So use a range above 3.3 V. Note that average voltage change might be tens of mV — visible. Good.

Also mention: if the router has a status LED that blinks during boot and the TX line is idle high, chatter appears.

Also mention alternative: after wiring the adapter, if you type and press Enter and see nothing, swap TX/RX. That is safe.

Also mention: never connect adapter VCC unless you've verified; and if you do connect it, ensure the router's own supply and the adapter don't fight — actually connecting adapter 3.3V out to router 3.3V rail while router is powered is generally bad (back-feeding). Recommend leaving VCC unconnected.

Damage list:
1. 5V logic into 3.3V pin.
2. VCC↔GND reversed.
3. Feeding VCC into a powered board / two supplies.
4. No common ground / connecting ground later or via a long thin wire while powered.
5. Signal driven while router unpowered or adapter unplugged while router powered (back-powering through ESD diodes) — can latch up SoC or damage adapter.
6. Probe slip shorting VCC to an adjacent pin.
7. Multimeter in current/ohms mode across the rail.
8. Exceeding adapter's absolute max on inputs (e.g., 5.5 V tolerant? CP2102 pins are 5 V tolerant on VIO... actually many adapters' RX pins aren't 5 V tolerant when VIO=3.3). If router is 5 V UART and adapter set to 3.3 V, the adapter's RX can be damaged. Mention.
9. Hot plugging / ESD.
10. Assuming the header is UART when it's JTAG/other and shorting something.

Also: don't apply the adapter's VCC to power the router (current limit).

Write it now. Use headings and numbered steps, a couple of short tables. Keep formatting clean.
