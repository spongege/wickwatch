import Testing
@testable import Wickwatch

struct TimedSessionTests {
    @Test func convertsWholeDurationsWithinThePanelTimeLimit() {
        for (text, expected) in [("25", 1500), ("90s", 90), ("45m", 2700), ("2h", 7200),
                                 ("1s", 1), ("720", 43_200), ("12h", 43_200), ("43200s", 43_200)] {
            #expect(TimedSession.seconds(text) == expected)
        }
    }

    @Test func rejectsMalformedOrOutOfRangeDurations() {
        for text in ["", "s", "0", "-1", "+1m", " 1", "1.5h", "1m5s", "１２", "13h", "721",
                     "43201s", "99999999999999999999999999m"] {
            #expect(TimedSession.seconds(text) == nil)
        }
    }
}
