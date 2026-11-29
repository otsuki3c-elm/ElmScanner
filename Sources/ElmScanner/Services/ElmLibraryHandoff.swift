#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Foundation

/// "Open in ElmLibrary": hands the scanned books straight to ElmLibrary when it is on this device.
///
/// ElmLibrary registers the `elmlibrary` link scheme, so that is how the app is found (an older
/// ElmLibrary that doesn't take books this way isn't offered). The books travel in the link
/// itself, as `elmlibrary://add-scanned?books=<base64url JSON>`: `{"version": 1, "books": [...]}`
/// with ElmScanner's `BookMetadata`. ElmLibrary adds them (by ISBN, skipping ones it has) and
/// tells the user what it did. That is part of ElmLibrary's Premium; ElmScanner can't see which
/// edition is installed, so ElmLibrary says so when it is Basic.
@MainActor
enum ElmLibraryHandoff {
    nonisolated static let version = 1
    private static let probe = URL(string: "elmlibrary://add-scanned")!
    /// The longest link that is opened. Past this a list is better saved as a file.
    nonisolated static let maxLinkLength = 200_000

    /// True when ElmLibrary (a version that takes books this way) is on this device.
    static var isInstalled: Bool {
        #if os(macOS)
        NSWorkspace.shared.urlForApplication(toOpen: probe) != nil
        #else
        UIApplication.shared.canOpenURL(probe)
        #endif
    }

    private struct Payload: Encodable {
        var version = ElmLibraryHandoff.version
        var books: [BookMetadata]
    }

    /// The link that carries these books, or nil if there are none or too many for one link.
    nonisolated static func link(for books: [BookMetadata]) -> URL? {
        guard !books.isEmpty, let json = try? JSONEncoder().encode(Payload(books: books)) else { return nil }
        let payload = json.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let text = "elmlibrary://add-scanned?books=" + payload
        return text.count <= maxLinkLength ? URL(string: text) : nil
    }

    /// Opens ElmLibrary with the books, and says what happened.
    static func open(_ books: [BookMetadata]) async -> (message: String, succeeded: Bool) {
        guard let url = link(for: books) else {
            return (String(localized: "Too many books to hand over to ElmLibrary at once. Select fewer, or export a file."), false)
        }
        #if os(macOS)
        let opened = NSWorkspace.shared.open(url)
        #else
        let opened = await UIApplication.shared.open(url)
        #endif
        return opened
            ? (String(localized: "Sent \(books.count) books to ElmLibrary."), true)
            : (String(localized: "Couldn't open ElmLibrary."), false)
    }
}
