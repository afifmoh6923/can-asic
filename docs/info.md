<!---
This file is used to generate your project datasheet.
-->

## How it works

A listen-only CAN 2.0A/2.0B receiver. It never drives the bus, so it can safely
sniff an ISOBUS/J1939 network through a transceiver such as the SN65HVD230.

Receive path: 2-FF input synchronizer → bit timing (16 time quanta per bit,
sample point 87.5 %, hard sync on SOF, resync with SJW = 2) → bit de-stuffer →
frame state machine (11- and 29-bit IDs, remote frames, DLC 0–8) with a serial
CRC-15 check and stuff/form error detection. Good frames are stamped with a
24-bit timestamp (1 µs ticks at 16 MHz) taken at SOF and stored in a 2-entry
FIFO. A host microcontroller reads them over SPI mode 0.

Bit rate = f_clk / (16 × (BRP + 1)). Default BRP = 3 → 250 kbit/s at 16 MHz.

### SPI commands (mode 0, MSB first, SCK ≤ clk/8)

The status byte is returned on MISO while the command byte is sent.

| Cmd | Name | Reply |
|---|---|---|
| 0x01 | STATUS | status byte; CS rise clears sticky flags |
| 0x02 | READ_FRAME | 16-byte record; CS rise pops the frame |
| 0x03 | WRITE_BRP | send 1 byte: new BRP |
| 0x04 | READ_BRP | current BRP |

Status: `{overflow, crc_err, stuff_or_form_err, bus_active, fifo_full, count[2:0]}`

Frame record: byte 0 `{IDE, RTR, 0, 0, DLC[3:0]}`, bytes 1–4 ID (big-endian,
right-aligned), bytes 5–7 timestamp, bytes 8–15 data.

## How to test

1. Clock at 16 MHz, reset, idle the CAN_RX pin high.
2. Connect CAN_RX to a transceiver's RXD (or drive it from the RP2040).
3. When IRQ goes high, send `0x02` followed by 16 dummy bytes and read the frame.
4. For 500 kbit/s send `0x03 0x01`; for 125 kbit/s send `0x03 0x07`.

## External hardware

- CAN transceiver (SN65HVD230 or similar, 3.3 V), RXD → ui[0]. Leave its TXD
  pulled high (recessive) because this chip never transmits.
- Host MCU with SPI (e.g. ESP32-S3) on ui[1..3] / uo[0], IRQ on uo[1].
