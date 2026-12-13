import BobineModel
@testable import BobineRender
import CoreGraphics
import Testing

@Suite("Rendu 1 bit")
struct RasterTests {
    @Test func seuilSansTramage() {
        let gray: [UInt8] = [0, 127, 128, 255, 10, 200, 90, 250]
        let bitmap = Raster.monochrome(gray, width: 8, height: 1, dithering: false)
        #expect(bitmap.data == [0b1100_1010])
    }

    /// Un gris moyen tramé donne environ un point sur deux.
    @Test func tramageGrisMoyen() {
        let gray = [UInt8](repeating: 128, count: 64 * 64)
        let bitmap = Raster.monochrome(gray, width: 64, height: 64)
        let black = (0 ..< 64).reduce(0) { sum, y in sum + (0 ..< 64).filter { bitmap.isBlack(x: $0, y: y) }.count }
        #expect(abs(black - 2048) < 100)
    }

    @Test func pageDeTest() throws {
        let image = try #require(Raster.testPage())
        #expect(image.width == 384 && image.height == 270)
        let bitmap = Raster.bitmap(from: image, dithering: false)
        // Cadre noir de 3 points en haut à gauche, fond blanc à l'intérieur.
        #expect(bitmap.isBlack(x: 1, y: 1))
        #expect(!bitmap.isBlack(x: 200, y: 70))
        // Le titre est bien dessiné en haut (et pas retourné en bas).
        let titleInk = (10 ..< 40).contains { y in (12 ..< 200).contains { bitmap.isBlack(x: $0, y: y) } }
        #expect(titleInk)
    }

    @Test func texteAvecRetourALaLigne() throws {
        let short = try #require(Raster.textImage("Santé !", fontSize: 32))
        let long = try #require(Raster.textImage(String(repeating: "Qui a fini le fromage ? ", count: 6), fontSize: 32))
        #expect(short.width == 384 && long.width == 384)
        #expect(long.height > short.height * 3)
    }

    @Test func aperçuAllerRetour() throws {
        let bitmap = Bitmap(width: 16, height: 2, data: [0xF0, 0x0F, 0xAA, 0x55])
        let image = try #require(Raster.preview(bitmap))
        #expect(Raster.bitmap(from: image, width: 16, dithering: false) == bitmap)
    }
}
