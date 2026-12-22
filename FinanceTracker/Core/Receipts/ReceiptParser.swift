import FoundationModels
import SageKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif
#if compiler(<6.4)
import Vision
#endif

enum ReceiptParser {
    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    static func parse(_ source: ReceiptSource, tags: [ExpenseTag]) async throws -> ParsedExpense {
        guard isAvailable else { throw ReceiptParserError.languageModelUnavailable }
        let image = try await source.image()
        try Task.checkCancellation()
        let tagNames = tags.filter { !$0.isHiddenFromExpenseEntry }.map(\.name).joined(separator: ", ")
        let session = LanguageModelSession(instructions: """
            Extract one expense from the receipt or order confirmation. Use the final total, not the subtotal or change.
            Use a specific item name when possible, otherwise the merchant or type of purchase.
            Choose Needs for essentials such as groceries, bills or rent, and Wants for discretionary purchases.
            Omit dates that aren't shown. Use at most one tag exactly as listed, or omit it if none fit.
            If this is not a receipt, set isReceipt to false.
            """)
        #if compiler(<6.4)
        let text = try await recognizeText(in: image)
        #endif

        let parsed: ParsedExpense
        do {
            parsed = try await session.respond(generating: ParsedExpense.self) {
                "Available tags: \(tagNames)"
                #if compiler(>=6.4)
                Attachment(image)
                #else
                "Receipt text: \(text)"
                #endif
            }.content
        } catch {
            try Task.checkCancellation()
            throw ReceiptParserError.parsingFailed
        }
        try Task.checkCancellation()
        guard parsed.isReceipt else { throw ReceiptParserError.noReceipt }
        return parsed
    }

    #if compiler(<6.4)
    private static func recognizeText(in image: ReceiptImage) async throws -> String {
        guard let data = image.pngData() else { throw ReceiptParserError.imageEncodingFailed }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        let results: [RecognizedTextObservation]
        do {
            results = try await request.perform(on: data)
        } catch {
            throw ReceiptParserError.textRecognitionFailed
        }
        let text = results.compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ReceiptParserError.noTextFound }
        return text
    }
    #endif
}

enum ReceiptParserError: LocalizedError {
    case languageModelUnavailable, invalidPhoto, invalidFile, noReceipt, parsingFailed
    #if compiler(<6.4)
    case imageEncodingFailed, textRecognitionFailed, noTextFound
    #endif

    var errorDescription: String? {
        switch self {
        case .languageModelUnavailable:
            "Receipt reading requires Apple Intelligence on this device."
        case .invalidPhoto:
            "Syl couldn't open that photo. Choose another photo and try again."
        case .invalidFile:
            "Syl couldn't open the shared receipt."
        case .parsingFailed:
            "Syl couldn't read this photo. Please try again."
        case .noReceipt:
            "Please provide an image of a receipt, or try a different photo."
        #if compiler(<6.4)
        case .imageEncodingFailed:
            "Syl couldn't prepare this photo. Choose another photo and try again."
        case .textRecognitionFailed:
            "Syl couldn't read text from this photo. Try a clearer photo of the full receipt."
        case .noTextFound:
            "Syl couldn't find receipt text in this photo. Try a clearer photo of the full receipt."
        #endif
        }
    }
}

@Generable(description: "A collection of details for an expense parsed from a receipt")
struct ParsedExpense {
    @Guide(description: "Whether the supplied image or text is a receipt.")
    let isReceipt: Bool
    @Guide(description: "A short description of the purchase, such as the product or store name.")
    let name: String
    @Guide(description: "The total price of goods on the receipt, after discounts and taxes.")
    let price: Double
    @Guide(description: "Transaction date in YYYY-MM-DD format, if shown.")
    let date: String?
    @Guide(description: "The expense category.", .anyOf(["Needs", "Wants"]))
    let category: String
    @Guide(description: "An exact tag from the available list, only if one applies.")
    let tag: String?
}
