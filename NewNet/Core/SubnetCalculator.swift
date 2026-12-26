import Foundation

/// 100% offline IPv4 / CIDR subnet calculator.
public enum SubnetCalculator {
    public enum CalculationError: LocalizedError, Sendable {
        case invalidFormat
        case invalidPrefix

        public var errorDescription: String? {
            switch self {
            case .invalidFormat:
                return "Enter a valid IPv4 address with optional CIDR (e.g., 192.168.1.0/24)."
            case .invalidPrefix:
                return "CIDR prefix must be between /0 and /32."
            }
        }
    }

    public static func calculate(input: String) throws -> SubnetResult {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CalculationError.invalidFormat }

        let parts = trimmed.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let ipString = String(parts[0])
        let prefix: Int
        if parts.count == 2 {
            guard let parsed = Int(parts[1]) else { throw CalculationError.invalidPrefix }
            prefix = parsed
        } else {
            prefix = 24
        }

        guard (0...32).contains(prefix) else { throw CalculationError.invalidPrefix }
        guard let ip = parseIPv4(ipString) else { throw CalculationError.invalidFormat }

        let mask: UInt32 = prefix == 0 ? 0 : (~UInt32(0)) << (32 - prefix)
        let wildcard: UInt32 = ~mask
        let network: UInt32 = ip & mask
        let broadcast: UInt32 = network | wildcard
        let totalAddresses: UInt64 = UInt64(1) << UInt64(32 - prefix)

        let firstUsable: UInt32
        let lastUsable: UInt32
        let usableHosts: UInt64

        if prefix == 32 {
            firstUsable = network
            lastUsable = network
            usableHosts = 1
        } else if prefix == 31 {
            firstUsable = network
            lastUsable = broadcast
            usableHosts = 2
        } else {
            firstUsable = network &+ 1
            lastUsable = broadcast &- 1
            usableHosts = totalAddresses > 2 ? totalAddresses - 2 : 0
        }

        let firstOctet = UInt8((ip >> 24) & 0xFF)
        let secondOctet = UInt8((ip >> 16) & 0xFF)
        let addressClass: String
        switch firstOctet {
        case 0...127: addressClass = "Class A"
        case 128...191: addressClass = "Class B"
        case 192...223: addressClass = "Class C"
        case 224...239: addressClass = "Class D (Multicast)"
        default: addressClass = "Class E (Reserved)"
        }

        let isPrivate =
            firstOctet == 10 ||
            (firstOctet == 172 && (16...31).contains(secondOctet)) ||
            (firstOctet == 192 && secondOctet == 168) ||
            (firstOctet == 100 && (64...127).contains(secondOctet)) ||
            firstOctet == 127

        return SubnetResult(
            inputCIDR: "\(formatIPv4(ip))/\(prefix)",
            networkAddress: formatIPv4(network),
            broadcastAddress: formatIPv4(broadcast),
            subnetMask: formatIPv4(mask),
            wildcardMask: formatIPv4(wildcard),
            firstUsableHost: formatIPv4(firstUsable),
            lastUsableHost: formatIPv4(lastUsable),
            prefixLength: prefix,
            totalAddresses: totalAddresses,
            usableHosts: usableHosts,
            addressClass: addressClass,
            isPrivate: isPrivate
        )
    }

    public static func maskPrefixLength(from maskString: String) -> Int? {
        guard let mask = parseIPv4(maskString) else { return nil }
        return mask.nonzeroBitCount
    }

    private static func parseIPv4(_ string: String) -> UInt32? {
        let octets = string.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return nil }
        var result: UInt32 = 0
        for part in octets {
            guard !part.isEmpty, let value = UInt8(part) else { return nil }
            result = (result << 8) | UInt32(value)
        }
        return result
    }

    private static func formatIPv4(_ value: UInt32) -> String {
        "\((value >> 24) & 0xFF).\((value >> 16) & 0xFF).\((value >> 8) & 0xFF).\(value & 0xFF)"
    }
}
