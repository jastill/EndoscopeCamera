import SwiftUI

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    /// Plain product link, with no tracking or affiliate code.
    static let cameraURL = URL(string: "https://www.amazon.com/dp/B0C4V5LWWL")!

    var body: some View {
        NavigationStack {
            Form {
                Section("Get the Camera") {
                    Text("NookCam works with the Kinpthy USB endoscope with 8 LED lights and a 16.4 ft cable.")
                    Link(destination: Self.cameraURL) { Label("View on Amazon", systemImage: "cart") }
                    Text("Similar-looking cameras often work differently inside, so others may not connect.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Take Pictures") {
                    row("cable.connector", "Plug in the camera. The live picture appears by itself.")
                    #if os(macOS)
                    row("camera", "Click the round button, press Space, or press the photo button on the camera's cable.")
                    row("folder", "Pictures are saved in the Endoscope folder inside Pictures.")
                    #else
                    row("camera", "Tap the round button, or press the photo button on the camera's cable.")
                    row("photo.on.rectangle", "Pictures are saved in the app and added to Photos if you allow it.")
                    #endif
                    row("rotate.right", "Rotate or mirror the view. Pictures are saved the way you see them.")
                }
                Section("If There's No Picture") {
                    #if os(iOS)
                    row("app.badge", "If another camera app opens when you plug in, close it and come back to NookCam.")
                    #else
                    row("xmark.app", "Close other apps or browser tabs that use the camera.")
                    #endif
                    row("arrow.clockwise", "Unplug the camera, wait a few seconds and plug it back in.")
                    row("lightbulb", "If the picture is dark or washed out, change the brightness with the buttons on the cable.")
                }
                Section("Picture Size") {
                    Text("Pictures are saved at the size the camera sends, usually 640 × 480. NookCam doesn't enlarge them, because that adds no detail.")
                }
                Section {
                    Text("NookCam is an independent app. It isn't made or endorsed by Kinpthy or Amazon.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("NookCam Help")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 520, height: 600)
        #endif
    }

    private func row(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: symbol) }
    }
}
