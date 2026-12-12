import MatrixCore
import SwiftUI

struct ProfilePhoto: View {
    let account: MatrixAccount
    let name: String
    let url: String
    var size: CGFloat = 100
    @State private var preview: UIImage?
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Group {
                if let preview { Image(uiImage: preview).resizable().scaledToFill() }
                else { Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.secondary) }
            }
            .frame(width: size, height: size).clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("View picture of " + name)
        .task(id: url) {
            preview = nil
            guard let file = try? await account.pictureFile(url: url, directory: mediaFolder(account)),
                  !Task.isCancelled else { return }
            preview = UIImage(contentsOfFile: file.path)
        }
        .fullScreenCover(isPresented: $showing) {
            ProfileViewer(account: account, name: name, url: url, preview: preview)
        }
    }
}

private struct ProfileViewer: View {
    let account: MatrixAccount
    let name: String
    let url: String
    let preview: UIImage?
    @State private var photo: UIImage?
    @State private var file: URL?
    @State private var retry = 0
    @State private var failed = false
    @State private var hidden = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image = photo ?? preview {
                    ZoomPhoto(image: image, label: name, animation: nil) { hidden.toggle() }.ignoresSafeArea()
                }
                if failed {
                    Button("Retry full picture") { retry += 1 }
                        .buttonStyle(.borderedProminent)
                        .frame(maxHeight: .infinity, alignment: .bottom).padding()
                } else if photo == nil { ProgressView().tint(.white) }
            }
            .navigationTitle(name).navigationBarTitleDisplayMode(.inline)
            .toolbar(hidden ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                if let file {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Share")
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(hidden)
        .task(id: retry) {
            failed = false
            do {
                let value = try await account.pictureFile(url: url, directory: mediaFolder(account).appending(path: "profiles"), side: 1440)
                try Task.checkCancellation()
                guard let image = UIImage(contentsOfFile: value.path) else { throw CocoaError(.fileReadCorruptFile) }
                file = value
                photo = image
            } catch { if !Task.isCancelled { failed = true } }
        }
    }
}
