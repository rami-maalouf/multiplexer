import UIKit
import UniformTypeIdentifiers

@main final class PasteCheck: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Paste", sessionRole: session.role)
        config.delegateClass = CheckWindow.self
        return config
    }
}

final class CheckWindow: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = PhotoReceiver()
        self.window = window
        window.makeKeyAndVisible()
    }
}

final class PhotoReceiver: UIViewController {
    private let label = UILabel()
    private let preview = UIImageView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.png.identifier, UTType.image.identifier])
        let paste = UIPasteControl(configuration: UIPasteControl.Configuration())
        paste.target = self
        let document = UIButton(type: .system, primaryAction: UIAction(title: "Copy document") { _ in
            let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 210, height: 150)).pdfData { context in
                context.beginPage()
                ("Return ferry" as NSString).draw(at: CGPoint(x: 12, y: 12), withAttributes: nil)
            }
            let provider = NSItemProvider(item: pdf as NSData, typeIdentifier: UTType.pdf.identifier)
            provider.suggestedName = "Ticket.pdf"
            UIPasteboard.general.setItemProviders([provider], localOnly: true, expirationDate: nil)
        })
        let link = UIButton(type: .system, primaryAction: UIAction(title: "Copy link") { _ in
            UIPasteboard.general.url = URL(string: "https://example.org/ferry")
        })
        let stack = UIStackView(arrangedSubviews: [preview, label, paste, document, link])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        label.text = "Paste a photo"
        label.numberOfLines = 0
    }

    override func paste(itemProviders: [NSItemProvider]) {
        label.text = "Received \(itemProviders.count)"
        itemProviders.first?.loadDataRepresentation(forTypeIdentifier: UTType.png.identifier) { data, _ in
            DispatchQueue.main.async { self.check(data) }
        }
    }

    private func check(_ data: Data?) {
        guard let data, data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]), data.count <= 2_000_000,
              let image = UIImage(data: data), let raster = image.cgImage else {
            label.text = "Invalid clipboard image"
            return
        }
        label.text = "PNG \(raster.width) by \(raster.height)"
        preview.image = image
    }
}
