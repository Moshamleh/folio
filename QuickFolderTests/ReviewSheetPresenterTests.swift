import XCTest
@testable import QuickFolder

final class ReviewSheetPresenterTests: XCTestCase {
    func testSelectionUpdatesAndChooseCallsHandler() {
        let urls = [
            URL(fileURLWithPath: "/Users/test/Documents/ProjA"),
            URL(fileURLWithPath: "/Users/test/Documents/ProjB"),
            URL(fileURLWithPath: "/Users/test/Documents/ProjC")
        ]
        let cands = urls.enumerated().map { i, u in
            RebindCandidate(
                url: u,
                sig: DirSignature(v: 1, segHashes: [], extHist: [], sizeQuantiles: (0,0,0), mtimeBuckets: [], topKHashes: [], volHint: 0),
                score: Double(0.9 - 0.1*Double(i)),
                breakdown: nil
            )
        }

        let presenter = ReviewSheetPresenterModel(itemName: "Demo", candidates: cands)
        XCTAssertNil(presenter.selection)

        presenter.selection = 1
        XCTAssertEqual(presenter.selection, 1)

        var chosen: URL?
        presenter.onChoose = { chosen = $0 }

        presenter.chooseSelected()
        XCTAssertEqual(chosen, urls[1])
    }
}