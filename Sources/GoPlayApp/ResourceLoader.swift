import AppKit
import Foundation
import SwiftUI

enum ResourceLoader {
    static func imageURL(named name: String, ext: String = "png") -> URL? {
        if let mainRes = Bundle.main.resourceURL {
            let direct = mainRes.appendingPathComponent("\(name).\(ext)")
            if FileManager.default.fileExists(atPath: direct.path) {
                return direct
            }
            let nested = mainRes.appendingPathComponent("Resources/\(name).\(ext)")
            if FileManager.default.fileExists(atPath: nested.path) {
                return nested
            }
        }
        // Only touch Bundle.module when running outside a packaged .app bundle (e.g. `swift run`)
        if !Bundle.main.bundlePath.hasSuffix(".app"), let modRes = Bundle.module.resourceURL {
            let nested = modRes.appendingPathComponent("Resources/\(name).\(ext)")
            if FileManager.default.fileExists(atPath: nested.path) {
                return nested
            }
            let direct = modRes.appendingPathComponent("\(name).\(ext)")
            if FileManager.default.fileExists(atPath: direct.path) {
                return direct
            }
        }
        return nil
    }

    static func nsImage(named name: String) -> NSImage? {
        guard let url = imageURL(named: name, ext: "png") else { return nil }
        return NSImage(contentsOf: url)
    }

    static func swiftUIImage(named name: String) -> Image? {
        guard let img = nsImage(named: name) else { return nil }
        return Image(nsImage: img)
    }
}
