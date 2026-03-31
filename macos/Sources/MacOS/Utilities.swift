import Foundation
import AppKit

private let isoFractional: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()

private let iso: ISO8601DateFormatter = {
    ISO8601DateFormatter()
}()

private let sqlite: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    f.timeZone = TimeZone(identifier: "UTC")
    return f
}()

private let relative: RelativeDateTimeFormatter = {
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .abbreviated
    return f
}()

func formatRelativeTime(_ dateString: String) -> String {
    let date = isoFractional.date(from: dateString)
        ?? iso.date(from: dateString)
        ?? sqlite.date(from: dateString)
        ?? Date()
    return relative.localizedString(for: date, relativeTo: Date())
}

func copyText(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
