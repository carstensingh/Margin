// Smoke test confirming the ReaderLab target links and shared reading enums are available.
import Testing
@testable import ReaderLab

struct ReaderLabSkeletonTests {
    @Test func readingModesAreReflowedAndColumn() {
        #expect(ReadingMode.allCases == [.reflowed, .column])
    }
}
