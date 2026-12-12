import CoreGraphics
import Testing
import CajexFeatures

@Suite("PreeditOverlayLayout")
struct PreeditOverlayLayoutTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let caretFrame: CGRect
        let visibleRect: CGRect
        let textSize: CGSize
        let expected: CGRect
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "組字貼在游標格上",
              caretFrame: CGRect(x: 80, y: 160, width: 8, height: 16),
              visibleRect: CGRect(x: 0, y: 0, width: 320, height: 480),
              textSize: CGSize(width: 30.4, height: 15.5),
              expected: CGRect(x: 80, y: 160, width: 31, height: 16)),
        .init(testDescription: "超出右緣時往左移，整段留在畫面內",
              caretFrame: CGRect(x: 312, y: 160, width: 8, height: 16),
              visibleRect: CGRect(x: 0, y: 0, width: 320, height: 480),
              textSize: CGSize(width: 40, height: 16),
              expected: CGRect(x: 280, y: 160, width: 40, height: 16)),
        .init(testDescription: "比畫面還寬時，從左緣開始",
              caretFrame: CGRect(x: 100, y: 160, width: 8, height: 16),
              visibleRect: CGRect(x: 0, y: 0, width: 320, height: 480),
              textSize: CGSize(width: 400, height: 16),
              expected: CGRect(x: 0, y: 160, width: 400, height: 16)),
        .init(testDescription: "字型放大後，高度跟著游標格",
              caretFrame: CGRect(x: 40, y: 240, width: 12, height: 24),
              visibleRect: CGRect(x: 0, y: 0, width: 320, height: 480),
              textSize: CGSize(width: 20, height: 22),
              expected: CGRect(x: 40, y: 240, width: 20, height: 24)),
        .init(testDescription: "捲動後游標仍在畫面內，跟著游標在內容座標的位置",
              caretFrame: CGRect(x: 16, y: 1_600, width: 8, height: 16),
              visibleRect: CGRect(x: 0, y: 1_200, width: 320, height: 480),
              textSize: CGSize(width: 24, height: 16),
              expected: CGRect(x: 16, y: 1_600, width: 24, height: 16)),
        .init(testDescription: "往回捲到看不見游標時，貼在可見區底部",
              caretFrame: CGRect(x: 16, y: 1_600, width: 8, height: 16),
              visibleRect: CGRect(x: 0, y: 200, width: 320, height: 480),
              textSize: CGSize(width: 24, height: 16),
              expected: CGRect(x: 16, y: 664, width: 24, height: 16)),
        .init(testDescription: "還沒有游標時，貼在可見區左上",
              caretFrame: .zero,
              visibleRect: CGRect(x: 0, y: 0, width: 320, height: 480),
              textSize: CGSize(width: 24, height: 16),
              expected: CGRect(x: 0, y: 0, width: 24, height: 16)),
    ]

    @Test("組字浮層的位置", arguments: scenarios)
    func frame(scenario: Scenario) {
        let layout = PreeditOverlayLayout(
            caretFrame: scenario.caretFrame,
            visibleRect: scenario.visibleRect,
            textSize: scenario.textSize
        )

        #expect(layout.frame == scenario.expected)
    }
}
