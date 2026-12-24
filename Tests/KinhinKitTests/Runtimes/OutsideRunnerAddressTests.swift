import Foundation
import XCTest

@testable import KinhinKit

/// Which addresses the runner's relay connects to: public ones only, in every way an address can be written.
final class OutsideRunnerAddressTests: XCTestCase {
    private func v4(_ text: String) throws -> OutsideRunnerAddress {
        var address = in_addr()
        XCTAssertEqual(inet_pton(AF_INET, text, &address), 1, text)
        return .v4(UInt32(bigEndian: address.s_addr))
    }

    private func v6(_ text: String) throws -> OutsideRunnerAddress {
        var address = in6_addr()
        XCTAssertEqual(inet_pton(AF_INET6, text, &address), 1, text)
        return .v6(withUnsafeBytes(of: address) { Array($0) })
    }

    func testPrivateIPv4IsRefused() throws {
        for text in [
            "0.0.0.0", "0.1.2.3", "127.0.0.1", "127.255.255.254", "10.0.0.1", "172.16.0.1", "172.31.255.255",
            "192.168.1.10", "169.254.169.254", "100.64.0.1", "100.127.255.255", "224.0.0.251", "239.255.255.250",
            "240.0.0.1", "255.255.255.255", "192.0.0.8", "198.18.0.1", "198.19.255.255",
        ] {
            XCTAssertFalse(try v4(text).isPublic, text)
        }
    }

    func testPublicIPv4IsAllowed() throws {
        for text in ["1.1.1.1", "8.8.8.8", "13.227.180.4", "100.63.255.255", "100.128.0.1", "172.32.0.1", "198.20.0.1"]
        {
            XCTAssertTrue(try v4(text).isPublic, text)
        }
    }

    func testPrivateIPv6IsRefused() throws {
        for text in [
            "::", "::1", "::127.0.0.1", "::ffff:127.0.0.1", "::ffff:10.0.0.1", "::ffff:0.0.0.0", "::ffff:169.254.1.1",
            "fe80::1", "febf::1", "fec0::1", "fc00::1", "fd12:3456::1", "ff02::1", "ff05::1:3", "64:ff9b::7f00:1",
            "64:ff9b::a00:1", "64:ff9b:1::1", "2002:7f00:1::1", "2002:c0a8:101::1", "2001::1", "2001:db8::1",
            "100::1", "::2",
        ] {
            XCTAssertFalse(try v6(text).isPublic, text)
        }
    }

    func testPublicIPv6IsAllowed() throws {
        for text in [
            "2606:4700:4700::1111", "2a00:1450:4001:80b::200e", "::ffff:1.1.1.1", "64:ff9b::101:101",
            "2002:101:101::1",
        ] {
            XCTAssertTrue(try v6(text).isPublic, text)
        }
    }

    func testAMalformedAddressIsRefused() {
        XCTAssertFalse(OutsideRunnerAddress.v6([0x26, 0x06]).isPublic)
    }

    func testDescription() throws {
        XCTAssertEqual(try v4("169.254.169.254").description, "169.254.169.254")
        XCTAssertEqual(try v6("fe80::1").description, "fe80:0:0:0:0:0:0:1")
    }
}
