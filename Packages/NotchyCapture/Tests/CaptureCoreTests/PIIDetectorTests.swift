import CoreGraphics
import XCTest
@testable import CaptureCore

final class PIIDetectorTests: XCTestCase {
    private func kinds(_ text: String) -> [PIIKind] { PIIDetector.detect(in: text).map(\.kind) }
    private func texts(_ text: String) -> [String] { PIIDetector.detect(in: text).map(\.text) }

    func testEmail() {
        XCTAssertEqual(texts("Écris à jaime.andre+test@irixia.ch merci"), ["jaime.andre+test@irixia.ch"])
        XCTAssertEqual(kinds("pas un mail : @handle ou a@b"), [])
    }

    func testPhoneSwissAndInternational() {
        XCTAssertEqual(kinds("Appelle le 079 123 45 67 ce soir"), [.phone])
        XCTAssertEqual(kinds("+41 21 825 12 34"), [.phone])
        XCTAssertEqual(kinds("0041 79 123 45 67"), [.phone])
        XCTAssertEqual(texts("tel: +33 6 12 34 56 78."), ["+33 6 12 34 56 78"])
    }

    func testPhoneIgnoresDatesAmountsAndShortNumbers() {
        XCTAssertEqual(kinds("Notchy 2026-11-01 à 14.32.05"), [])
        XCTAssertEqual(kinds("Total 1 234 567 890 CHF"), [])
        XCTAssertEqual(kinds("Commande 12345"), [])
    }

    func testIBANWithChecksum() {
        XCTAssertEqual(kinds("IBAN CH93 0076 2011 6238 5295 7"), [.iban])
        XCTAssertEqual(kinds("FR14 2004 1010 0505 0001 3M02 606"), [.iban])
        XCTAssertEqual(kinds("DE89370400440532013000"), [.iban])
        XCTAssertEqual(kinds("CH93 0076 2011 6238 5295 8"), [], "somme de contrôle fausse")
    }

    func testIBANIsNotAlsoReportedAsPhone() {
        XCTAssertEqual(kinds("CH93 0076 2011 6238 5295 7"), [.iban])
    }

    func testTokens() {
        XCTAssertEqual(kinds("key=sk-abcdEFGH1234ijklMNOP5678"), [.token])
        XCTAssertEqual(kinds("ghp_abcdefghijklmnopqrstuvwxyz0123456789"), [.token])
        XCTAssertEqual(kinds("AKIAIOSFODNN7EXAMPLE"), [.token])
        XCTAssertEqual(kinds("sk_live_4eC39HqLyjWDarjtT1zdp7dc"), [.token])
        XCTAssertEqual(kinds("token a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6"), [.token])
    }

    func testPlainWordsAndLongIdentifiersWithoutDigitsAreNotKeys() {
        XCTAssertEqual(kinds("internationalizationlocalizationconfiguration"), [])
        XCTAssertEqual(kinds("Bonjour tout le monde, voici le rapport"), [])
    }

    func testMultipleMatchesAreOrderedAndDisjoint() {
        let text = "a@b.ch puis +41 79 123 45 67 puis CH93 0076 2011 6238 5295 7"
        XCTAssertEqual(kinds(text), [.email, .phone, .iban])
    }

    func testRedactReplacesEveryMatch() {
        XCTAssertEqual(PIIDetector.redact("mail a@b.ch tel 079 123 45 67 fin"), "mail [masqué] tel [masqué] fin")
        XCTAssertEqual(PIIDetector.redact("rien ici"), "rien ici")
    }

    func testKindFilter() {
        XCTAssertEqual(PIIDetector.detect(in: "a@b.ch 079 123 45 67", kinds: [.email]).map(\.kind), [.email])
    }
}

final class MaskGeometryTests: XCTestCase {
    func testFlipsVerticallyAndPads() {
        // Boîte en haut à gauche de Vision (y élevé) => en haut de l'image en pixels.
        let r = MaskGeometry.pixelRect(fromNormalized: CGRect(x: 0.1, y: 0.8, width: 0.2, height: 0.1),
                                       imageWidth: 1000, imageHeight: 500, padding: 0)
        XCTAssertEqual(r.minX, 100, accuracy: 0.001)
        XCTAssertEqual(r.minY, 50, accuracy: 0.001)
        XCTAssertEqual(r.width, 200, accuracy: 0.001)
        XCTAssertEqual(r.height, 50, accuracy: 0.001)
    }

    func testPaddingIsClampedToImage() {
        let r = MaskGeometry.pixelRect(fromNormalized: CGRect(x: 0, y: 0.9, width: 0.1, height: 0.1),
                                       imageWidth: 100, imageHeight: 100, padding: 5)
        XCTAssertEqual(r.minX, 0)
        XCTAssertEqual(r.minY, 0)
    }
}
