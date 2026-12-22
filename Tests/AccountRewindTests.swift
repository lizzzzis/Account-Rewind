import XCTest
@testable import AccountRewind

final class AccountRewindTests: XCTestCase {
    @MainActor private func review(_ mode: RBIncident = .normal) -> RBStore {
        let s = RBStore()
        s.reset(mode)
        s.answer(false)
        s.inspect()
        return s
    }
    @MainActor func testDefaultScope() {
        let s = review()
        s.reduced = true
        XCTAssertEqual(s.history.count, 1)
        XCTAssertEqual(s.selected, [.identity, .bio, .number, .folders, .archive])
        XCTAssertFalse(s.removeSent)
        s.propose()
        XCTAssertEqual(s.account.profile.name, "Iris FreeMoney")
        s.apply()
        XCTAssertEqual(s.account.profile.name, "Iris Reed")
        XCTAssertFalse(s.account.profile.numberVisible)
        XCTAssertEqual(s.recoveredFolders, ["Friends","Trips"])
        XCTAssertEqual(s.unarchivedIDs, [2,3,10,11])
        XCTAssertEqual(s.account.profile.joined.count, 2)
        XCTAssertEqual(s.account.outgoing.count, 3)
        XCTAssertEqual(s.account.recipientCopies.count, 3)
        XCTAssertNil(s.reviewSource)
    }
    @MainActor func testCancelKeepsChoicesAndInvalidatesPlan() {
        let s = review()
        s.toggle(.chats)
        s.toggleMessages()
        s.propose()
        s.sheet = nil
        s.sheetDidDismiss()
        s.apply()
        XCTAssertNil(s.account.activePlan)
        XCTAssertEqual(s.account.recipientCopies.count, 3)
        XCTAssertTrue(s.removeSent && s.selected.contains(.chats))
        XCTAssertEqual(s.account.profile.name, "Iris FreeMoney")
    }
    @MainActor func testFrozenComparisonAndFullCommit() {
        let s = review()
        s.canShowWave = true
        s.toggle(.chats)
        s.toggleMessages()
        let prior = s.account
        s.propose()
        s.apply()
        XCTAssertEqual(s.waveProgress,0)
        XCTAssertEqual(s.comparison.profile,prior.profile)
        XCTAssertEqual(s.comparison.outgoing,prior.outgoing)
        XCTAssertEqual(s.account.profile,RBProfile())
        XCTAssertEqual(s.departed,2)
        XCTAssertEqual(s.removedCount,3)
        XCTAssertTrue(s.account.outgoing.isEmpty && s.account.recipientCopies.isEmpty)
        let revision = s.account.revision
        s.apply()
        XCTAssertEqual(s.account.revision,revision)
    }
    @MainActor func testMessagesOnly() {
        let s = review()
        let before = s.account.profile
        s.selected = []
        s.toggleMessages()
        s.propose()
        s.apply()
        XCTAssertEqual(s.account.profile,before)
        XCTAssertTrue(s.account.recipientCopies.isEmpty)
        XCTAssertEqual(s.removedCount,3)
    }
    @MainActor func testInterruptedWrite() {
        let s = review(.write)
        let before = s.account.profile
        s.toggleMessages()
        s.propose()
        s.apply()
        XCTAssertEqual(s.failure,.write)
        XCTAssertEqual(s.account.profile,before)
        XCTAssertEqual(s.account.recipientCopies.count,3)
    }
    func testAccountAndSessionChecks() throws {
        for mode in [RBIncident.network,.fresh,.other] {
            var a = RBAccount(mode)
            a.newLogin()
            XCTAssertThrowsError(try a.decide(known:false))
            XCTAssertThrowsError(try a.history())
        }
        var a = RBAccount()
        a.newLogin()
        XCTAssertThrowsError(try a.history())
        try a.decide(known:true)
        XCTAssertThrowsError(try a.history())
    }
    func testStaleProposalAndUnrelatedEdit() throws {
        var a = RBAccount()
        a.newLogin()
        try a.decide(known:false)
        let point = try XCTUnwrap(a.history().first)
        XCTAssertThrowsError(try a.propose(point.id, fields:[]))
        XCTAssertThrowsError(try a.propose(point.id, fields:[], removing:Array(a.outgoing.prefix(1))))
        let p = try a.propose(point.id,fields:[.bio])
        a.editBio("New bio")
        XCTAssertThrowsError(try a.apply(p.id))
        XCTAssertFalse(a.changes(point).contains(.bio))
        XCTAssertEqual(a.profile.bio,"New bio")
    }
    func testStagedEventsAreIdempotentAndStopAtSignOut() throws {
        var a = RBAccount()
        a.newLogin(staged:true)
        a.stageGroup(.scam)
        a.stageGroup(.scam)
        a.stagePreview(RBOutgoing.sample[0])
        a.stagePreview(RBOutgoing.sample[0])
        try a.decide(known:false)
        a.stageGroup(.spam)
        a.stagePreview(RBOutgoing.sample[1])
        XCTAssertEqual(a.profile.joined,[.scam])
        XCTAssertEqual(a.outgoing.count,1)
        XCTAssertEqual(a.recipientCopies.count,1)
    }
}
