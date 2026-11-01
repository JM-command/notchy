import CaptureCore
import CoreGraphics
import Foundation
import ImageIO

public enum ImageEncoder {
    public static func data(for image: CGImage, format: CaptureFormat, quality: Double = 0.9) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, format.utTypeIdentifier as CFString, 1, nil) else { return nil }
        var options: [CFString: Any] = [:]
        if format == .jpeg { options[kCGImageDestinationLossyCompressionQuality] = min(1, max(0.5, quality)) }
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}
