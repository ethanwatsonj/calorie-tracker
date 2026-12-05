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
    #if !targetEnvironment(simulator)
    private static var requestedIconName: String?
    #endif

    private static func setIOSIcon(named iconName: String) {
        // The simulator's Launch Services icon queue raises an uncaught exception
        // from setAlternateIconNameSilently, which aborts the process on launch.
        #if targetEnvironment(simulator)
        return
        #else
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        guard app.alternateIconName != iconName, requestedIconName != iconName else { return }
        requestedIconName = iconName

        // Public setAlternateIconName shows “You have changed the icon…”.
        // The Launch Services silent setter updates the icon without that alert.
        // A nil completion is fatal: Launch Services sends it as the XPC reply block.
        if setIconSilently(iconName) { return }

        let selector = NSSelectorFromString("_setAlternateIconName:completionHandler:")
        guard app.responds(to: selector) else { return }
        invokeIconSetter(app, selector: selector, iconName: iconName)
        #endif
    }

    #if !targetEnvironment(simulator)
    private static func setIconSilently(_ iconName: String) -> Bool {
        let silent = NSSelectorFromString("setAlternateIconNameSilently:completionHandler:")
        let currentProcess = NSSelectorFromString("bundleRecordForCurrentProcess")

        for className in ["LSApplicationRecord", "LSBundleRecord"] {
            guard let recordClass = NSClassFromString(className) as? NSObject.Type else { continue }
            guard recordClass.responds(to: currentProcess),
                  let unmanaged = recordClass.perform(currentProcess) else { continue }
            guard let record = unmanaged.takeUnretainedValue() as? NSObject else { continue }
            guard record.responds(to: silent) else { continue }
            invokeIconSetter(record, selector: silent, iconName: iconName)
            return true
        }
        return false
    }

    /// `perform(_:with:with:)` cannot pass a block, so a nil handler becomes a NULL
    /// XPC reply and the process is aborted on launch.
    private static func invokeIconSetter(_ target: NSObject, selector: Selector, iconName: String) {
        typealias Completion = @convention(block) (Error?) -> Void
        typealias Setter = @convention(c) (AnyObject, Selector, NSString, Completion) -> Void
        let implementation = target.method(for: selector)
        let setter = unsafeBitCast(implementation, to: Setter.self)
        let completion: Completion = { error in
            guard error != nil else { return }
            DispatchQueue.main.async {
                if requestedIconName == iconName {
                    requestedIconName = nil
                }
            }
        }
        setter(target, selector, iconName as NSString, completion)
    }
    #endif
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
