import SafariServices
import SwiftUI

struct MessageLink: Identifiable {
    let url: URL
    var id: URL { url }

    init?(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        self.url = url
    }
}

struct LinkBrowser: UIViewControllerRepresentable {
    let link: MessageLink
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: link.url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
