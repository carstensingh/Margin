// Builds the extraction Chain of Responsibility: math column handler, then PDFKit handler, then Vision handler.
import Foundation

enum TextExtractionChain {
    static func make() -> any TextExtractionHandler {
        let reader = TextExtractionActor()
        let vision = VisionExtractionHandler(reader: reader, next: nil)
        let pdfKit = PDFKitExtractionHandler(reader: reader, next: vision)
        return MathColumnExtractionHandler(reader: reader, next: pdfKit)
    }
}
