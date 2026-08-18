//
//  CameraManager.swift
//  GBA Camera Metal Swift
//
//  Manages AVFoundation camera session and photo capture
//

import AVFoundation
import UIKit
import Combine

class CameraManager: NSObject, ObservableObject {
    let session = AVCaptureSession()
    let photoOutput = AVCapturePhotoOutput()
    private var videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "camera.session.queue")
    private let videoQueue = DispatchQueue(label: "camera.video.queue")
    
    @Published var currentFrame: CVPixelBuffer?
    @Published var capturedImage: UIImage?
    
    private var currentEffect: GBAEffect = .classic
    
    override init() {
        super.init()
        setupSession()
    }
    
    private func setupSession() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            
            self.session.beginConfiguration()
            self.session.sessionPreset = .hd1280x720
            
            // Input
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                self.session.commitConfiguration()
                return
            }
            
            if self.session.canAddInput(input) {
                self.session.addInput(input)
            }
            
            // Video output for real-time preview
            self.videoOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            self.videoOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
            self.videoOutput.alwaysDiscardsLateVideoFrames = true
            
            if self.session.canAddOutput(self.videoOutput) {
                self.session.addOutput(self.videoOutput)
            }
            
            // Photo output
            if self.session.canAddOutput(self.photoOutput) {
                self.session.addOutput(self.photoOutput)
            }
            
            self.session.commitConfiguration()
        }
    }
    
    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self = self, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }
    
    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self = self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }
    
    func capturePhoto(effect: GBAEffect) {
        currentEffect = effect
        
        let settings = AVCapturePhotoSettings()
        settings.flashMode = .off
        
        // Capture the current frame for processing
        if let pixelBuffer = currentFrame {
            let image = processPixelBuffer(pixelBuffer, with: effect)
            DispatchQueue.main.async {
                self.capturedImage = image
                self.saveToPhotos(image)
            }
        }
        
        photoOutput.capturePhoto(with: settings, delegate: self)
    }
    
    private func processPixelBuffer(_ pixelBuffer: CVPixelBuffer, with effect: GBAEffect) -> UIImage {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        
        // Apply GBA-style processing
        let context = CIContext()
        
        // Scale down to GBA resolution then back up for pixelation
        let scale: CGFloat = 0.15 // GBA was 240x160, this gives similar feel
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaled = ciImage.transformed(by: transform)
        
        // Scale back up with nearest neighbor (no interpolation)
        let revert = CGAffineTransform(scaleX: 1/scale, y: 1/scale)
        let pixelated = scaled.transformed(by: revert)
        
        // Apply color effect
        let filtered = applyEffect(pixelated, effect: effect)
        
        guard let cgImage = context.createCGImage(filtered, from: filtered.extent) else {
            return UIImage()
        }
        
        return UIImage(cgImage: cgImage)
    }
    
    private func applyEffect(_ image: CIImage, effect: GBAEffect) -> CIImage {
        switch effect {
        case .classic:
            // Sepia-ish green tint (classic GB look)
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(0.0, forKey: kCIInputSaturationKey)
            return filter.outputImage ?? image
            
        case .gbaGreen:
            // GBA SP green tint
            let filter = CIFilter(name: "CIPhotoEffectMono")!
            filter.setValue(image, forKey: kCIInputImageKey)
            return filter.outputImage ?? image
            
        case .nightVision:
            // Green night vision
            let filter = CIFilter(name: "CIColorMatrix")!
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputRVector")
            filter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
            filter.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBVector")
            return filter.outputImage ?? image
            
        case .sunset:
            // Warm sunset tones
            let filter = CIFilter(name: "CIPhotoEffectTransfer")!
            filter.setValue(image, forKey: kCIInputImageKey)
            return filter.outputImage ?? image
            
        case .coolBlue:
            // Cool blue tones
            let filter = CIFilter(name: "CIPhotoEffectTonal")!
            filter.setValue(image, forKey: kCIInputImageKey)
            return filter.outputImage ?? image
        }
    }
    
    private func saveToPhotos(_ image: UIImage) {
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        DispatchQueue.main.async { [weak self] in
            self?.currentFrame = pixelBuffer
        }
    }
}

// MARK: - AVCapturePhotoCaptureDelegate

extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        // Photo capture handled via pixel buffer processing
    }
}
