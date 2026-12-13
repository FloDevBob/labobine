@testable import BobineModel
import Foundation
import Testing

@Suite("Modèle")
struct ModelTests {
    @Test func bitmapPixels() {
        let bitmap = Bitmap(width: 10, height: 1, data: [0b1000_0001, 0b0100_0000])
        #expect(bitmap.widthBytes == 2)
        #expect(bitmap.isBlack(x: 0, y: 0))
        #expect(bitmap.isBlack(x: 7, y: 0))
        #expect(bitmap.isBlack(x: 9, y: 0))
        #expect(!bitmap.isBlack(x: 8, y: 0))
    }

    @Test func bandeAssemblee() throws {
        let a = Bitmap(blankWidth: 384, height: 10)
        let b = Bitmap(width: 384, height: 2, data: [UInt8](repeating: 0xFF, count: 96))
        let strip = try #require(Bitmap.stacked([a, b]))
        #expect(strip.height == 12)
        #expect(strip.isBlack(x: 0, y: 10) && !strip.isBlack(x: 0, y: 9))
        #expect(Bitmap.stacked([a, Bitmap(blankWidth: 8, height: 1)]) == nil)
    }

    /// Décodage d'une ligne `submissions` telle que Supabase la renvoie.
    @Test func envoiDepuisSupabase() throws {
        let json = """
        {"id":"7B0E1D52-8F64-4C5B-9E7A-1A2B3C4D5E6F","party_id":"0F0E1D52-8F64-4C5B-9E7A-1A2B3C4D5E6F",
         "author":"1F0E1D52-8F64-4C5B-9E7A-1A2B3C4D5E6F","author_name":"Capitaine Raclette","kind":"text",
         "text":"Santé à tous !","style":{"font":"hand","size":"XL","marks":{"1":"circle","2":"under"}},
         "photo_path":null,"layout":null,"caption":null,"status":"queued",
         "created_at":"2026-12-24T21:03:00Z","printed_at":null}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let submission = try decoder.decode(Submission.self, from: Data(json.utf8))
        #expect(submission.authorName == "Capitaine Raclette")
        #expect(submission.style == TextStyle(font: .hand, size: .XL, marks: [1: .circle, 2: .under]))
        #expect(submission.status == .queued)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let again = try decoder.decode(Submission.self, from: encoder.encode(submission))
        #expect(again == submission)
    }

    @Test func reglagesParDefaut() throws {
        let settings = Party.Settings()
        #expect(settings.minDelaySeconds == 30)
        #expect(settings.showTime)
        #expect(!settings.requireValidation)
        let json = String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
        #expect(json.contains("\"min_delay_s\":30"))
    }
}
