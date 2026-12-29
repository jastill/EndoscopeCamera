import CoreGraphics
import Foundation
#if os(iOS)
import Photos
#endif

/// Pictures are JPEG files: ~/Pictures/Endoscope on the Mac, the app's Files folder on iPhone.
/// On iPhone each picture is also added to Photos.
@MainActor
final class PhotoLibrary: ObservableObject {
    @Published private(set) var photos: [URL] = []
    @Published var errorMessage: String?

    let folder: URL

    init() {
        let files = FileManager.default
        #if os(macOS)
        folder = files.urls(for: .picturesDirectory, in: .userDomainMask)[0].appendingPathComponent("Endoscope", isDirectory: true)
        #else
        folder = files.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #endif
        reload()
    }

    func reload() {
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        photos = found.filter { $0.pathExtension.lowercased() == "jpg" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    @discardableResult
    func save(_ image: CGImage) -> Bool {
        do {
            guard let data = ImageConversion.jpegData(image) else { throw CocoaError(.fileWriteUnknown) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
            let url = folder.appendingPathComponent("Endoscope \(formatter.string(from: Date())).jpg")
            try data.write(to: url, options: .withoutOverwriting)
            photos.insert(url, at: 0)
            #if os(iOS)
            addToPhotos(url)
            #endif
            return true
        } catch {
            errorMessage = "The picture couldn't be saved. \(error.localizedDescription)"
            return false
        }
    }

    func delete(_ url: URL) {
        do {
            #if os(macOS)
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            #else
            try FileManager.default.removeItem(at: url)
            #endif
            photos.removeAll { $0 == url }
        } catch {
            errorMessage = "The picture couldn't be deleted. \(error.localizedDescription)"
        }
    }

    #if os(iOS)
    private func addToPhotos(_ url: URL) {
        Task {
            // If access is declined the picture is still in the app and in Files.
            guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return }
            do {
                try await PHPhotoLibrary.shared().performChanges { @Sendable in
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil)
                }
            } catch {
                errorMessage = "The picture is in the app but couldn't be added to Photos."
            }
        }
    }
    #endif
}
