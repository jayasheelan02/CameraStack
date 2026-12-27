import AVFoundation
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var selectedTab = 2
    @State private var enhanceStrength = 0.65

    private var displayedImage: UIImage? {
        switch selectedTab {
        case 0: return camera.originalImage
        case 1: return camera.stackedImage
        default: return camera.enhancedImage
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color.black)

                    if let image = displayedImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                    } else if camera.isAuthorized {
                        CameraPreview(session: camera.session)
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "camera.fill")
                                .font(.largeTitle)
                            Text("Camera permission needed")
                        }
                        .foregroundStyle(.white)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Picker("Result", selection: $selectedTab) {
                    Text("Original").tag(0)
                    Text("Stacked").tag(1)
                    Text("Enhanced").tag(2)
                }
                .pickerStyle(.segmented)
                .disabled(camera.enhancedImage == nil)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Enhance strength")
                        Spacer()
                        Text("\(Int(enhanceStrength * 100))%")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $enhanceStrength, in: 0...1) { editing in
                        if !editing {
                            camera.applyEnhanceStrength(enhanceStrength)
                        }
                    }
                    .disabled(camera.stackedImage == nil)
                }

                Text(camera.statusText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Button {
                        camera.captureStack(frameCount: 8)
                    } label: {
                        Label(camera.isCapturing ? "Capturing..." : "Night Stack", systemImage: "camera.aperture")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!camera.isAuthorized || camera.isCapturing)

                    Button {
                        camera.save(displayedImage)
                    } label: {
                        Label("Save", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(displayedImage == nil)
                }
            }
            .padding()
            .navigationTitle("CameraStack")
            .onAppear {
                camera.start()
            }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.previewLayer.session = session
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}
