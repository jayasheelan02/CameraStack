import AVFoundation
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var selectedTab = 2
    @State private var enhanceStrength = 0.72
    @State private var selectedMode = "Night Stack"
    @State private var zoom: CGFloat = 1
    @State private var comparePosition: CGFloat = 0.55
    @State private var showCompare = false

    private let modes = ["Night Stack", "Precision", "Creative"]
    private let accent = LinearGradient(
        colors: [Color(red: 0.55, green: 0.30, blue: 1.0),
                 Color(red: 0.10, green: 0.75, blue: 1.0)],
        startPoint: .leading,
        endPoint: .trailing
    )

    private var displayedImage: UIImage? {
        switch selectedTab {
        case 0: return camera.originalImage
        case 1: return camera.stackedImage
        default: return camera.enhancedImage
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            previewLayer
                .ignoresSafeArea()

            LinearGradient(
                colors: [.black.opacity(0.55), .clear, .clear, .black.opacity(0.82)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 14) {
                topBar
                Spacer()

                if camera.isCapturing {
                    processingCard
                }

                if camera.enhancedImage != nil && !camera.isCapturing {
                    resultPanel
                }

                modePills
                zoomPills
                captureBar
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            camera.start()
        }
    }

    @ViewBuilder
    private var previewLayer: some View {
        if showCompare,
           let original = camera.originalImage,
           let enhanced = camera.enhancedImage {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Image(uiImage: enhanced)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()

                    Image(uiImage: original)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .mask(alignment: .leading) {
                            Rectangle()
                                .frame(width: geo.size.width * comparePosition)
                        }

                    Rectangle()
                        .fill(.white.opacity(0.9))
                        .frame(width: 2)
                        .offset(x: geo.size.width * comparePosition)

                    VStack {
                        HStack {
                            compareLabel("Before")
                            Spacer()
                            compareLabel("After")
                        }
                        Spacer()
                    }
                    .padding(.top, 74)
                    .padding(.horizontal, 18)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            comparePosition = min(max(value.location.x / geo.size.width, 0.05), 0.95)
                        }
                )
            }
        } else if let image = displayedImage, camera.enhancedImage != nil {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .clipped()
        } else if camera.isAuthorized {
            CameraPreview(session: camera.session)
        } else {
            VStack(spacing: 14) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 44))
                Text("Camera permission needed")
                    .font(.headline)
                Text("Enable camera access in Settings to use CameraStack.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
            .padding(28)
        }
    }

    private func compareLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.black.opacity(0.45), in: Capsule())
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            topIcon("bolt.slash.fill")
            Spacer()
            HStack(spacing: 7) {
                Image(systemName: "square.stack.3d.up.fill")
                Text("CameraStack")
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.black.opacity(0.42), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14)))
            Spacer()
            topIcon("gearshape.fill")
        }
    }

    private func topIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(.black.opacity(0.42), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.14)))
    }

    private var processingCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.14), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: 0.68)
                    .stroke(accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 4) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.title2)
                    Text("8 frames")
                        .font(.headline)
                }
                .foregroundStyle(.white)
            }
            .frame(width: 132, height: 132)

            Text(camera.statusText)
                .font(.headline)
                .foregroundStyle(.white)
            Text("Aligning frames • Enhancing detail")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.68))
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.13))
        )
    }

    private var resultPanel: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                resultTab("Original", tag: 0)
                resultTab("Stacked", tag: 1)
                resultTab("Enhanced", tag: 2)
            }
            .padding(5)
            .background(.white.opacity(0.08), in: Capsule())

            VStack(spacing: 8) {
                HStack {
                    Text("Enhance Strength")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int(enhanceStrength * 100))")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(accent, in: Capsule())
                }
                Slider(value: $enhanceStrength, in: 0...1) { editing in
                    if !editing {
                        camera.applyEnhanceStrength(enhanceStrength)
                    }
                }
                .tint(Color(red: 0.35, green: 0.65, blue: 1.0))

                HStack {
                    Text("Natural")
                    Spacer()
                    Text("Vivid")
                }
                .font(.caption)
                .foregroundStyle(.white.opacity(0.62))
            }

            HStack(spacing: 10) {
                Button {
                    showCompare.toggle()
                } label: {
                    Label(showCompare ? "Hide Compare" : "Compare", systemImage: "rectangle.split.2x1")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(.white.opacity(0.10), in: Capsule())
                }

                Button {
                    camera.save(displayedImage)
                } label: {
                    Label("Save", systemImage: "arrow.down.to.line")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(accent, in: Capsule())
                }
            }
            .foregroundStyle(.white)

            Text(camera.statusText)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.62))
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.13))
        )
    }

    private func resultTab(_ title: String, tag: Int) -> some View {
        Button {
            selectedTab = tag
            showCompare = false
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background {
                    if selectedTab == tag && !showCompare {
                        Capsule().fill(accent)
                    }
                }
        }
    }

    private var modePills: some View {
        HStack(spacing: 6) {
            ForEach(modes, id: \.self) { mode in
                Button {
                    selectedMode = mode
                    switch mode {
                    case "Precision":
                        enhanceStrength = 0.45
                    case "Creative":
                        enhanceStrength = 0.9
                    default:
                        enhanceStrength = 0.72
                    }
                    camera.applyEnhanceStrength(enhanceStrength)
                } label: {
                    HStack(spacing: 6) {
                        if mode == "Night Stack" {
                            Image(systemName: "moon.fill")
                        }
                        Text(mode)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .background {
                        if selectedMode == mode {
                            Capsule().fill(accent)
                        }
                    }
                }
            }
        }
        .padding(5)
        .background(.black.opacity(0.48), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.13)))
    }

    private var zoomPills: some View {
        HStack(spacing: 4) {
            ForEach([CGFloat(1), 2, 3], id: \.self) { value in
                Button {
                    zoom = value
                    camera.setZoom(value)
                } label: {
                    Text("\(Int(value))x")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 38)
                        .background {
                            if zoom == value {
                                Circle().fill(.white.opacity(0.20))
                                    .overlay(Circle().stroke(.white.opacity(0.75), lineWidth: 1.5))
                            }
                        }
                }
            }
        }
        .padding(5)
        .background(.black.opacity(0.42), in: Capsule())
    }

    private var captureBar: some View {
        HStack {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(0.14))
                    .frame(width: 54, height: 54)
                if let image = camera.enhancedImage ?? camera.originalImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Image(systemName: "photo.on.rectangle")
                        .foregroundStyle(.white)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.white.opacity(0.35))
            )

            Spacer()

            Button {
                showCompare = false
                selectedTab = 2
                camera.captureStack(frameCount: 8)
            } label: {
                ZStack {
                    Circle()
                        .stroke(.white, lineWidth: 5)
                        .frame(width: 82, height: 82)
                    Circle()
                        .fill(camera.isCapturing ? Color.gray : Color.white)
                        .frame(width: 66, height: 66)
                    if camera.isCapturing {
                        ProgressView()
                            .tint(.black)
                    }
                }
            }
            .disabled(!camera.isAuthorized || camera.isCapturing)

            Spacer()

            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(.black.opacity(0.42), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.14)))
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
