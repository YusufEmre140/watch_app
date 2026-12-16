// Draws the app icon. Usage: swift make_icon.swift <output.png> <size> [mac]
import AppKit

let arguments = CommandLine.arguments
let size = Int(arguments[2])!
let isMac = arguments.count > 3
let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: (isMac ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)!
context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

// Mac icons carry their own rounded shape and margin; iOS and watchOS add the shape themselves.
if isMac {
    context.translateBy(x: 100, y: 100)
    context.scaleBy(x: 824.0 / 1024, y: 824.0 / 1024)
    context.addPath(CGPath(
        roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024),
        cornerWidth: 230, cornerHeight: 230, transform: nil))
    context.clip()
}

let gradient = CGGradient(
    colorsSpace: nil, colors: [color(0xFF6B5E), color(0xE5264F)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(
    gradient, start: CGPoint(x: 512, y: 1024), end: CGPoint(x: 512, y: 0), options: [])

context.setStrokeColor(color(0xFFF6EE))
context.setLineCap(.round)
context.setLineJoin(.round)
context.setLineWidth(72)

// A "P" drawn like a bracelet: the stem runs into a band that stays open at the end.
let center = CGPoint(x: 532, y: 574)
let radius: CGFloat = 238
context.move(to: CGPoint(x: center.x - radius, y: 226))
context.addLine(to: CGPoint(x: center.x - radius, y: center.y))
context.addArc(center: center, radius: radius,
               startAngle: .pi, endAngle: -0.68 * .pi, clockwise: true)
context.strokePath()

// The pulse inside the band.
context.setLineWidth(48)
context.addLines(between: [
    CGPoint(x: 406, y: 574), CGPoint(x: 462, y: 574), CGPoint(x: 506, y: 668),
    CGPoint(x: 566, y: 480), CGPoint(x: 608, y: 574), CGPoint(x: 660, y: 574),
])
context.strokePath()

let image = NSBitmapImageRep(cgImage: context.makeImage()!)
try image.representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: arguments[1]))
