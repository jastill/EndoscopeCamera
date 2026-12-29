import ImageIO
import SwiftUI

struct PhotosView: View {
    @EnvironmentObject private var library: PhotoLibrary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                    ForEach(library.photos, id: \.self) { url in
                        NavigationLink { PhotoDetail(url: url) } label: { Thumbnail(url: url).aspectRatio(4 / 3, contentMode: .fit) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(url.deletingPathExtension().lastPathComponent)
                    }
                }
                .padding(8)
            }
            .overlay {
                if library.photos.isEmpty {
                    ContentUnavailableView("No Pictures", systemImage: "photo", description: Text("Pictures you take appear here."))
                }
            }
            .navigationTitle("Pictures")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                #if os(macOS)
                ToolbarItem { Button("Show in Finder") { NSWorkspace.shared.open(library.folder) }.disabled(library.photos.isEmpty) }
                #endif
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 440)
        #endif
    }
}

private struct PhotoDetail: View {
    @EnvironmentObject private var library: PhotoLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    let url: URL

    var body: some View {
        Thumbnail(url: url, maxPixels: 2048, fill: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(url.deletingPathExtension().lastPathComponent)
            .toolbar {
                ToolbarItem { ShareLink(item: url) }
                ToolbarItem {
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
            }
            .confirmationDialog("Delete this picture?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) { library.delete(url); dismiss() }
            }
    }
}

struct Thumbnail: View {
    let url: URL?
    var maxPixels = 400
    var fill = true
    @State private var image: CGImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                } else {
                    Image(systemName: "photo.on.rectangle").foregroundStyle(.secondary)
                }
            }
            .background(fill ? Color.gray.opacity(0.25) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: fill ? 8 : 0))
            .contentShape(Rectangle())
            .task(id: url) {
                guard let url else { image = nil; return }
                let pixels = maxPixels
                image = await Task.detached { () -> CGImage? in
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                    return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceThumbnailMaxPixelSize: pixels
                    ] as CFDictionary)
                }.value
            }
    }
}
