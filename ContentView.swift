

import SwiftUI
import AVFoundation
import CoreML
import Vision
import Combine

struct ContentView: View {
    @StateObject private var modelManager = YOLOViewModel()

    var body: some View {
        ZStack {
            CameraPreview(session: modelManager.captureSession)
                .edgesIgnoringSafeArea(.all)

            VStack {
                Spacer()
                Text(modelManager.currentInstruction)
                    .font(.headline)
                    .padding()
                    .background(Color.black.opacity(0.7))
                    .foregroundColor(.white)
                    .cornerRadius(12)
                    .padding(.bottom, 40)
            }
        }
        .onAppear {
            modelManager.checkPermissionsAndSetup()
        }
    }
}

final class YOLOViewModel: NSObject, ObservableObject {
    let captureSession = AVCaptureSession()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    
    @Published var currentInstruction: String = "Инициализация камеры..."
    
    private var request: VNCoreMLRequest?
    private let synthesizer = AVSpeechSynthesizer()
    
    private var isSpeaking = false
    private var lastSpeechTime: Date = .distantPast
    private var currentDelay: TimeInterval = 3.0

    override init() {
        super.init()
        setupAudioSession()
        setupYOLOModel()
        synthesizer.delegate = self
    }

    
    private func setupAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Ошибка настройки аудио: \(error)")
        }
    }

    func checkPermissionsAndSetup() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            self.setupCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    DispatchQueue.main.async { self.setupCamera() }
                }
            }
        default:
            break
        }
    }

    private func setupYOLOModel() {
        do {
            let config = MLModelConfiguration()
            let yoloModel = try yolo11s(configuration: config).model
            let visionModel = try VNCoreMLModel(for: yoloModel)
            
            request = VNCoreMLRequest(model: visionModel) { [weak self] request, error in
                self?.handleDetections(request: request, error: error)
            }
            request?.imageCropAndScaleOption = .scaleFill
        } catch {
            print("Ошибка загрузки модели: \(error)")
            DispatchQueue.main.async {
                self.currentInstruction = "Ошибка модели: \(error.localizedDescription)"
            }
        }
    }

    private func setupCamera() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .high

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else {
            captureSession.commitConfiguration()
            return
        }

        if captureSession.canAddInput(input) {
            captureSession.addInput(input)
        }

        if captureSession.canAddOutput(videoDataOutput) {
            captureSession.addOutput(videoDataOutput)
            
            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            videoDataOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
        }

        captureSession.commitConfiguration()
        
        DispatchQueue.global(qos: .userInitiated).async {
            self.captureSession.startRunning()
        }
    }

    private func handleDetections(request: VNRequest, error: Error?) {
        
        let allResults = request.results as? [VNRecognizedObjectObservation] ?? []
        let confidentResults = allResults.filter { $0.confidence > 0.4 }

        guard let bestResult = confidentResults.first else {
            DispatchQueue.main.async {
                self.currentInstruction = "Путь свободен"
                self.speakIfNeeded(text: "Путь свободен", delay: 4.0, priority: false)
            }
            return
        }

        let box = bestResult.boundingBox
        let label = bestResult.labels.first?.identifier ?? "объект"
        let translatedLabel = translateLabel(label)

        let w = box.width
        let xCenter = box.midX
        let spaceLeft = box.minX
        let spaceRight = 1.0 - box.maxX

        var textToSpeak = ""
        var priority = false

        if w > 0.65 {
            currentDelay = 2.0
            priority = true
            if spaceLeft > spaceRight {
                textToSpeak = "Впереди \(translatedLabel), возьмите левее"
            } else {
                textToSpeak = "Впереди \(translatedLabel), возьмите правее"
            }
        } else {
            if w > 0.5 { currentDelay = 2.5 }
            else if w > 0.3 { currentDelay = 3.0 }
            else { currentDelay = 3.5 }

            if (0.33...0.66).contains(xCenter) {
                if spaceLeft > spaceRight {
                    textToSpeak = "\(translatedLabel) по центру. Обойдите с левой стороны"
                } else {
                    textToSpeak = "\(translatedLabel) по центру. Обойдите с правой стороны"
                }
            } else if xCenter < 0.33 {
                textToSpeak = "\(translatedLabel) слева, путь правее"
            } else {
                textToSpeak = "\(translatedLabel) справа, путь левее"
            }
        }

        DispatchQueue.main.async {
            self.currentInstruction = textToSpeak
            self.speakIfNeeded(text: textToSpeak, delay: self.currentDelay, priority: priority)
        }
    }

    private func speakIfNeeded(text: String, delay: TimeInterval, priority: Bool) {
        if isSpeaking && !priority { return }
        if Date().timeIntervalSince(lastSpeechTime) < delay && !priority { return }

        if priority && synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ru-RU")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    private func translateLabel(_ english: String) -> String {
        let dictionary = [
            "person": "человек", "dog": "собака", "cat": "кошка", "horse": "лошадь",
            "car": "машина", "bicycle": "велосипед", "motorcycle": "мотоцикл",
            "bus": "автобус", "truck": "грузовик", "chair": "стул", "bottle": "бутылка"
        ]
        return dictionary[english.lowercased()] ?? english
    }
}

extension YOLOViewModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer), let request = request else { return }
        
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        try? handler.perform([request])
    }
}

class VideoPreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }
    
    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        return layer as! AVCaptureVideoPreviewLayer
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> VideoPreviewView {
        let view = VideoPreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: VideoPreviewView, context: Context) {}
}

extension YOLOViewModel: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            self.isSpeaking = false
            self.lastSpeechTime = Date()
        }
    }
}
