// IPv4 addresses with a prefix length, such as 192.168.1.50/24

const NUMBER = "(0|[1-9]\\d{0,2})"
const CIDR = new RegExp("^" + [NUMBER, NUMBER, NUMBER, NUMBER].join("\\.") + "/([1-9]|[12]\\d|30)$")

function format(number) {
    return [24, 16, 8, 0].map(shift => (number >>> shift) & 255).join(".")
}

function parse(address) {
    return address.split(".").reduce((number, part) => number * 256 + Number(part), 0)
}

// An address that a host can have, or null. The gateway is the first address of the
// network, or empty if that is the address itself.
export function parseCidr(text) {
    const match = CIDR.exec(text.trim())
    if (!match || match.slice(1, 5).some(part => Number(part) > 255)) return null

    const address = parse(match.slice(1, 5).join("."))
    const prefix = Number(match[5])
    const size = Math.pow(2, 32 - prefix)
    const network = address - address % size
    if (address === network || address === network + size - 1) return null

    return {
        cidr:    match[0],
        address: format(address),
        mask:    format(Math.pow(2, 32) - size),
        gateway: address === network + 1 ? "" : format(network + 1),
        network: network,
        size:    size
    }
}

// The gateway in use, if it stays reachable with the new address, otherwise the first
// address of the new network
export function gatewayFor(parsed, current) {
    if (!current || current === parsed.address) return parsed.gateway
    const number = parse(current)
    const inside = number > parsed.network && number < parsed.network + parsed.size - 1
    return inside ? current : parsed.gateway
}

// Whether the text is on its way to become an address
export function startsLikeAddress(text) {
    return /^\s*\d{1,3}\.\d{1,3}\./.test(text)
}
