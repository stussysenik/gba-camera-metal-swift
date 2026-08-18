# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- PixelForge Cam fantasy VM emulating MBC-N10 camera module ISP pipeline
- 8-stage ISP compute shader: exposure, gain, color bias, luminance, contrast, format mode, Bayer dither, quantization
- Type-safe domain model with GBPixel enum, CameraRegisters struct, capture state machine
- ImageBuffer with 2-bit/pixel encoding (128×128 = 4096 bytes)
- Metal render pipeline: ISP compute → display fragment with CRT effects
- SwiftUI frontend with format/mirror selection and capture controls
- Unit tests for all domain types (GBPixel, ImageBuffer, DitherMatrix, state machine)
- Hardware reference documentation (register maps, timing, pinouts)
- Technical specification document (PFC-SPEC-001 Rev 2.0.0)

[Unreleased]: https://github.com/s3nik/gba-camera-metal-swift/compare/v0.0.0...HEAD
