import AppKit
import ImageIO
import NotchyCat
import SwiftUI
import UniformTypeIdentifiers

// cat-demo --dump out.png : planche de sprites (course puis repos), fond sombre.
if let i = CommandLine.arguments.firstIndex(of: "--dump"), i + 1 < CommandLine.arguments.count {
    let frames = CatSprites.run + CatSprites.rest
    let w = frames[0].width, h = frames[0].height
    let cols = 5, rows = (frames.count + cols - 1) / cols, pad = 8
    let cw = cols * (w + pad) + pad, ch = rows * (h + pad) + pad
    let ctx = CGContext(data: nil, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0.1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: cw, height: ch))
    for (n, f) in frames.enumerated() {
        let x = pad + (n % cols) * (w + pad), y = ch - (pad + (n / cols + 1) * (h + pad) - pad)
        ctx.draw(f, in: CGRect(x: x, y: y, width: w, height: h))
    }
    let url = URL(fileURLWithPath: CommandLine.arguments[i + 1]) as CFURL
    let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
    exit(0)
}

@MainActor
final class Readout: ObservableObject {
    @Published var text = ""
}

struct DemoView: View {
    @ObservedObject var animator: CatAnimator
    @ObservedObject var readout: Readout
    var body: some View {
        VStack(spacing: 12) {
            CatView(animator: animator, height: 48)
            Text(readout.text).font(.system(.caption, design: .monospaced))
        }
        .padding(24).frame(width: 260).background(.black).preferredColorScheme(.dark)
    }
}

@MainActor
func runDemo() {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let animator = CatAnimator()
    let readout = Readout()
    animator.start()
    let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "cat-demo"
    window.contentView = NSHostingView(rootView: DemoView(animator: animator, readout: readout))
    window.center(); window.makeKeyAndOrderFront(nil)
    Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
        MainActor.assumeIsolated {
            readout.text = String(format: "charge %.0f %%  |  %.1f img/s", animator.smoothedLoad * 100, animator.framesPerSecond)
        }
    }
    app.activate(ignoringOtherApps: true)
    app.run()
}

MainActor.assumeIsolated { runDemo() }
