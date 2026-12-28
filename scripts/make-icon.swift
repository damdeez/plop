// Draws the app icon: a dark sheet set into a frame of ink, with a few lines written on it.
import AppKit

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func color(_ hex: Int) -> NSColor {
    NSColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}
func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ hex: Int) {
    color(hex).setFill()
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: 44), xRadius: 22, yRadius: 22).fill()
}

let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
tile.addClip()
color(0x2F5BD8).setFill()
tile.fill()

// Runs off the right and bottom, so only its top-left corner shows.
color(0x23212B).setFill()
NSBezierPath(roundedRect: NSRect(x: 318, y: -100, width: 900, height: 846), xRadius: 84, yRadius: 84).fill()

for y in [604, 484, 364, 244] as [CGFloat] { bar(190, y, 62, 0xAFC1F3) }
bar(400, 604, 330, 0xE9E6F0)
bar(400, 484, 420, 0xF08BB4)
bar(400, 364, 250, 0x9CCF8A)
bar(400, 244, 60, 0xE8B45A)

try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
