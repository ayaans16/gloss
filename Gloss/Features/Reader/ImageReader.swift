import SwiftUI
import UIKit

struct ImageReader: View {
    let url: URL
    let passage: String

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                ScrollView([.horizontal, .vertical]) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .containerRelativeFrame(.horizontal)
                        .accessibilityLabel("Imported image")
                }
                .safeAreaInset(edge: .bottom) {
                    // OCR keeps the words but not where they sit in the image.
                    PassageCard(title: "Passage", text: passage)
                }
            } else if failed {
                ContentUnavailableView(
                    "Can’t Open This Image",
                    systemImage: "photo.badge.exclamationmark",
                    description: Text("The file may have been moved or damaged.")
                )
            } else {
                ProgressView()
            }
        }
        .task(id: url) {
            let url = url
            let loaded = await Task.detached(priority: .userInitiated) {
                UIImage(contentsOfFile: url.path(percentEncoded: false))?.preparingForDisplay()
            }.value
            if let loaded { image = loaded } else { failed = true }
        }
    }
}
