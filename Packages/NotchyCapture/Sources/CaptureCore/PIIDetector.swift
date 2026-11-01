//
//  PIIDetector.swift
//  Notchy
//
//  Détection de données sensibles dans un texte OCR : e-mails, numéros de téléphone, IBAN (somme de
//  contrôle mod 97) et clés ressemblant à des tokens. Pur, sans Vision : testable sur des chaînes.
//

import Foundation

public enum PIIKind: String, CaseIterable, Sendable {
    case email, phone, iban, token

    public var title: String {
        switch self {
        case .email: return "e-mail"
        case .phone: return "téléphone"
        case .iban: return "IBAN"
        case .token: return "clé"
        }
    }
}

public struct PIIMatch: Equatable, Sendable {
    public let kind: PIIKind
    public let range: Range<String.Index>
    public let text: String
}

public enum PIIDetector {
    /// Détections sans chevauchement, triées par position. En cas de conflit : IBAN, e-mail, clé, téléphone.
    public static func detect(in text: String, kinds: Set<PIIKind> = Set(PIIKind.allCases)) -> [PIIMatch] {
        var found: [PIIMatch] = []
        for kind in [PIIKind.iban, .email, .token, .phone] where kinds.contains(kind) {
            for match in matches(kind, in: text) where !found.contains(where: { $0.range.overlaps(match.range) }) {
                found.append(match)
            }
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// Texte dont les données sensibles sont remplacées par « [masqué] ».
    public static func redact(_ text: String, kinds: Set<PIIKind> = Set(PIIKind.allCases)) -> String {
        var out = text
        for match in detect(in: text, kinds: kinds).reversed() {
            out.replaceSubrange(match.range, with: "[masqué]")
        }
        return out
    }

    // MARK: - Par type

    private static func matches(_ kind: PIIKind, in text: String) -> [PIIMatch] {
        switch kind {
        case .email: return scan(emailRegex, kind, text) { _ in true }
        case .iban: return scan(ibanRegex, kind, text) { isValidIBAN($0) }
        case .phone: return scan(phoneRegex, kind, text) { isPlausiblePhone($0) }
        case .token:
            return scan(tokenPrefixRegex, kind, text) { _ in true }
                + scan(longKeyRegex, kind, text) { isHighEntropyKey($0) }
        }
    }

    private static func scan(_ regex: NSRegularExpression, _ kind: PIIKind, _ text: String,
                             accept: (String) -> Bool) -> [PIIMatch] {
        let full = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: full).compactMap { m in
            guard let range = Range(m.range, in: text) else { return nil }
            let value = String(text[range])
            return accept(value) ? PIIMatch(kind: kind, range: range, text: value) : nil
        }
    }

    // MARK: - Validation

    /// IBAN valide : 15 à 34 caractères, clé mod 97 égale à 1.
    public static func isValidIBAN(_ raw: String) -> Bool {
        let iban = raw.filter { !$0.isWhitespace }.uppercased()
        guard (15...34).contains(iban.count), iban.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return false }
        let rearranged = iban.dropFirst(4) + iban.prefix(4)
        var remainder = 0
        for ch in rearranged {
            guard let ascii = ch.asciiValue else { return false }
            let digits = ch.isNumber ? String(ch) : String(Int(ascii) - 55)
            for d in digits { remainder = (remainder * 10 + Int(String(d))!) % 97 }
        }
        return remainder == 1
    }

    /// Téléphone : commence par +, 00 ou 0, entre 9 et 15 chiffres. Écarte dates, montants et numéros nus.
    static func isPlausiblePhone(_ raw: String) -> Bool {
        let digits = raw.filter(\.isNumber)
        guard (9...15).contains(digits.count) else { return false }
        return raw.hasPrefix("+") || digits.hasPrefix("0")
    }

    /// Clé générique longue : au moins une lettre, un chiffre, assez de variété pour ne pas être un mot.
    static func isHighEntropyKey(_ raw: String) -> Bool {
        guard raw.contains(where: \.isLetter), raw.contains(where: \.isNumber) else { return false }
        return Set(raw).count >= 12
    }

    // MARK: - Expressions

    private static let emailRegex = try! NSRegularExpression(
        pattern: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}"#)
    private static let ibanRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9])[A-Za-z]{2}\d{2}(?:[ ]?[A-Za-z0-9]{4}){2,7}(?:[ ]?[A-Za-z0-9]{1,4})?(?![A-Za-z0-9])"#)
    private static let phoneRegex = try! NSRegularExpression(
        pattern: #"(?<![\w+])(?:\+|00)?\d[\d .\-/()]{7,18}\d(?!\w)"#)
    private static let tokenPrefixRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9])(?:sk-[A-Za-z0-9_\-]{16,}|(?:sk|pk|rk)_(?:live|test)_[A-Za-z0-9]{16,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9\-]{10,}|AIza[0-9A-Za-z_\-]{35}|eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,})"#)
    private static let longKeyRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9_\-])[A-Za-z0-9_\-]{32,}(?![A-Za-z0-9_\-])"#)
}
