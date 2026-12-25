Identifying UART pins on an unknown board without a schematic is a standard reverse-engineering task in hardware hacking. However, **precision and caution are critical**, as a single mistake (like shorting GND to VCC) can permanently destroy the board.

Below is a precise, step-by-step practical guide.

### ⚠️ Critical Safety Warnings
1.  **Power Off When Probing:** Never probe with the multimeter while the board is powered on unless you are certain you are measuring voltage. Always power down the board before using the continuity/ohmmeter mode.
2.  **No Shorting:** Do **not** use a multimeter’s continuity mode to test for shorts while the board is powered on. You will create a short circuit.
3.  **Voltage Limits:** Most UART lines operate at 3.3V or 1.8V. **Never** connect a 5V source to a 3.3V UART pin. If you are unsure, assume 3.3V.
4.  **Current Limits:** UART pins are sensitive. Do not force current through them.

---

## Step 1: Visual Inspection & Physical Clues
Before using the multimeter, look for physical clues:
1.  **Header Pins:** Look for a 4-pin or 2-pin header near the main CPU or SoC. Common labels (if present) are `TXD`, `RXD`, `GND`, `VCC` or `3.3V`.
2.  **Silkscreen:** Look for text near the pins. `TX`/`RX` are common. `GND` is often a ground symbol (⏚).
3.  **Location:** UART pins are usually close to the main processor, not near the power input or Ethernet ports.
4.  **Pin Count:**
    *   **2 pins:** Likely TX and RX (GND and VCC are shared elsewhere).
    *   **4 pins:** Likely GND, VCC, TX, RX.
    *   **6 pins:** May include CTS/RTS (flow control), but you only need TX/RX/GND.

---

## Step 2: Identify GND (Ground)
GND is the easiest to find and is essential for a safe reference.

1.  **Power off the board.**
2.  **Set multimeter to Continuity/Resistance mode.**
3.  **Find a known GND point:**
    *   The center pin of a barrel jack (if present).
    *   The ground pin of a USB port (if present).
    *   A large copper pour on the PCB (often labeled GND).
4.  **Probe the unknown pins:**
    *   Touch one probe to the known GND.
    *   Touch the other probe to each unknown pin.
    *   **Result:** The pin that beeps (low resistance, < 1Ω) is **GND**.
    *   *Note:* Some boards have multiple GND pins. Confirm this is GND.

---

## Step 3: Identify VCC (Voltage)
**Do not skip this step.** You must know the voltage level to avoid damaging the board or your USB-to-UART adapter.

1.  **Power off the board.**
2.  **Set multimeter to DC Voltage (20V range).**
3.  **Power on the board** (while keeping the multimeter probes in the GND and unknown pin).
4.  **Probe the unknown pins:**
    *   Keep one probe on the confirmed **GND**.
    *   Touch the other probe to each unknown pin.
    *   **Result:**
        *   **3.3V ± 0.1V:** This is likely **VCC** (or a 3.3V logic pin).
        *   **1.8V ± 0.1V:** This is a 1.8V logic pin (less common for UART, but possible).
        *   **0V:** This pin is not VCC. It could be TX, RX, or an unconnected pin.
        *   **5V:** **STOP!** If you see 5V, this is **not** a standard UART pin. Do not connect your adapter here.
5.  **Label the pin:** Mark the pin with 3.3V/1.8V as **VCC**. Do **not** connect your USB-to-UART adapter’s VCC to this pin unless you are sure the voltage matches your adapter’s output. **Most USB-to-UART adapters output 3.3V or 5V. If the board is 3.3V, you must use a 3.3V adapter or disconnect the VCC pin from the adapter to avoid back-powering.**

---

## Step 4: Identify TX and RX
You have two unknown pins left. One is **TX** (Transmit from board), the other is **RX** (Receive by board).

### Method A: Visual/Logic (Preferred)
1.  **Power off the board.**
2.  **Set multimeter to DC Voltage (20V range).**
3.  **Power on the board.**
4.  **Probe the two remaining pins against GND:**
    *   **TX Pin:** Often sits at a **high logic level (3.3V or 1.8V)** when idle. UART is typically "idle high."
    *   **RX Pin:** Often sits at a **low logic level (0V)** or floats. If it’s connected to a pull-down resistor, it will read 0V. If it’s floating, it may read unstable values or a partial voltage.
    *   **Result:** The pin reading **3.3V/1.8V** is likely **TX**. The pin reading **0V** is likely **RX**.

### Method B: Activity Detection (If both read 0V or are unclear)
1.  **Power on the board.**
2.  **Set multimeter to DC Voltage (20V range).**
3.  **Probe each pin against GND.**
4.  **Trigger activity:**
    *   If the board has a console, type on the keyboard (if connected) or wait for boot messages.
    *   **TX Pin:** Will show **fluctuating voltage** (rapidly switching between 0V and 3.3V) as data is transmitted.
    *   **RX Pin:** Will remain **stable** (0V or 3.3V) unless you are sending data to it.
5.  **Result:** The pin that **fluctuates** is **TX**. The stable one is **RX**.

### Method C: Swap Test (Last Resort)
If you still can’t tell them apart:
1.  Connect your USB-to-UART adapter to your computer.
2.  Connect **GND** to **GND**.
3.  **Do not connect VCC** from the adapter to the board (to avoid voltage conflicts).
4.  Connect the adapter’s **TX** to the board’s **unknown pin A**.
5.  Connect the adapter’s **RX** to the board’s **unknown pin B**.
6.  Open a serial terminal (e.g., `minicom`, `PuTTY`, `screen`).
7.  **Reboot the board.**
8.  **Result:**
    *   If you see boot logs, your connections are correct:
        *   Board **TX** → Adapter **RX**
        *   Board **RX** → Adapter **TX**
    *   If you see **no output**, swap the two data lines (TX↔RX) and reboot again.
    *   **Warning:** If you see garbage characters, the baud rate is wrong (see Step 5).

---

## Step 5: Determine the Baud Rate
You **cannot** determine the baud rate with a multimeter. You must infer it from the output.

### Common Baud Rates for Embedded Systems:
*   **115200** (Most common for modern Linux/Android boards)
*   **9600** (Older systems, modems)
*   **57600** (Less common)
*   **38400** (Older systems)

### How to Find the Correct Baud Rate:
1.  **Start with 115200.**
2.  **Observe the output:**
    *   **Readable text:** You found the correct baud rate.
    *   **Garbage characters** (e.g., `ÿÿÿÿÿ` or random symbols): The baud rate is wrong.
    *   **No output:** The pins might be swapped (TX/RX), or the board is not transmitting (e.g., it’s in a deep sleep or the UART is disabled).
3.  **Try other rates:** If 115200 gives garbage, try 9600, then 57600.
4.  **Check the board’s documentation or SoC datasheet:** The default baud rate is often specified in the hardware manual.

---

## Step 6: Common Mistakes That Can Damage the Board

| Mistake | Consequence | Prevention |
| :--- | :--- | :--- |
| **Shorting GND to VCC** | **Board destruction.** A direct short from 3.3V to GND will overcurrent the voltage regulator, potentially burning out the SoC, capacitors, or traces. | Always identify GND and VCC before connecting anything. Use a multimeter to verify. |
| **Connecting 5V to a 3.3V UART pin** | **SoC damage.** Most 3.3V SoCs are not 5V-tolerant on UART pins. Exceeding the max input voltage can damage the input buffer. | **Always** check the VCC voltage. If the board is 3.3V, use a 3.3V USB-to-UART adapter or **disconnect the VCC pin** from the adapter. |
| **Connecting TX to TX** | **No damage, but no communication.** Both pins are trying to drive the line, causing a conflict. | Ensure **Board TX → Adapter RX** and **Board RX → Adapter TX**. |
| **Forcing current through UART pins** | **Pin damage.** UART pins are designed for low-current signaling, not power delivery. | Never use UART pins to power the board. Use the board’s power input. |
| **Probing with continuity mode while powered** | **Short circuit.** The multimeter’s continuity mode applies a small voltage/current, which can cause a short if the board is powered. | **Always power off** the board before using continuity/resistance mode. |
| **Using the wrong logic level** | **No communication or damage.** If the board is 1.8V and you connect a 3.3V adapter, you may damage the board. | Check the VCC voltage. Match the adapter’s logic level to the board’s logic level. |

---

## Summary Checklist
1.  **Power off.**
2.  **Find GND** (continuity to known GND).
3.  **Find VCC** (DC voltage to GND, expect 3.3V or 1.8V).
4.  **Find TX** (high idle voltage or fluctuating signal).
5.  **Find RX** (low idle voltage or stable signal).
6.  **Connect:**
    *   Board GND → Adapter GND
    *   Board TX → Adapter RX
    *   Board RX → Adapter TX
    *   **Do not connect VCC** from the adapter to the board unless you are sure the voltages match.
7.  **Set baud rate** to 115200, 8N1 (8 data bits, no parity, 1 stop bit).
8.  **Reboot the board** and observe the output.

If you follow these steps carefully, you will safely identify the UART pins and establish a serial connection.