import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var camera: CameraModel
    @EnvironmentObject private var library: PhotoLibrary
    @Binding var showingHelp: Bool
    @State private var showingPhotos = false
    @State private var flash = false

    var body: some View {
        VStack(spacing: 0) {
            LiveView(flash: flash)
                .overlay(alignment: .topLeading) {
                    Button { showingHelp = true } label: { Image(systemName: "questionmark.circle").font(.title2).padding(10) }
                        .buttonStyle(.plain).foregroundStyle(.white).shadow(radius: 3)
                        .accessibilityLabel("Help").help("Help")
                }
            controls
        }
        .background(.black)
        .preferredColorScheme(.dark)
        .onChange(of: camera.buttonPresses) { takePicture() }
        .sheet(isPresented: $showingPhotos) { PhotosView() }
        .sheet(isPresented: $showingHelp) { HelpView() }
        .alert("Something went wrong", isPresented: Binding(get: { library.errorMessage != nil },
                                                          set: { if !$0 { library.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(library.errorMessage ?? "") }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Button { library.reload(); showingPhotos = true } label: { Thumbnail(url: library.photos.first).frame(width: 48, height: 48) }
                .accessibilityLabel("Pictures")
                .frame(maxWidth: .infinity)
            Button(action: takePicture) {
                Circle().fill(.white).frame(width: 58, height: 58)
                    .padding(5).overlay(Circle().stroke(.white, lineWidth: 3))
            }
            .keyboardShortcut(.space, modifiers: [])
            .disabled(camera.image == nil)
            .opacity(camera.image == nil ? 0.35 : 1)
            .accessibilityLabel("Take Picture")
            .help("Take Picture (Space)")
            HStack(spacing: 20) {
                Button { camera.quarterTurns = (camera.quarterTurns + 1) % 4 } label: { Image(systemName: "rotate.right") }
                    .keyboardShortcut("r").accessibilityLabel("Rotate").help("Rotate (⌘R)")
                Button { camera.mirrored.toggle() } label: {
                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .foregroundStyle(camera.mirrored ? Color.yellow : .white)
                }
                .accessibilityLabel("Mirror").accessibilityValue(camera.mirrored ? "On" : "Off").help("Mirror")
            }
            .font(.title2)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(.vertical, 14)
    }

    private func takePicture() {
        guard let image = camera.snapshot(), library.save(image) else { return }
        flash = true
        withAnimation(.easeOut(duration: 0.3)) { flash = false }
    }
}

private struct LiveView: View {
    @EnvironmentObject private var camera: CameraModel
    let flash: Bool

    var body: some View {
        ZStack {
            Color.black
            if let image = camera.image {
                GeometryReader { area in
                    let sideways = camera.quarterTurns % 2 != 0
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: sideways ? area.size.height : area.size.width,
                               height: sideways ? area.size.width : area.size.height)
                        .scaleEffect(x: camera.mirrored ? -1 : 1)
                        .rotationEffect(.degrees(Double(camera.quarterTurns) * 90))
                        .position(x: area.size.width / 2, y: area.size.height / 2)
                }
                .accessibilityElement()
                .accessibilityLabel("Live camera picture")
            } else {
                status
            }
            Color.white.opacity(flash ? 0.8 : 0).allowsHitTesting(false)
        }
        .clipped()
        .overlay(alignment: .topTrailing) {
            if let image = camera.image {
                Text(verbatim: "\(image.width) × \(image.height)  ·  \(Int(camera.framesPerSecond.rounded())) fps")
                    .font(.caption.monospacedDigit())
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white).padding(10)
            }
        }
    }

    @ViewBuilder private var status: some View {
        VStack(spacing: 14) {
            switch camera.state {
            case .searching:
                Image(systemName: "cable.connector").font(.largeTitle)
                Text("Plug in the endoscope").font(.headline)
            case .starting, .streaming:
                ProgressView()
                Text("Starting the camera…").font(.headline)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle").font(.largeTitle)
                Text(message).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
            #if os(iOS)
            if camera.state != .starting, !camera.log.isEmpty {
                ShareLink("Share Log", item: camera.log.joined(separator: "\n")).font(.callout)
            }
            #endif
        }
        .foregroundStyle(.white.opacity(0.85))
        .padding()
    }
}
