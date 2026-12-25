Only do this on boards you own or are authorized to test. If the router is plugged into mains or you’re unsure of the supply architecture, stop and get it checked by a qualified technician.

Practical sequence:

- Power off and unplug the router. Remove/avoid warm components and work on a grounded mat.

1) Identify the likely serial path
- Look for UART-related labels/silkscreen such as UART, RX, TX, TTL, FTDI, USB-UART, test points, or a small connector.
- Look for a UART chip/bridge (e.g., FTDI/CP210x/CH340-style part, or an SoC pad/ball group). On many home routers, UART is brought out to a test pad or header, but it is not guaranteed.
- Trace likely lines from the UART chip/header toward pins using the board layout or known component references. Use a multimeter continuity mode only with the board unpowered; never continuity-test live circuits.

2) GND
- GND is the safest reference. Look for an exposed ground pad, ground pour, or the “ground” pin on a 3-/4-pin serial header. Verify continuity to a broad ground area and to the board’s exposed ground features.
- Do not assume GND by color alone; confirm by continuity to a clearly marked ground area.

3) TX/RX
- Physically: TX is transmit from the device/SoC toward the external adapter; RX is receive into the device. On the board, trace the net connected to the UART chip’s TX output and RX input, then note which external pad/pin carries those nets.
- In continuity/resistance mode, compare the suspected pins: one net should be connected to the UART TX output, another to the UART RX input. You may need to identify the chip’s pinout from its marking.
- Quick functional test: connect the board’s suspected TX to an adapter’s RX and the suspected RX to the adapter’s TX. Do not connect TX to TX or RX to RX.

4) VCC / logic level
- Do not apply VCC from your meter or adapter unless the level is confirmed. Many boards use 3.3 V or 1.8 V; some may not have an exposed VCC pin.
- With the board off, check for visible supply rails but be cautious: pin voltage readings on an unknown board can be misleading. If a VCC pin is clearly marked and you can independently verify the expected level (documentation, schematic, markings, or measured rail pin), only then connect a matching supply/adapter.
- Prefer adapters with level control and documented logic levels. Never connect a 5 V USB-serial adapter to a 1.8 V/3.3 V UART without proper level shifting.

5) Baud rate
- A multimeter cannot reliably “tell” you the baud rate. It measures voltage/resistance/continuity, not protocol timing.
- Try common rates: 115200, 57600, 38400, 19200, 9600, 8N1. If the device is a recent consumer router, 115200 is common, but treat that as a starting hypothesis.
- Confirm by observing clean, sensible console output over time. If nothing appears, swap only the baud rate, not the connections. Do not force a connection or brute-force many voltages to “find” the signal.
- If you have a USB-serial adapter with auto-detect or an oscilloscope, use it carefully to measure the TX line idle/activity. Be cautious with probes: keep tips isolated and avoid probing unverified rails.

Common damaging mistakes:
- Applying unknown voltage to TX/RX or VCC.
- Using a 5 V adapter directly on a 3.3 V/1.8 V/1.2 V rail.
- Connecting TX to TX or RX to RX.
- Continuity-testing or resistance-testing with the board powered.
- Shorting pins with the multimeter test leads.
- Probing mains/DC-in side or non-signal traces.
- Assuming baud, voltage, or pin order from silkscreen alone.
- Using a generic adapter with “auto” logic instead of one matching the board’s confirmed level.

If you cannot verify the level and pin order with documentation or clear markings, stop. On unknown consumer hardware, UART pins may be inaccessible, unpopulated, or tied to sensitive rails; forcing the connection can damage the board or void recovery paths.