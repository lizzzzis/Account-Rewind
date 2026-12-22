import SwiftUI

@available(iOS 17, *)
@MainActor final class RBStore: ObservableObject {
    enum Page {case inbox, timeline, done}
    enum Sheet:String,Identifiable { case login, confirm, scenarios, info, sent, profileDetails
        var id:String { rawValue }
    }
    @Published var account = RBAccount()
    // Hold the comparison still until the moving reveal covers it.
    @Published private(set) var reviewSource: RBAccount?
    @Published private(set) var waveProgress = 1.0
    var canShowWave = RBWaveFX.library != nil
    var comparison: RBAccount { reviewSource ?? account }
    @Published var page = Page.inbox
    @Published var sheet:Sheet?
    @Published var history = [RBPoint]()
    @Published var selected = Set<RBItem>()
    @Published var checked = false
    @Published var failure:RBDenial?
    @Published var count = 0
    @Published var applied: [RBItem] = []
    @Published var marked = ""
    @Published var filter = "All"
    @Published var showingArchive = false
    // Display the applied delta, never the number of items left in the archive.
    @Published private(set) var recoveredFolders: [String] = []
    @Published private(set) var unarchivedIDs: Set<Int> = []
    @Published private(set) var departed = 0
    @Published private(set) var removeSent = false
    @Published private(set) var removedCount = 0
    var reviewedMessages: [RBOutgoing] { removeSent ? comparison.outgoing : [] }
    func toggleMessages() {
        guard page == .timeline, sheet == nil, point != nil, !account.outgoing.isEmpty else { return }
        removeSent.toggle()
    }
    @Published var section = 1
    private(set) var returnSection = 1
    @Published private(set) var showingIncident = false
    var leaving: [RBNewGroup] {
        guard selected.contains(.chats), let point else { return [] }
        return RBNewGroup.allCases.filter { comparison.profile.joined.contains($0) && !point.profile.joined.contains($0) }
    }
    func toggle(_ field: RBItem) {
        guard changes.contains(field) else { return }
        if selected.contains(field) { selected.remove(field) } else { selected.insert(field) }
    }
    func openInfo() { sheet = .info }
    var reduced = false
    private var started = false
    private var changed = false
    private var token = UUID()
    private var confirmedID:UUID?
    var motion:Animation { reduced ? .easeOut(duration:0.1) : .spring(duration:0.39,bounce:0.08) }
    var point:RBPoint? {history.first}
    var visible:RBProfile {point?.profile ?? account.profile}
    var changes:[RBItem] {
        guard let point else {return []}
        let fields = comparison.changes(point)
        return [RBItem.identity,.bio,.number,.chats,.folders,.archive].filter(fields.contains)
    }
    // The sheet reports an incident that has already changed the account. Keep
    // the list behind it at its last visible state until the sheet is gone.
    struct InboxState {
        let owner: UUID
        let profile: RBProfile
        let warning: Bool
        let checked: Bool
        var previews: [RBOutgoing] = []
    }
    @Published private var loginBackdrop: InboxState?
    @Published private(set) var showsReview = false
    var inbox: InboxState {
        loginBackdrop ?? InboxState(owner: account.owner, profile: account.profile,
            warning: account.revision > 0 && account.status != .recognized && count == 0 && removedCount == 0,
            checked: checked, previews:account.outgoing)
    }
    func reset(_ incident:RBIncident, staged: Bool = false) {
        loginBackdrop = inbox
        returnSection = section
        showingIncident = staged
        showsReview = false
        departed = 0; removedCount = 0; removeSent = false
        recoveredFolders = []; unarchivedIDs = []
        token = UUID()
        reviewSource = nil; waveProgress = 1
        account = RBAccount(incident)
        account.newLogin(staged:staged)
        page = .inbox; marked = ""; count = 0; checked = false; changed = false
        selected = []; history = []; applied = []
        failure = nil; confirmedID = nil
        sheet = staged ? nil : .login
    }
    // Only the demo mutates the presentation. Backend state already has the
    // incident and its pre-login point. The sheet keeps the last frame intact.
    func stage(_ edit: (inout RBProfile) -> Void) {
        guard showingIncident, let previous = loginBackdrop else { return }
        var preview = previous.profile
        edit(&preview)
        withAnimation(reduced ? .easeOut(duration:0.12) : .smooth(duration:0.26)) {
            loginBackdrop = InboxState(owner:previous.owner,profile:preview,warning:false,checked:false,previews:account.outgoing)
        }
    }
    func stageEvent(_ event: RBInboxEvent) {
        switch event {
        case let .joined(group): showArrival(group)
        case let .sent(item): showOutgoing(item)
        }
    }
    func showArrival(_ group: RBNewGroup) {
        guard showingIncident, !inbox.profile.joined.contains(group) else { return }
        account.stageGroup(group)
        guard account.profile.joined.contains(group) else { return }
        stage { $0.joined.insert(group) }
    }
    func showOutgoing(_ item: RBOutgoing) {
        guard showingIncident, !inbox.previews.contains(item) else { return }
        account.stagePreview(item)
        guard account.outgoing.contains(item) else { return }
        stage { _ in }
    }
    func showLogin() {
        guard showingIncident, account.status == .pending else { return }
        withAnimation(reduced ? .easeOut(duration:0.12) : .smooth(duration:0.34)) {
            showsReview = true
        }
    }
    private func revealCurrentInbox() {
        guard loginBackdrop != nil else { return }
        if filter != "All" && !account.profile.folders.contains(filter) { filter = "All" }
        showsReview = false
        loginBackdrop = nil
    }
    func sheetDidDismiss() {
        guard sheet == nil else { return }
        account.cancel()
        // Cancel discards the proposal. Keep all checkmarks for further edits.
        confirmedID = nil
        if page == .done, reviewSource != nil, waveProgress == 0 {
            let incident = token
            // Begin only after the confirmation sheet is completely out of view.
            withAnimation(reduced ? nil : .linear(duration:1.28),completionCriteria:.removed) {
                waveProgress = 1
            } completion: { [weak self] in
                guard let self, self.token == incident else { return }
                self.reviewSource = nil
            }
        }
        if page == .inbox {
            withAnimation(motion) { revealCurrentInbox() }
        }
    }
    func answer(_ yes:Bool) {
        do {
            try account.decide(known:yes)
            showingIncident = false
            if yes {
                sheet = nil
                withAnimation(motion) { revealCurrentInbox() }
            } else if showsReview {
                // Keep the backdrop in place as the session-ended sheet comes up.
                checked = true
                sheet = .login
            } else {
                withAnimation(motion) { checked = true }
            }
        } catch { failure = error as? RBDenial }
    }
    func inspect() {
        do {
            history = try account.history()
            removeSent = false
            selected = Set(changes).subtracting([.chats])
            sheet = nil
            let incident = token
            withAnimation(motion, completionCriteria: .removed) {
                page = .timeline
            } completion: { [weak self] in
                guard let self, self.token == incident else { return }
                self.revealCurrentInbox()
            }
        } catch {failure = error as? RBDenial}
    }
    func propose() {
        guard let point, sheet == nil else {return}
        do {
            confirmedID = try account.propose(point.id, fields:selected, removing:reviewedMessages).id
            sheet = .confirm
        } catch { failure = error as? RBDenial }
    }
    func apply() {
        guard let id = confirmedID else {return}
        do {
            if account.mode == .changed && !changed { account.editBio("New bio"); changed = true }
            if account.mode == .expired { account.signOut() }
            let fields = changes.filter { selected.contains($0) }
            let leaves = leaving.count
            guard let plan = account.activePlan, plan.id == id, plan.fields == selected,
                  point?.id == plan.point, plan.messages == reviewedMessages else { throw RBDenial.changed }
            let prior = account
            let result = try account.apply(id)
            departed = leaves
            removedCount = plan.messages.count
            guard result == fields.count else {throw RBDenial.changed}
            recoveredFolders = account.profile.folders.filter { !prior.profile.folders.contains($0) }
            unarchivedIDs = prior.profile.archived.subtracting(account.profile.archived)
            count = result; applied = fields; sheet = nil
            if !reduced && canShowWave {
                reviewSource = prior
                waveProgress = 0
                page = .done
            } else {
                withAnimation(.easeOut(duration:0.18)) { page = .done }
            }
        } catch {
            sheet = nil
            selected = []; removeSent = false; account.cancel()
            if account.signedIn == nil {page = .inbox; history = []}
            failure = error as? RBDenial
        }
        confirmedID = nil
    }
    func begin(_ film:Bool, mode:RBIncident) async {
        guard !started else { return }
        started = true
        if !film && ProcessInfo.processInfo.arguments.contains("-inbox") { return }
        if film {guard await rbWaitForCamera() else { return }}
        let base = ContinuousClock.now
        func at(_ seconds: Double) async {
            try? await Task.sleep(until:base.advanced(by:.seconds(seconds)),clock:.continuous)
        }
        let run = token
        if mode != .normal || ProcessInfo.processInfo.arguments.contains("-direct") {
            await at(0.7)
            if !Task.isCancelled && run == token && sheet == nil { reset(mode) }
            return
        }
        guard token == run, !Task.isCancelled, sheet == nil else { return }
        reset(mode,staged:true)
        let generation = token
        func current() -> Bool { !Task.isCancelled && generation == token }
        func hit(_ key:String,_ time:Double,_ event:()->Void) async {
            // Clear the contact before dismissing a sheet or pushing a page.
            // Interactive taps call the same action immediately on release.
            await at(time-0.385)
            guard current() else { return }
            marked = key
            await at(time-0.032)
            guard current() else { return }
            marked = ""
            await at(time)
            guard current() else { return }
            event()
        }
        // Both actions work immediately. Only film mode schedules the user's tap.
        await at(0.42)
        guard current(), showingIncident, sheet == nil else { return }
        showLogin()
        for step in RBInboxEvent.opening {
            await at(step.time)
            guard current(), showingIncident, sheet == nil else { return }
            stageEvent(step.event)
        }
        guard film, showingIncident else { return }
        await hit("end",3.35) {
            if showingIncident { answer(false) }
        }
        guard checked, sheet == .login else { return }
        await hit("inspect",6.12) { inspect() }
        // Only recording mode drives the controls. Both routes use the same actions.
        guard current(), page == .timeline, sheet == nil else { return }
        await hit("profile-details",8.34) { sheet = .profileDetails }
        guard current(), sheet == .profileDetails else { return }
        await hit("close-profile",10.88) { sheet = nil }
        guard current(), page == .timeline, sheet == nil else { return }
        await hit("groups",11.86) { withAnimation(motion) {toggle(.chats)} }
        guard current(), page == .timeline, sheet == nil else { return }
        await hit("sent",12.66) { sheet = .sent }
        guard current(), sheet == .sent else { return }
        await hit("close-sent",14.76) { sheet = nil }
        await hit("remove-sent",15.71) { withAnimation(motion) {toggleMessages()} }
        guard current(), selected.contains(.chats), removeSent, sheet == nil else {return}
        await hit("choose",16.61) { propose() }
        guard current(), sheet == .confirm else { return }
        await hit("apply",18.65) { apply() }
        guard current(), page == .done else {return}
        await hit("done",22.18) {withAnimation(motion){ page = .inbox }}
    }
    func replay() async {
        guard sheet == nil, page == .inbox, !showingIncident else { return }
        section = 1
        showingArchive = false
        filter = "All"
        loginBackdrop = nil
        account = RBAccount()
        history = []
        checked = false
        token = UUID()
        started = false
        await begin(false,mode:.normal)
    }
}
