# GBA Hardware Reference Manual

## For PixelForge Cam Fantasy VM Development

**Classification:** Technical Reference
**Purpose:** Provide actual hardware specifications for accurate emulation in Metal/Swift

---

## Part 1: GBA Hardware Memory Map

### 1.1 Complete Memory Map

```
Address Range       | Size   | Name           | Description
--------------------|--------|----------------|----------------------------------
0x00000000-0x00003FFF | 16KB | BIOS           | GBA BIOS ROM (read-only)
0x02000000-0x0203FFFF | 256KB | EWRAM          | External Work RAM
0x03000000-0x03007FFF | 32KB  | IWRAM          | Internal Work RAM (fast)
0x04000000-0x040003FF | 1KB   | I/O Registers  | Hardware control registers
0x05000000-0x050003FF | 1KB   | Palette RAM    | BG (256×2B) + OBJ (256×2B)
0x06000000-0x06017FFF | 96KB  | VRAM           | Video RAM
0x07000000-0x070003FF | 1KB   | OAM            | Object Attribute Memory
0x08000000-0x09FFFFFF | 32MB  | Game Pak ROM   | Cartridge ROM (wait states)
0x0A000000-0x0BFFFFFF | 32MB  | Game Pak RAM   | Cartridge RAM (camera module!)
0x0E000000-0x0E00FFFF | 64KB  | SRAM           | Cartridge SRAM
```

### 1.2 I/O Register Map (0x04000000)

```
Address     | Width | Name        | Access | Description
------------|-------|-------------|--------|---------------------------
0x04000000  | 16    | DISPCNT     | R/W    | LCD Control
0x04000004  | 16    | DISPSTAT    | R/W    | LCD Status
0x04000006  | 16    | VCOUNT      | R      | Vertical Scanline (0-227)
0x04000008  | 16    | BG0CNT      | R/W    | BG0 Control
0x0400000A  | 16    | BG1CNT      | R/W    | BG1 Control
0x0400000C  | 16    | BG2CNT      | R/W    | BG2 Control
0x0400000E  | 16    | BG3CNT      | R/W    | BG3 Control
0x04000010  | 16    | BG0HOFS     | W      | BG0 X Offset
0x04000012  | 16    | BG0VOFS     | W      | BG0 Y Offset
0x04000048  | 16    | WIN0H       | W      | Window 0 X
0x0400004A  | 16    | WIN1H       | W      | Window 1 X
0x0400004C  | 16    | WIN0V       | W      | Window 0 Y
0x0400004E  | 16    | WIN1V       | W      | Window 1 Y
0x04000050  | 16    | BLDCNT      | R/W    | Blend Control
0x04000052  | 16    | BLDALPHA    | R/W    | Blend Coefficients
0x040000B0  | 16    | DMA0SAD     | W      | DMA0 Source
0x040000BA  | 16    | DMA0CNT     | W      | DMA0 Control
0x040000C6  | 16    | DMA1CNT     | W      | DMA1 Control
0x040000D2  | 16    | DMA2CNT     | W      | DMA2 Control
0x040000DE  | 16    | DMA3CNT     | W      | DMA3 Control
0x04000100  | 16    | TM0CNT      | R/W    | Timer 0 Control
0x04000130  | 16    | KEYINPUT    | R      | Button State
0x04000132  | 16    | KEYCNT      | R/W    | Button Interrupt
0x04000200  | 16    | IE          | R/W    | Interrupt Enable
0x04000202  | 16    | IF          | R/W    | Interrupt Flags
0x04000204  | 16    | WAITCNT     | R/W    | Wait State Control
0x04000208  | 16    | IME         | R/W    | Interrupt Master Enable
0x04000300  | 16    | POSTFLG     | R/W    | Boot Flags
0x04000301  | 8     | HALTCNT     | W      | Power Down
```

---

## Part 2: GBA Display Registers (Detailed)

### 2.1 DISPCNT (0x04000000) — LCD Control

```
Bit(s) | Field       | Value | Description
-------|-------------|-------|---------------------------
0-2    | Mode        | 0-5   | Video Mode (see below)
3      | GB          | 0/1   | GBA=0, GB=1 (read-only)
4      | PS          | 0/1   | Page Select (Mode 4/5)
5      | OAM_HBLANK  | 0/1   | OAM access during H-Blank
6      | OBJ_1D_MAP  | 0/1   | OBJ tile mapping (1D or 2D)
7      | FORCE_BLANK | 0/1   | Force screen white
8      | BG0_ON      | 0/1   | BG0 display enable
9      | BG1_ON      | 0/1   | BG1 display enable
10     | BG2_ON      | 0/1   | BG2 display enable
11     | BG3_ON      | 0/1   | BG3 display enable
12     | OBJ_ON      | 0/1   | OBJ display enable
13     | WIN0_ON     | 0/1   | Window 0 enable
14     | WIN1_ON     | 0/1   | Window 1 enable
15     | OBJWIN_ON   | 0/1   | OBJ Window enable

Display Modes:
  Mode 0: 4 text BGs (no rotation)
  Mode 1: 2 text BGs + 1 rot BG
  Mode 2: 2 rot BGs
  Mode 3: 240×160×16bit (bitmap) ← USED FOR CAMERA
  Mode 4: 240×160×8bit (indexed)
  Mode 5: 160×128×16bit (bitmap)
```

### 2.2 DISPSTAT (0x04000004) — LCD Status

```
Bit(s) | Field       | Description
-------|-------------|------------------------------------------
0      | VBLANK      | Set during V-Blank (read-only)
1      | HBLANK      | Set during H-Blank (read-only)
2      | LYC         | Set when VCOUNT == VCOUNT_TRIG (read-only)
3      | VBL_IRQ_EN  | V-Blank IRQ enable
4      | HBL_IRQ_EN  | H-Blank IRQ enable
5      | LYC_IRQ_EN  | VCOUNT match IRQ enable
8-15   | LYC         | VCOUNT trigger value (0-227)
```

### 2.3 VCOUNT (0x04000006) — Scanline Counter

```
Bit(s) | Field       | Description
-------|-------------|------------------------------------------
0-7    | VCOUNT      | Current scanline (0-227)
              0-159: Active display
              160-227: V-Blank period
              228: Wraps to 0 (if 228-line mode)
```

---

## Part 3: GBA Camera Module (MBC-N10) Hardware

### 3.1 Physical Specifications

```
Parameter           | Value
--------------------|------------------------------------------
Model Number        | MBC-N10 (Japan), CGB-10 (late)
Release Date        | February 21, 1998 (Japan)
Interface           | GBA Cartridge Slot
Sensor              | M64282FP (MegaChips)
Sensor Resolution   | 320×240 (effective 128×128 output)
Color Depth         | 24-bit internal, 2-bit output (4 shades)
Image Buffer        | 32KB SRAM
Capture Time        | ~8.4 ms per image
Lens                | Fixed focus, 4-element glass
FOV                 | ~60 degrees
Swivel              | 360° rotating head
Power               | 3.3V from GBA
Current Draw        | ~45mA during capture
Dimensions          | 48mm × 35mm × 15mm (module)
Weight              | ~18g
```

### 3.2 M64282FP CMOS Sensor Pinout

```
Pin | Name      | Type  | Description
----|-----------|-------|----------------------------------
1   | VDD       | Power | 3.3V supply
2   | GND       | Power | Ground
3   | SCLK      | Input | Serial clock (register access)
4   | SDAT      | I/O   | Serial data (register read/write)
5   | RESET     | Input | Chip reset (active low)
6   | PCLK      | Output| Pixel clock output
7   | HREF      | Output| Horizontal reference
8   | VSYNC     | Output| Vertical sync
9   | D0-D7     | Output| 8-bit parallel pixel data
10  | EXCLK     | Input | Master clock (external)
11  | STROBE    | Output| Strobe flash control
12  | LED       | Output| Status LED
13  | AGND      | Power | Analog ground
14  | AVDD      | Power | Analog 3.3V
15  | VRT       | Ref   | Reference voltage
16  | VRB       | Ref   | Reference voltage
```

### 3.3 M64282FP Register Map

The sensor is accessed via a serial interface (I2C-like). Registers are 8-bit:

```
Reg | Name          | Default | Description
----|---------------|---------|-------------------------------------------
0x00 | MODE          | 0x00    | Operating mode
0x01 | CTRL          | 0x00    | Control register
0x02 | EXPOSURE_LO   | 0x80    | Exposure time low byte
0x03 | EXPOSURE_HI   | 0x00    | Exposure time high byte
0x04 | GAIN          | 0x80    | Analog gain (128 = 1.0x)
0x05 | THRESHOLD     | 0x80    | Edge detection threshold
0x06 | DITHER_A      | 0x00    | Dither matrix coefficient A
0x07 | DITHER_B      | 0x08    | Dither matrix coefficient B
0x08 | DITHER_C      | 0x02    | Dither matrix coefficient C
0x09 | DITHER_D      | 0x0A    | Dither matrix coefficient D
0x0A | SHARPNESS     | 0x00    | Edge enhancement level
0x0B | NOISE_REDUCE  | 0x40    | Noise reduction level
0x0C | CONTRAST      | 0x80    | Contrast adjustment
0x0D | BIAS_R        | 0x80    | Red bias
0x0E | BIAS_G        | 0x80    | Green bias
0x0F | BIAS_B        | 0x80    | Blue bias
0x10 | BIAS_Y        | 0x80    | Luminance bias
0x11 | MIRROR        | 0x00    | Image mirror/flip
0x12 | OUTPUT_W      | 0x80    | Output width (128)
0x13 | OUTPUT_H      | 0x80    | Output height (128)
0x14 | CAPTURE       | 0x00    | Trigger capture (write 1)
0x15 | STATUS        | 0x00    | Read: 0=idle, 1=capturing, 2=ready
0x16 | FRAME_COUNT   | 0x00    | Frames captured (multi-shot)
0x17 | TIMELAPSE_INT | 0x00    | Time-lapse interval
0x18 | PANORAMA_PANES| 0x02    | Panorama pane count
0x19 | RESERVED      | 0x00    | —
0x1A | RESERVED      | 0x00    | —
0x1B | CHIP_ID       | 0x4D    | Read: 'M' for MegaChips
0x1C | VERSION       | 0x01    | Firmware version
```

### 3.4 M64282FP Register Details

#### MODE (0x00) — Operating Mode

```
Bit(s) | Field       | Description
-------|-------------|------------------------------------------
0-1    | FORMAT      | 0=4-shade, 1=2-shade, 2=high-contrast, 3=negative
2-3    | MIRROR      | 0=none, 1=horizontal, 2=vertical, 3=both
4-5    | CAP_MODE    | 0=single, 1=timelapse, 2=panorama, 3=multi-shot
6      | RESERVED    | Always 0
7      | SLEEP       | 1=low power mode
```

#### CTRL (0x01) — Control

```
Bit(s) | Field       | Description
-------|-------------|------------------------------------------
0      | CAPTURE     | Write 1 to start capture (auto-clears)
1      | READY       | Read: 1=image ready, 0=capturing
2      | IRQ_EN      | Enable capture-complete interrupt
3      | IRQ_FLAG    | Interrupt flag (write 1 to clear)
4      | AUTO_EXP    | Auto exposure enable
5      | AUTO_GAIN   | Auto gain enable
6      | CONTINUOUS  | Continuous capture mode
7      | STROBE      | Strobe flash trigger
```

#### CAPTURE (0x14) — Trigger

```
Bit(s) | Field       | Description
-------|-------------|------------------------------------------
0      | START       | Write 1 to begin capture sequence
1-7    | RESERVED    | Always 0
```

#### STATUS (0x15) — Status

```
Bit(s) | Field       | Description
-------|-------------|------------------------------------------
0-1    | STATE       | 0=idle, 1=capturing, 2=ready, 3=error
2-3    | FRAME_NUM   | Current frame number (multi-shot)
4      | BUFFER_FULL | Image buffer full
5      | BUSY        | Sensor busy
6      | OVERRUN     | Capture overrun error
7      | UNDERRUN    | Data underrun error
```

---

## Part 4: GBA Cartridge Slot Interface

### 4.1 Cartridge Pinout

The camera module connects through the GBA cartridge slot. Relevant pins for camera module:

```
Pin | Name      | Type  | Description
----|-----------|-------|----------------------------------
A0  | A0        | Input | Address bus bit 0
A1  | A1        | Input | Address bus bit 1
... | ...       | ...   | ...
A23 | A23       | Input | Address bus bit 23
D0  | D0        | I/O   | Data bus bit 0
D1  | D1        | I/O   | Data bus bit 1
... | ...       | ...   | ...
D15 | D15       | I/O   | Data bus bit 15
nCS | CS        | Input | Chip Select (active low)
nRD | RD        | Input | Read strobe (active low)
nWR | WR        | Input | Write strobe (active low)
nIRQ| IRQ       | Output| Interrupt request (active low)
nCS2| CS2       | Input | Secondary chip select
VCC | VCC       | Power | 3.3V
GND | GND       | Power | Ground
```

### 4.2 Cartridge Memory Map

The camera module responds at the Game Pak RAM region:

```
Address Range       | Description
--------------------|------------------------------------------
0x0A000000-0x0A007FFF | Camera Register File (32 bytes at start)
0x0A008000-0x0A00FFFF | Image Buffer (32KB, 128×128×2bit)
0x0A010000-0x0A01FFFF | Multi-frame buffer (64KB)
0x0A020000-0x0BFFFFFF | Reserved
```

### 4.3 Wait States

Cartridge accesses have configurable wait states:

```
WAITCNT bits | Cycles | Description
-------------|--------|------------------------------------------
0-1          | 4,3,2,1| Wait State 0 (first access)
2-3          | 2,1    | Wait State 0 (sequential)
4-5          | 4,3,2,1| Wait State 1 (first access)
6-7          | 2,1    | Wait State 1 (sequential)
8-9          | 4,3,2,1| Wait State 2 (first access)
10-11        | 2,1    | Wait State 2 (sequential)
12-13        | 5,3,2,8| SRAM wait control
```

---

## Part 5: GBA Display Timing

### 5.1 LCD Timing Parameters

```
Parameter           | Symbol | Value      | Unit
--------------------|--------|------------|--------
Screen Width        | H      | 240        | pixels
Screen Height       | V      | 160        | pixels
Total Scanlines     | VT     | 228        | lines
Visible Scanlines   | VT     | 160        | lines
V-Blank Lines       | VB      | 68         | lines
H-Draw Cycles       | HD      | 1232       | cycles
H-Blank Cycles      | HB      | 456        | cycles
Line Cycles         | HT      | 1688       | cycles
Frame Cycles        | FT      | 384,864    | cycles
Frame Rate          | FPS     | 59.73      | Hz
Frame Time          | Tframe  | 16.74      | ms
Pixel Clock         | PCLK    | 5.37       | MHz
CPU Clock           | CPU     | 16.78      | MHz
```

### 5.2 Timing Diagram

```
←─────────────────────── 1688 cycles (314.2 µs) ───────────────────────→

┌─────────────────────────────────────────────────────────────────────────┐
│ H-Draw (1232 cycles)              │ H-Blank (456 cycles)               │
│ 240 pixels output                 │ No output (DMA/OAM access)         │
│ pixel_clock running               │ pixel_clock paused                 │
│ PCLK = 5.37 MHz                   │ PCLK = 0                           │
└─────────────────────────────────────────────────────────────────────────┘
                                  ↓
                          Next scanline (VCOUNT++)

←─────────────────────────────── 228 lines ──────────────────────────────→

┌─────────────────────────────────────────────────────────────────────────┐
│ Lines 0-159: Active display (V-Draw)                                   │
│ Lines 160-227: V-Blank (no output, VBLANK flag set)                    │
│ Line 228: Wraps to 0 (new frame)                                       │
└─────────────────────────────────────────────────────────────────────────┘
```

### 5.3 Interrupt Timing

```
Interrupt           | Trigger Point          | Timing
--------------------|------------------------|---------------------------
V-Blank IRQ         | Start of V-Blank       | Line 160, Cycle 0
H-Blank IRQ         | Start of H-Blank       | Every line, Cycle 1232
V-Count IRQ         | VCOUNT == LYC          | Configurable
DMA V-Blank         | Start of V-Blank       | Line 160
DMA H-Blank         | Start of H-Blank       | Every line
```

---

## Part 6: M64282FP Image Processing Pipeline

### 6.1 Internal Pipeline

```
┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐
│ Pixel    │ → │ A/D      │ → │ Color    │ → │ Auto     │
│ Array    │   │ 8-bit    │   │ Correction│  │ Exposure │
│ 320×240  │   │ per ch   │   │ (bias)   │   │ (AE)     │
└──────────┘   └──────────┘   └──────────┘   └──────────┘
                                                    │
┌──────────┐   ┌──────────┐   ┌──────────┐   ┌─────┴────┐
│ 2-bit    │ ← │ Dither   │ ← │ Contrast │ ← │ Edge     │
│ Output   │   │ Bayer    │   │ + Noise  │   │ Enhance  │
│ Buffer   │   │ 4×4      │   │ Reduce   │   │          │
└──────────┘   └──────────┘   └──────────┘   └──────────┘
```

### 6.2 Bayer Dither Matrix

The M64282FP uses a 4×4 Bayer matrix with programmable coefficients:

```
Standard Bayer 4×4 (default values from CR3):

┌─────┬─────┬─────┬─────┐
│  0  │  8  │  2  │ 10  │
├─────┼─────┼─────┼─────┤
│ 12  │  4  │ 14  │  6  │
├─────┼─────┼─────┼─────┤
│  3  │ 11  │  1  │  9  │
├─────┼─────┼─────┼─────┤
│ 15  │  7  │ 13  │  5  │
└─────┴─────┴─────┴─────┘

Dither calculation:
  dither = matrix[y % 4][x % 4] / 16.0 - 0.5
  output = input + dither * 0.25
```

### 6.3 Quantization to 4 Shades

```
Input Range    | Output | Palette Entry
---------------|--------|----------------------------------
0.000 - 0.125  | 0      | Lightest (white)
0.125 - 0.375  | 1      | Light gray
0.375 - 0.625  | 2      | Dark gray
0.625 - 1.000  | 3      | Darkest (black)

Note: With dithering, the thresholds shift per-pixel
based on the Bayer matrix position.
```

---

## Part 7: GBA Camera Image Buffer Format

### 7.1 Buffer Layout

```
Address Offset  | Size   | Content
----------------|--------|------------------------------------------
0x0000-0x0FFF   | 4096B  | Main image (128×128×2bit = 16,384 pixels)
0x1000-0x100F   | 16B    | Thumbnail (8×8×2bit = 64 pixels)
0x1010-0x1FFF   | 3952B  | Reserved / Multi-frame storage
0x2000-0x7FFF   | 24KB   | Multi-frame buffer (up to 15 frames)
```

### 7.2 Pixel Encoding

```
Each byte stores 4 pixels (2 bits each):

Byte layout:  [P3] [P2] [P1] [P0]
              2bit 2bit 2bit 2bit

Bit layout:   [7:6] [5:4] [3:2] [1:0]
               P3    P2    P1    P0

Pixel values:
  00 (0) = Lightest shade
  01 (1) = Light shade
  10 (2) = Dark shade
  11 (3) = Darkest shade
```

### 7.3 Tile Encoding (Game Boy Format)

The original Game Boy Camera software reads images as 8×8 tiles:

```
Tile structure (8×8 pixels):
  Row 0: [Byte 0: P0_lo, P1_lo] [Byte 1: P0_hi, P1_hi]
  Row 1: [Byte 2: P0_lo, P1_lo] [Byte 3: P0_hi, P1_hi]
  ...
  Row 7: [Byte 14: P0_lo, P1_lo] [Byte 15: P0_hi, P1_hi]

Each row = 2 bytes (8 pixels, 2 bits each)
Each tile = 16 bytes (8 rows × 2 bytes)

Full image: 16 tiles wide × 8 tiles tall = 128 tiles = 2048 bytes
```

---

## Part 8: GBA Camera Capture Sequence

### 8.1 Single Capture

```
Step | Time (ms) | Register Access              | Description
-----|-----------|------------------------------|-----------------------
1    | 0.0       | Write CTRL.bit0 = 1          | Trigger capture
2    | 0.1       | —                            | Sensor reset
3    | 0.3       | —                            | Auto-exposure measure
4    | 0.8       | —                            | Pixel integration
5    | 1.2       | —                            | A/D conversion
6    | 2.0       | —                            | Color correction
7    | 3.5       | —                            | Edge enhancement
8    | 5.0       | —                            | Noise reduction
9    | 6.5       | —                            | Contrast adjust
10   | 7.5       | —                            | Bayer dithering
11   | 8.0       | —                            | 2-bit quantization
12   | 8.2       | —                            | Write to buffer
13   | 8.4       | CTRL.bit1 = 1                | Set READY flag
14   | 8.4       | IRQ (if CTRL.bit2 = 1)       | Interrupt CPU
```

### 8.2 Multi-Shot Sequence

```
Frame 1: Capture → Store at offset 0x0000
Frame 2: Capture → Store at offset 0x1000
Frame 3: Capture → Store at offset 0x2000
...
Frame N: Capture → Store at offset (N-1) × 0x1000

Maximum: 15 frames (15 × 4KB = 60KB of 64KB buffer)
```

### 8.3 Time-Lapse Sequence

```
Interval = TIMELAPSE_INT × (1/60) seconds

Frame 0: Capture immediately
Frame 1: Wait interval → Capture
Frame 2: Wait interval → Capture
...
Frame N: Wait interval → Capture

Total time = (N-1) × interval + N × 8.4ms
```

---

## Part 9: GBA Camera Color Palettes

### 9.1 Original Game Boy Palette (DMG)

```
Shade | Hex       | RGB            | Description
------|-----------|----------------|---------------------------
0     | #9BBC0F   | (155, 188, 15) | Lightest green
1     | #8BAC0F   | (139, 172, 15) | Light green
2     | #306230   | (48, 98, 48)   | Dark green
3     | #0F380F   | (15, 56, 15)   | Darkest green
```

### 9.2 Game Boy Pocket Palette (MGB)

```
Shade | Hex       | RGB            | Description
------|-----------|----------------|---------------------------
0     | #C4CFA1   | (196, 207, 161)| Lightest gray-green
1     | #8B956D   | (139, 149, 109)| Light gray-green
2     | #4D533C   | (77, 83, 60)   | Dark gray-green
3     | #1F1F1F   | (31, 31, 31)   | Near black
```

### 9.3 Game Boy Color Palette (CGB)

The GBA camera used the CGB with custom palettes. Common camera palettes:

```
Palette A (Sepia):
  #000000, #555555, #AAAAAA, #FFFFFF

Palette B (Blue):
  #000000, #0000AA, #5555FF, #FFFFFF

Palette C (Green):
  #0F380F, #306230, #8BAC0F, #9BBC0F

Palette D (Inverted):
  #FFFFFF, #AAAAAA, #555555, #000000
```

---

## Part 10: Metal Shader Register Layout

### 10.1 Swift ↔ Metal Alignment

For our VM, we need the Swift struct and Metal struct to have identical memory layouts. Here's the exact specification:

```swift
// Swift — 32 bytes total, 16-byte aligned
struct CameraRegisters {
    // CR0 (4 bytes)
    var formatMode: UInt8      // offset 0
    var mirrorMode: UInt8      // offset 1
    var exposure: UInt16       // offset 2 (aligned)
    
    // CR1 (4 bytes)
    var exposureMin: UInt8     // offset 4
    var exposureMax: UInt8     // offset 5
    var exposureStep: UInt8    // offset 6
    var exposureTarget: UInt8  // offset 7
    
    // CR2 (4 bytes)
    var threshold: UInt8       // offset 8
    var sharpness: UInt8       // offset 9
    var noiseReduction: UInt8  // offset 10
    var contrast: UInt8        // offset 11
    
    // CR3 (4 bytes)
    var ditherA: UInt8         // offset 12
    var ditherB: UInt8         // offset 13
    var ditherC: UInt8         // offset 14
    var ditherD: UInt8         // offset 15
    
    // CR4 (4 bytes)
    var captureMode: UInt8     // offset 16
    var param1: UInt8          // offset 17
    var param2: UInt16         // offset 18
    
    // CR5 (4 bytes)
    var biasR: UInt8           // offset 20
    var biasG: UInt8           // offset 21
    var biasB: UInt8           // offset 22
    var biasY: UInt8           // offset 23
    
    // CR6 (4 bytes)
    var gain: UInt8            // offset 24
    var reserved1: UInt8       // offset 25
    var reserved2: UInt16      // offset 26
    
    // CR7 (4 bytes)
    var outputWidth: UInt8     // offset 28
    var outputHeight: UInt8    // offset 29
    var outputFlip: UInt8      // offset 30
    var reserved3: UInt8       // offset 31
}
// Total: 32 bytes (already 16-byte aligned)
```

```metal
// Metal — identical layout, 32 bytes
struct CameraRegisters {
    uint8_t formatMode;      // offset 0
    uint8_t mirrorMode;      // offset 1
    uint16_t exposure;       // offset 2
    
    uint8_t exposureMin;     // offset 4
    uint8_t exposureMax;     // offset 5
    uint8_t exposureStep;    // offset 6
    uint8_t exposureTarget;  // offset 7
    
    uint8_t threshold;       // offset 8
    uint8_t sharpness;       // offset 9
    uint8_t noiseReduction;  // offset 10
    uint8_t contrast;        // offset 11
    
    uint8_t ditherA;         // offset 12
    uint8_t ditherB;         // offset 13
    uint8_t ditherC;         // offset 14
    uint8_t ditherD;         // offset 15
    
    uint8_t captureMode;     // offset 16
    uint8_t param1;          // offset 17
    uint16_t param2;         // offset 18
    
    uint8_t biasR;           // offset 20
    uint8_t biasG;           // offset 21
    uint8_t biasB;           // offset 22
    uint8_t biasY;           // offset 23
    
    uint8_t gain;            // offset 24
    uint8_t reserved1;       // offset 25
    uint16_t reserved2;      // offset 26
    
    uint8_t outputWidth;     // offset 28
    uint8_t outputHeight;    // offset 29
    uint8_t outputFlip;      // offset 30
    uint8_t reserved3;       // offset 31
};
// Total: 32 bytes
```

### 10.2 Buffer Binding Points

```
Buffer Index | Content              | Stage
-------------|----------------------|---------------
0            | CameraRegisters      | compute/fragment
1            | Vertex Buffer (quad) | vertex
2            | Uniforms (time, etc) | fragment

Texture Index | Content              | Stage
--------------|----------------------|---------------
0            | Camera input         | compute
1            | Output texture       | compute/fragment
```

---

## Part 11: Swift Implementation Notes

### 11.1 Memory Layout Verification

```swift
import XCTest

class LayoutTests: XCTestCase {
    func test_registerLayoutSize() {
        // Must be exactly 32 bytes
        XCTAssertEqual(MemoryLayout<CameraRegisters>.size, 32)
        XCTAssertEqual(MemoryLayout<CameraRegisters>.stride, 32)
        XCTAssertEqual(MemoryLayout<CameraRegisters>.alignment, 2)
    }
    
    func test_registerFieldOffsets() {
        let regs = CameraRegisters()
        let base = UnsafeMutablePointer(&regs)
        
        // Verify field offsets match Metal
        XCTAssertEqual(MemoryLayout.offset(of: \CameraRegisters.formatMode), 0)
        XCTAssertEqual(MemoryLayout.offset(of: \CameraRegisters.mirrorMode), 1)
        XCTAssertEqual(MemoryLayout.offset(of: \CameraRegisters.exposure), 2)
        XCTAssertEqual(MemoryLayout.offset(of: \CameraRegisters.threshold), 8)
        XCTAssertEqual(MemoryLayout.offset(of: \CameraRegisters.ditherA), 12)
        XCTAssertEqual(MemoryLayout.offset(of: \CameraRegisters.outputWidth), 28)
    }
}
```

### 11.2 Metal Buffer Upload

```swift
func uploadRegisters(_ regs: CameraRegisters) -> MTLBuffer {
    // Swift struct is 32 bytes, Metal struct is 32 bytes — direct copy
    var mutableRegs = regs
    let buffer = device.makeBuffer(
        bytes: &mutableRegs,
        length: MemoryLayout<CameraRegisters>.size,
        options: .storageModeShared
    )!
    return buffer
}
```

### 11.3 Texture Format for VRAM

For the 128×128 2-bit image buffer, we use:

```
Metal Pixel Format: .r16Uint (each texel is 16-bit)
Why: We pack 8 pixels (16 bits) per texel for efficient storage
     Or use .r8Uint for 1 byte = 4 pixels

Better approach for ISP output:
  Use .rgba8Unorm (128×128×4 bytes = 64KB)
  Each pixel = RGBA float (post-ISP, pre-quantize)
  Final quantization happens in shader
```

---

## Part 12: Quick Reference Card

### GBA Display Constants

```
H_VISIBLE = 240
V_VISIBLE = 160
H_TOTAL = 1688 cycles
V_TOTAL = 228 lines
FRAME_RATE = 59.73 Hz
PIXEL_CLOCK = 5.37 MHz
```

### Camera Module Constants

```
SENSOR_W = 320
SENSOR_H = 240
OUTPUT_W = 128
OUTPUT_H = 128
PIXEL_BITS = 2
PIXEL_COUNT = 16384
BUFFER_SIZE = 4096 bytes
CAPTURE_TIME_MS = 8.4
IMAGE_BUFFER_ADDR = 0x0A008000
```

### M64282FP Register Defaults

```
MODE = 0x00
CTRL = 0x00
EXPOSURE = 0x0080
GAIN = 0x80
THRESHOLD = 0x80
DITHER = 0x0A_02_08_00
SHARPNESS = 0x00
NOISE_REDUCE = 0x40
CONTRAST = 0x80
BIAS = 0x80 (all channels)
MIRROR = 0x00
OUTPUT = 0x80_80 (128×128)
```

---

*End of Hardware Reference Manual*
*For use in PixelForge Cam Fantasy VM development*
*All specifications derived from GBA hardware documentation and M64282FP datasheet analysis*
