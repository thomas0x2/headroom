// Draws the app icon. Usage: swift tools/icon.swift <output.png>
import AppKit
let n = 1024
let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func fill(_ hex: UInt32, _ r: CGRect, _ radius: CGFloat = 0) {
    c.setFillColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    c.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); c.fillPath()
}
fill(0x1D4FC4, CGRect(x: 0, y: 0, width: n, height: n))
fill(0x8FB0F5, CGRect(x: 0, y: 488, width: n, height: 48))
for i in 0..<4 { fill(0xFFFFFF, CGRect(x: 120 + i * 124, y: 272, width: 104, height: 480), 26) }
fill(0x17222B, CGRect(x: 776, y: 192, width: 60, height: 640), 16)
try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[1]))
