import Testing
import CajexDomain

@Suite("AgentSessionDomain")
struct AgentSessionDomainTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let chunks: [String]
        let expectedLines: [String]
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "以換行切分為多行，結尾換行不產生空白行", chunks: ["alpha\nbeta\n"], expectedLines: ["alpha", "beta"]),
        .init(testDescription: "CRLF 視為單一換行", chunks: ["alpha\r\nbeta"], expectedLines: ["alpha", "beta"]),
        .init(testDescription: "CR 與 LF 分屬不同 chunk 仍視為換行", chunks: ["alpha\r", "\nbeta"], expectedLines: ["alpha", "beta"]),
        .init(testDescription: "跨 chunk 的行持續接在同一行", chunks: ["hel", "lo ", "world"], expectedLines: ["hello world"]),
        .init(testDescription: "進度列以 CR 覆寫同一行", chunks: ["10%\r", "55%\r", "100%\n"], expectedLines: ["100%"]),
        .init(testDescription: "CR 後較短的文字只覆寫開頭（與真實終端機一致）", chunks: ["abcdef\rxy"], expectedLines: ["xycdef"]),
        .init(testDescription: "CR 加清除行後重寫，不殘留舊字", chunks: ["abcdef\r\u{1B}[Kxy"], expectedLines: ["xy"]),
        .init(testDescription: "清除整行（2K）後游標位置之前補空白", chunks: ["abc\u{1B}[2Kd"], expectedLines: ["   d"]),
        .init(testDescription: "Backspace 回退一格並覆寫", chunks: ["ab\u{08}c"], expectedLines: ["ac"]),
        .init(testDescription: "Tab 展開到 8 欄定位點", chunks: ["a\tb"], expectedLines: ["a       b"]),
        .init(
            testDescription: "TUI 以游標上移 + 清除行重繪畫面，舊畫面被取代而非堆疊",
            chunks: [
                "frame1 line1\nframe1 line2\n",
                "\u{1B}[2K\u{1B}[1A\u{1B}[2K\u{1B}[1A\u{1B}[2K\u{1B}[G",
                "frame2 line1\nframe2 line2\n",
            ],
            expectedLines: ["frame2 line1", "frame2 line2"]
        ),
        .init(testDescription: "清除游標以下（J）移除後續行", chunks: ["a\nb\nc", "\u{1B}[2A\u{1B}[J"], expectedLines: ["a"]),
        .init(testDescription: "清除整個畫面（2J）不清掉已讀紀錄", chunks: ["keep\n\u{1B}[2J"], expectedLines: ["keep"]),
        .init(testDescription: "游標欄位定位（G）後覆寫", chunks: ["abcdef\u{1B}[3GZ"], expectedLines: ["abZdef"]),
        .init(testDescription: "控制序列跨 chunk 被切斷仍正確解析", chunks: ["ab\u{1B}", "[", "1Dc"], expectedLines: ["ac"]),
        .init(testDescription: "未支援的控制序列直接忽略", chunks: ["\u{1B}[31mred\u{1B}[0m"], expectedLines: ["red"]),
        .init(testDescription: "保留中文與 emoji", chunks: ["完成 ✅\n"], expectedLines: ["完成 ✅"]),
        .init(testDescription: "沒有任何輸出時沒有行", chunks: [], expectedLines: []),
    ]

    @Test("終端機輸出依行緩衝並套用行內編輯控制", arguments: scenarios)
    func appendChunks(scenario: Scenario) {
        var session = AgentSessionDomain()
        for chunk in scenario.chunks {
            session.append(chunk: chunk)
        }
        #expect(session.lines.map(\.text) == scenario.expectedLines)
    }

    @Test("同一行持續輸出時行 id 不變，新行取得新 id")
    func lineIdentityIsStable() throws {
        var session = AgentSessionDomain()
        session.append(chunk: "abc")
        let firstId = try #require(session.lines.first?.id)
        session.append(chunk: "def\nnext")

        #expect(session.lines.first?.id == firstId)
        #expect(session.lines.first?.text == "abcdef")
        #expect(session.lines.count == 2)
        #expect(session.lines[1].id != firstId)
    }

    @Test("超過保留行數上限時丟棄最舊的行，保留最新輸出")
    func boundedLineBuffer() {
        var session = AgentSessionDomain(maxLines: 100)
        for index in 0..<1_000 {
            session.append(chunk: "line \(index)\n")
        }

        #expect(session.lines.count >= 100)
        #expect(session.lines.count <= 100 + 256)
        #expect(session.lines.last?.text == "line 999")
        #expect(session.lines.first?.text != "line 0")
    }

    @Test("超長單行在欄位上限處折行，避免單行撐爆版面")
    func softWrapsRunawayLines() {
        var session = AgentSessionDomain(maxColumns: 80)
        session.append(chunk: String(repeating: "x", count: 200))

        #expect(session.lines.map(\.text.count) == [80, 80, 40])
    }

    @Test("重連後清空輸出")
    func resetClearsOutput() {
        var session = AgentSessionDomain()
        session.append(chunk: "something\nelse")
        session.resetForReconnect()

        #expect(session.lines.isEmpty)
    }
}
