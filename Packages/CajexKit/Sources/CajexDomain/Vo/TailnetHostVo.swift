import Foundation

/// A host that is guaranteed to live on the user's Tailscale network (tailnet).
///
/// Only three shapes are accepted, so a scanned QR code or a typed address can never point the app at a
/// machine outside the tailnet:
/// - IPv4 in the Tailscale CGNAT range `100.64.0.0/10` (`100.64.0.0` – `100.127.255.255`)
/// - IPv6 in the Tailscale ULA range `fd7a:115c:a1e0::/48` (bracketed, as it appears in a URL)
/// - MagicDNS names ending in `.ts.net` (case-insensitive, an optional trailing dot is allowed)
struct TailnetHostVo: Equatable, Hashable, Sendable {
    /// Lower-cased host as it appears in the URL (IPv6 keeps its brackets).
    let name: String

    init(urlHost: String) throws {
        let lowered = urlHost.lowercased()

        let isOnTailnet: Bool
        if lowered.hasPrefix("[") && lowered.hasSuffix("]") {
            // IPv6: expand `::`, then require the fd7a:115c:a1e0::/48 prefix. Zone ids and embedded IPv4 are refused.
            let address = String(lowered.dropFirst().dropLast())
            let halves = address.components(separatedBy: "::")
            let parseGroups: (String) -> [UInt16]? = { part in
                guard !part.isEmpty else { return [] }
                let groups = part.split(separator: ":", omittingEmptySubsequences: false).map { group -> UInt16? in
                    guard (1...4).contains(group.count), group.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
                        return nil
                    }
                    return UInt16(group, radix: 16)
                }
                return groups.contains(nil) ? nil : groups.compactMap { $0 }
            }
            let expanded: [UInt16]?
            switch halves.count {
            case 1:
                expanded = parseGroups(address).flatMap { $0.count == 8 ? $0 : nil }
            case 2:
                if let head = parseGroups(halves[0]), let tail = parseGroups(halves[1]), head.count + tail.count <= 7 {
                    expanded = head + Array(repeating: 0, count: 8 - head.count - tail.count) + tail
                } else {
                    expanded = nil
                }
            default:
                expanded = nil
            }
            isOnTailnet = expanded.map { Array($0.prefix(3)) == [0xfd7a, 0x115c, 0xa1e0] } ?? false
        } else if lowered.allSatisfy({ ($0.isASCII && $0.isNumber) || $0 == "." }) {
            // IPv4: strict dotted-quad (no leading zeros, which some resolvers read as octal), inside 100.64.0.0/10.
            let octets = lowered.split(separator: ".", omittingEmptySubsequences: false).map { part -> Int? in
                guard (1...3).contains(part.count), part == "0" || !part.hasPrefix("0"), let value = Int(part), value <= 255 else {
                    return nil
                }
                return value
            }
            if octets.count == 4, !octets.contains(nil), let first = octets[0], let second = octets[1] {
                isOnTailnet = first == 100 && (64...127).contains(second)
            } else {
                isOnTailnet = false
            }
        } else {
            // MagicDNS: `<label>.….ts.net`, each label a valid DNS label. Only one trailing dot (FQDN form) is tolerated.
            let fullyQualified = lowered.hasSuffix(".") ? String(lowered.dropLast()) : lowered
            let labels = fullyQualified.split(separator: ".", omittingEmptySubsequences: false)
            isOnTailnet = fullyQualified.hasSuffix(".ts.net")
                && labels.count >= 3
                && labels.allSatisfy { label in
                    (1...63).contains(label.count)
                        && !label.hasPrefix("-")
                        && !label.hasSuffix("-")
                        && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
                }
        }

        guard isOnTailnet else {
            throw DomainError.invalidEndpoint(
                "「\(urlHost)」不在你的 Tailscale 網路（tailnet）內。為了安全，只接受 Mac 上 Cajex TUI Remote 視窗顯示的 100.x.x.x 位址或 *.ts.net 名稱（例：100.64.0.12:41643 或 mac-mini.tailnet.ts.net）"
            )
        }
        self.name = lowered
    }
}
