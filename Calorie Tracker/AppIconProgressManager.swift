import Foundation

#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif

/// Keeps the home-screen / Dock app icon ring aligned with today's calorie progress.
/// iOS uses stepped alternate icons (10% increments); macOS draws a live Dock icon.
enum AppIconProgressManager {
    private static let stepPercent = 10

    static func update(consumed: Int, goal: Int) {
        let progress: Double
        if goal > 0 {
            progress = min(Double(consumed) / Double(goal), 1.0)
        } else {
            progress = 0
        }

        #if os(macOS)
        DispatchQueue.main.async {
            NSApp.applicationIconImage = renderMacIcon(progress: progress)
        }
        #elseif os(iOS) || os(visionOS)
        let percent = Int((progress * 100.0 / Double(stepPercent)).rounded()) * stepPercent
        let clamped = min(max(percent, 0), 100)
        let iconName = "AppIconProgress\(clamped)"
        DispatchQueue.main.async {
            setIOSIcon(named: iconName)
        }
        #endif
    }

    #if os(iOS) || os(visionOS)
    private static var requestedIconName: String?

    private static func setIOSIcon(named iconName: String) {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        guard app.alternateIconName != iconName, requestedIconName != iconName else { return }
        requestedIconName = iconName

        // Public setAlternateIconName shows “You have changed the icon…”.
        // The Launch Services silent setter updates the icon without that alert.
        if setIconSilently(iconName) { return }

        let selector = NSSelectorFromString("_setAlternateIconName:completionHandler:")
        guard app.responds(to: selector) else { return }
        _ = app.perform(selector, with: iconName as NSString, with: nil)
    }

    private static func setIconSilently(_ iconName: String) -> Bool {
        let silent = NSSelectorFromString("setAlternateIconNameSilently:completionHandler:")
        let currentProcess = NSSelectorFromString("bundleRecordForCurrentProcess")

        for className in ["LSApplicationRecord", "LSBundleRecord"] {
            guard let recordClass = NSClassFromString(className) as? NSObject.Type else { continue }
            guard recordClass.responds(to: currentProcess),
                  let unmanaged = recordClass.perform(currentProcess) else { continue }
            let record = unmanaged.takeUnretainedValue()
            guard record.responds(to: silent) else { continue }
            _ = record.perform(silent, with: iconName as NSString, with: nil)
            return true
        }
        return false
    }
    #endif

    #if os(macOS)
    private static func renderMacIcon(progress: Double) -> NSImage {
        let pixelSize: CGFloat = 1024
        let size = NSSize(width: pixelSize, height: pixelSize)

        return NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))

            let inset = pixelSize * 0.20
            let lineWidth = pixelSize * 0.10
            let rect = CGRect(
                x: inset,
                y: inset,
                width: pixelSize - inset * 2,
                height: pixelSize - inset * 2
            )

            ctx.setLineWidth(lineWidth)
            ctx.setLineCap(.butt)

            ctx.setStrokeColor(NSColor(white: 38.0 / 255.0, alpha: 1).cgColor)
            ctx.strokeEllipse(in: rect)

            let clamped = min(max(progress, 0), 1)
            if clamped > 0.001 {
                let center = CGPoint(x: pixelSize / 2, y: pixelSize / 2)
                let radius = rect.width / 2
                // Flipped:false → standard math angles; top is π/2, clockwise decreases angle.
                let start = CGFloat.pi / 2
                let end = start - 2 * .pi * CGFloat(clamped)
                ctx.setStrokeColor(NSColor.white.cgColor)
                ctx.addArc(
                    center: center,
                    radius: radius,
                    startAngle: start,
                    endAngle: end,
                    clockwise: true
                )
                ctx.strokePath()
            }

            return true
        }
    }
    #endif
}
