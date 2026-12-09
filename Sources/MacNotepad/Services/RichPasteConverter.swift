#if canImport(AppKit)
import AppKit
import Foundation

/// Converts rich clipboard content (HTML / RTF `NSAttributedString`) into clean Markdown
/// so pasting from browsers, Word, Apple Notes, Slack, or ChatGPT preserves formatting
/// while staying 100% editable as lightweight Markdown—just like the new Windows 11 Notepad.
public enum RichPasteConverter {

    /// Reads rich HTML or RTF from `pasteboard` and converts it to Markdown.
    /// Returns `nil` if the pasteboard has only plain text (so normal plain-text paste runs).
    public static func markdownFromPasteboard(_ pasteboard: NSPasteboard = .general) -> String? {
        // Only engage rich conversion if the clipboard actually carries HTML or RTF.
        let attributed: NSAttributedString?
        if let htmlData = pasteboard.data(forType: .html) {
            attributed = try? NSAttributedString(
                data: htmlData,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
            )
        } else if let rtfData = pasteboard.data(forType: .rtf) {
            attributed = try? NSAttributedString(
                data: rtfData,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            )
        } else {
            return nil
        }

        guard let attributed, attributed.length > 0 else { return nil }
        return markdown(from: attributed)
    }

    /// Converts an `NSAttributedString` into clean Markdown preserving headings, bold, italic,
    /// strikethrough, inline code, links, and bulleted/numbered lists.
    public static func markdown(from attributed: NSAttributedString) -> String {
        let rawString = attributed.string as NSString
        guard rawString.length > 0 else { return "" }

        // Estimate the median/base body font size so we can detect headings reliably.
        let baseFontSize = estimateBaseFontSize(in: attributed)

        var outputLines: [String] = []
        var location = 0
        var orderedListCounter = 0

        while location < rawString.length {
            let lineRange = rawString.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(lineRange)

            var contentRange = lineRange
            if contentRange.length > 0 {
                let lastChar = rawString.character(at: NSMaxRange(contentRange) - 1)
                if lastChar == 0x0A || lastChar == 0x0D { // \n or \r
                    contentRange.length -= 1
                }
            }

            if contentRange.length == 0 {
                orderedListCounter = 0
                outputLines.append("")
                continue
            }

            let lineAttr = attributed.attributedSubstring(from: contentRange)
            let plainLine = lineAttr.string.replacingOccurrences(of: "\u{FFFC}", with: "")
            if plainLine.trimmingCharacters(in: .whitespaces).isEmpty {
                orderedListCounter = 0
                outputLines.append("")
                continue
            }

            // Detect list style from paragraph attributes
            var listPrefix = ""
            if let para = lineAttr.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle,
               let list = para.textLists.last {
                let indent = String(repeating: "  ", count: max(0, para.textLists.count - 1))
                let format = list.markerFormat
                let isOrdered = (format == .decimal || format == .lowercaseAlpha || format == .uppercaseAlpha || format == .lowercaseRoman || format == .uppercaseRoman)
                if isOrdered {
                    orderedListCounter += 1
                    listPrefix = "\(indent)\(orderedListCounter). "
                } else {
                    orderedListCounter = 0
                    listPrefix = "\(indent)- "
                }
            } else {
                orderedListCounter = 0
            }

            // Detect heading level from dominant font size on the line
            var headingPrefix = ""
            if listPrefix.isEmpty, let font = lineAttr.attribute(.font, at: 0, effectiveRange: nil) as? NSFont {
                let ratio = font.pointSize / max(10, baseFontSize)
                let traits = NSFontManager.shared.traits(of: font)
                let isBold = traits.contains(.boldFontMask)
                if ratio >= 1.65 {
                    headingPrefix = "# "
                } else if ratio >= 1.32 {
                    headingPrefix = "## "
                } else if ratio >= 1.14 && isBold {
                    headingPrefix = "### "
                }
            }

            // Convert inline attribute runs on this line
            var lineMarkdown = ""
            let lineFullRange = NSRange(location: 0, length: lineAttr.length)
            lineAttr.enumerateAttributes(in: lineFullRange, options: []) { attrs, runRange, _ in
                var piece = (lineAttr.string as NSString).substring(with: runRange)
                    .replacingOccurrences(of: "\u{FFFC}", with: "")
                    .replacingOccurrences(of: "\u{00A0}", with: " ")
                guard !piece.isEmpty else { return }

                // Strip leading list marker bullets that HTML/RTF sometimes embeds as literal text (e.g. "\t•\t")
                if !listPrefix.isEmpty && lineMarkdown.isEmpty {
                    piece = piece.replacingOccurrences(
                        of: "^[\\t ]*(?:[•◦▪▫–—\\-*]|\\d+[.)])[\\t ]+",
                        with: "",
                        options: .regularExpression
                    )
                    guard !piece.isEmpty else { return }
                }

                // Preserve leading/trailing whitespace outside inline markers (`** word **` -> ` **word** `)
                let leadingSpaces = String(piece.prefix { $0 == " " || $0 == "\t" })
                let trailingSpaces = String(piece.reversed().prefix { $0 == " " || $0 == "\t" }.reversed())
                let core = piece.trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
                guard !core.isEmpty else {
                    lineMarkdown += piece
                    return
                }

                var formatted = core

                // Check font traits (monospaced, bold, italic)
                if let font = attrs[.font] as? NSFont {
                    let traits = NSFontManager.shared.traits(of: font)
                    let isMono = traits.contains(.fixedPitchFontMask)
                        || font.fontName.lowercased().contains("mono")
                        || font.fontName.lowercased().contains("courier")
                        || font.fontName.lowercased().contains("menlo")

                    if isMono && headingPrefix.isEmpty {
                        formatted = "`\(formatted)`"
                    } else if headingPrefix.isEmpty {
                        let isBold = traits.contains(.boldFontMask)
                        let isItalic = traits.contains(.italicFontMask)
                        if isBold && isItalic {
                            formatted = "***\(formatted)***"
                        } else if isBold {
                            formatted = "**\(formatted)**"
                        } else if isItalic {
                            formatted = "*\(formatted)*"
                        }
                    }
                }

                // Strikethrough
                if let strike = attrs[.strikethroughStyle] as? Int, strike != 0 {
                    formatted = "~~\(formatted)~~"
                }

                // Hyperlink
                if let link = attrs[.link] {
                    let urlString: String?
                    if let url = link as? URL {
                        urlString = url.absoluteString
                    } else if let str = link as? String {
                        urlString = str
                    } else {
                        urlString = nil
                    }
                    if let urlString, !urlString.isEmpty {
                        formatted = "[\(formatted)](\(urlString))"
                    }
                }

                lineMarkdown += leadingSpaces + formatted + trailingSpaces
            }

            // Avoid doubling up list prefix if the source already had "- "
            let finalLine: String
            if !listPrefix.isEmpty {
                let cleaned = lineMarkdown.trimmingCharacters(in: .whitespaces)
                finalLine = listPrefix + cleaned
            } else if !headingPrefix.isEmpty {
                let cleaned = lineMarkdown.trimmingCharacters(in: .whitespaces)
                finalLine = headingPrefix + cleaned
            } else {
                finalLine = lineMarkdown
            }

            outputLines.append(finalLine)
        }

        // Collapse excessive consecutive blank lines (more than 2) while keeping paragraph breaks
        let joined = outputLines.joined(separator: "\n")
        return joined.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
    }

    private static func estimateBaseFontSize(in attributed: NSAttributedString) -> CGFloat {
        var counts: [Int: Int] = [:]
        attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length), options: []) { value, range, _ in
            guard let font = value as? NSFont else { return }
            let bucket = Int(font.pointSize.rounded())
            counts[bucket, default: 0] += range.length
        }
        if let mostFrequent = counts.max(by: { $0.value < $1.value })?.key {
            return CGFloat(mostFrequent)
        }
        return 13.0
    }
}
#endif
