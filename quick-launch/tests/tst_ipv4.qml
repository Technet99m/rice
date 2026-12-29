import QtQuick
import QtTest
import "../lib/ipv4.mjs" as Ipv4

TestCase {
    name: "Ipv4"

    function test_parse_data() {
        return [
            { tag: "/24", text: "192.168.1.50/24", gateway: "192.168.1.1", mask: "255.255.255.0" },
            { tag: "spaces", text: " 192.168.1.50/24 ", gateway: "192.168.1.1", mask: "255.255.255.0" },
            { tag: "/8", text: "10.5.2.101/8", gateway: "10.0.0.1", mask: "255.0.0.0" },
            { tag: "/20", text: "10.1.18.3/20", gateway: "10.1.16.1", mask: "255.255.240.0" },
            { tag: "/26", text: "192.168.1.70/26", gateway: "192.168.1.65", mask: "255.255.255.192" },
            { tag: "/30", text: "10.0.0.2/30", gateway: "10.0.0.1", mask: "255.255.255.252" },
            { tag: "/1", text: "200.0.0.5/1", gateway: "128.0.0.1", mask: "128.0.0.0" },
            { tag: "first address", text: "192.168.1.1/24", gateway: "", mask: "255.255.255.0" }
        ]
    }

    function test_parse(data) {
        const parsed = Ipv4.parseCidr(data.text)
        compare(parsed.cidr, data.text.trim())
        compare(parsed.address, data.text.trim().split("/")[0])
        compare(parsed.gateway, data.gateway)
        compare(parsed.mask, data.mask)
    }

    function test_rejected_data() {
        return ["", "192.168.1.50", "192.168.1.50/", "192.168.1/24", "256.1.1.1/24", "192.168.1.50/31",
                "192.168.1.50/0", "192.168.1.050/24", "192.168.1.0/24", "192.168.1.255/24", "10.5/8",
                "192.168.1.50/24 x"].map(text => ({ tag: text || "empty", text: text }))
    }

    function test_rejected(data) {
        compare(Ipv4.parseCidr(data.text), null)
    }

    function test_gateway() {
        const parsed = Ipv4.parseCidr("192.168.1.50/24")
        compare(Ipv4.gatewayFor(parsed, ""), "192.168.1.1")
        compare(Ipv4.gatewayFor(parsed, "192.168.1.254"), "192.168.1.254")
        compare(Ipv4.gatewayFor(parsed, "10.0.0.1"), "192.168.1.1")
        compare(Ipv4.gatewayFor(parsed, "192.168.1.50"), "192.168.1.1")
    }

    function test_starts_like_address() {
        verify(Ipv4.startsLikeAddress("192.168."))
        verify(!Ipv4.startsLikeAddress("192.168"))
        verify(!Ipv4.startsLikeAddress("3.5 * 2"))
    }
}
