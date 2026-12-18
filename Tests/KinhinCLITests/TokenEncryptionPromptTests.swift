import KinhinKit
import XCTest

@testable import kinhin

final class TokenEncryptionPromptTests: XCTestCase {
    private func turnsOn(_ answer: String?, interactive: Bool = true, needed: Bool = true) -> Bool {
        var made = false
        offerTokenEncryption(
            interactive: interactive, needed: { needed }, answer: { answer },
            turnOn: {
                made = true
                return .sealed
            })
        return made
    }

    func testEnterAndYesEncryptAndAnythingElseDoesNot() {
        for yes in ["", "y", " YES "] { XCTAssertTrue(turnsOn(yes), yes) }
        for no in ["n", "no", "what"] { XCTAssertFalse(turnsOn(no), no) }
        XCTAssertFalse(turnsOn(nil), "end of input is not a yes")
    }

    func testAsksOnlyAtATerminalAndWhenThereIsNoKey() {
        XCTAssertFalse(turnsOn("y", interactive: false))
        XCTAssertFalse(turnsOn("y", needed: false))
        XCTAssertFalse(TokenEncryption.shouldOffer(on: .macOS()), "a Mac has a Keychain")
    }
}
