import SwiftUI
import UIKit

enum Theme {
    static let bg = Color(red: 0.027, green: 0.035, blue: 0.047)
    static let surface = Color(red: 0.067, green: 0.075, blue: 0.086)
    static let ink = Color(red: 0.910, green: 0.933, blue: 0.949)
    static let muted = Color(red: 0.62, green: 0.68, blue: 0.72)
    static let faint = Color(red: 0.45, green: 0.52, blue: 0.56)
    static let cyan = Color(red: 0.239, green: 0.812, blue: 0.875)
    static let line = Color.white.opacity(0.10)
}

func jpegLimited(_ image: UIImage) -> Data? {
    let maxSide: CGFloat = 1024
    let longest = max(image.size.width, image.size.height)
    let scale = longest > 0 ? min(1, maxSide / longest) : 1
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let renderer = UIGraphicsImageRenderer(size: size)
    let scaled = renderer.image { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
    return scaled.jpegData(compressionQuality: 0.6)
}
