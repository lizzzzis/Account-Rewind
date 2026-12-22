import Foundation

enum RBItem: Int, CaseIterable, Identifiable {
    case identity, bio, number, folders, archive, chats
    var id: Int { rawValue }
    var name: String { ["Name and Photo","Bio","Phone Number Visibility","Chat Folders","Archived Chats","Chats"][rawValue] }
    var icon: String { ["person.fill","text.alignleft","lock.fill","folder.fill","archivebox.fill","bubble.left.and.bubble.right.fill"][rawValue] }
}
// Synthetic activity is independent of the settings snapshot. A sent message
// is never part of a checkpoint. Only an explicit, reviewed plan removes one.
struct RBOutgoing: Identifiable, Equatable {
    let messageID = UUID()
    let id: Int // peer ID, shared with the existing dialog
    let recipient: String
    let time: String
    let text: String
    // UI fixtures only. There is no link, network or message transport.
    static let preview = "Open this link for a surprise 🎁"
    static let sample = [
        Self(id: 2, recipient: "Alice 🫧", time: "9:41", text: preview),
        Self(id: 11, recipient: "Alex Chen", time: "9:41", text: preview),
        Self(id: 10, recipient: "Mia", time: "9:41", text: preview)
    ]
}
enum RBNewGroup: Int, CaseIterable, Identifiable {
    case scam = 100, spam
    var id: Int { rawValue }
    var name: String { self == .scam ? "SCAM" : "SPAM" }
}

// One sequence drives both the staged arrivals and the newest-first inbox.
// The membership set alone does not capture the order of mixed activity.
enum RBInboxEvent: Equatable {
    case joined(RBNewGroup)
    case sent(RBOutgoing)

    static let opening: [(time: Double, event: RBInboxEvent)] = [
        (0.76, .joined(.scam)),
        (1.19, .sent(RBOutgoing.sample[0])),
        (1.62, .sent(RBOutgoing.sample[1])),
        (2.05, .joined(.spam)),
        (2.48, .sent(RBOutgoing.sample[2]))
    ]
}
struct RBProfile: Equatable {
    let channel = "Film Notes"
    var joined: Set<RBNewGroup> = []
    // All 17 original dialogs count, including the two in the archive.
    var chatCount: Int { 17 + joined.count }
    var name = "Iris Reed"
    var photo = "lina"
    var bio = "Photographer in Berlin"
    var numberVisible = false
    var folders = ["Friends","Work","Trips"]
    var archived: Set<Int> = [4,5]
    func label(_ item: RBItem) -> String {
        switch item {
        case .chats: return "\(chatCount) chats"
        case .identity: return name
        case .bio: return bio
        case .number: return numberVisible ? "Everybody" : "Nobody"
        case .folders: return "\(folders.count) " + (folders.count == 1 ? "folder" : "folders")
        case .archive: return "\(archived.count) chats"
        }
    }
    mutating func copy(_ field: RBItem, from source: Self) {
        switch field {
        case .chats: joined.formIntersection(source.joined)
        case .identity: name = source.name; photo = source.photo
        case .bio: bio = source.bio
        case .number: numberVisible = source.numberVisible
        case .folders: folders = source.folders
        case .archive: archived = source.archived
        }
    }
}
enum RBIncident: String, CaseIterable, Identifiable {
    case normal = "Unknown login", fresh = "New device • 24-hour limit", missing = "No recovery points"
    case changed = "Change during review", network = "Session still active", other = "Different account"
    case expired = "Access expired", write = "Restore interrupted"
    var id:String { rawValue }
}
enum RBDenial: String, Error {
    case expired = "Sign in again on a trusted device."
    case notOwner = "This recovery point belongs to another account."
    case stillActive = "This session is still active. End it before restoring settings."
    case recent = "You just signed in. Use an earlier trusted device or wait until this session is 24 hours old."
    case changed = "Settings changed during review. Check the latest values before trying again."
    case write = "Settings could not be saved. Nothing changed."
    case unavailable = "No recovery point is available. You can still check your privacy settings."
    case invalid = "Select at least one available change."
}
struct RBPoint: Identifiable {
    let id = UUID()
    let owner: UUID
    let time: String
    let reason: String
    let profile: RBProfile
}
struct RBPlan {
    let id = UUID()
    let account: UUID
    let revision: Int
    let point: UUID
    let fields: Set<RBItem>
    let messages: [RBOutgoing]
}
struct RBAccount {
    enum Status { case pending, recognized, ended }
    let owner = UUID()
    private(set) var signedIn: UUID?
    private(set) var profile = RBProfile()
    private(set) var outgoing = [RBOutgoing]()
    // Separate in-memory deliveries let tests verify both sides independently.
    private(set) var recipientCopies = [UUID:RBOutgoing]()
    private(set) var points: [RBPoint] = []
    private(set) var status = Status.pending
    private(set) var revision = 0
    private(set) var activePlan: RBPlan?
    let mode: RBIncident
    // Only the simulated Windows session writes these incident records.
    private var changedByLogin = Set<RBItem>()
    private var sessionValues = RBProfile()
    private var started = false
    init(_ mode: RBIncident = .normal) {
        self.mode = mode
        signedIn = owner
    }
    private mutating func save(_ time:String,_ reason:String) {
        if mode != .missing {
            points.append(RBPoint(owner:owner,time:time,reason:reason,profile:profile))
        }
    }
    mutating func newLogin(staged: Bool = false) {
        guard !started else { return }
        started = true
        save("9:41 AM","Before Windows login")
        profile.bio = "Message me for offers"
        profile.numberVisible = true
        if !staged {
            profile.joined = Set(RBNewGroup.allCases)
            outgoing = RBOutgoing.sample
            for item in outgoing { recipientCopies[item.messageID] = item }
        }
        profile.name = "Iris FreeMoney"
        profile.photo = "FreeMoney"
        profile.folders = ["Work"]
        profile.archived = [2,3,4,5,10,11]
        changedByLogin = [.identity, .bio, .number, .folders, .archive]
        if !profile.joined.isEmpty { changedByLogin.insert(.chats) }
        sessionValues = profile
        revision += 1
        if mode == .other { signedIn = UUID() }
    }
    // Only the offline scenario can stage this whitelisted sample activity.
    // Once a decision is made, later events cannot be added to the incident.
    mutating func stageGroup(_ group: RBNewGroup) {
        guard started, status == .pending, signedIn == owner else { return }
        if profile.joined.insert(group).inserted { changedByLogin.insert(.chats); sessionValues.joined.insert(group); revision += 1 }
    }
    mutating func stagePreview(_ item: RBOutgoing) {
        guard started, status == .pending, signedIn == owner,
              RBOutgoing.sample.contains(item), !outgoing.contains(item) else { return }
        outgoing.append(item)
        recipientCopies[item.messageID] = item
        revision += 1
    }
    private func check() throws {
        guard let signedIn else { throw RBDenial.expired }
        guard signedIn == owner else { throw RBDenial.notOwner }
        guard started else { throw RBDenial.unavailable }
    }
    mutating func decide(known:Bool) throws {
        try check()
        guard status == .pending else { throw RBDenial.changed }
        if known { status = .recognized; return }
        if mode == .fresh { throw RBDenial.recent }
        if mode == .network { throw RBDenial.stillActive }
        status = .ended
    }
    func history() throws -> [RBPoint] {
        try check()
        guard status == .ended else { throw RBDenial.stillActive }
        guard !points.isEmpty else { throw RBDenial.unavailable }
        guard points.allSatisfy({ $0.owner == owner }) else { throw RBDenial.notOwner }
        return points
    }
    func changes(_ point: RBPoint) -> Set<RBItem> {
        guard point.owner == owner, status == .ended, signedIn == owner else {return []}
        guard points.count == 1, point.id == points.first?.id else { return [] }
        return Set(changedByLogin.filter { field in
            var latest = profile
            latest.copy(field,from:sessionValues)
            guard latest == profile else {return false}
            var value = profile
            value.copy(field,from:point.profile)
            return profile != value
        })
    }
    private func matchesReview(_ messages:[RBOutgoing]) -> Bool {
        guard !messages.isEmpty else { return true }
        return messages == outgoing && Set(messages.map(\.messageID)).count == messages.count
            && messages.allSatisfy { recipientCopies[$0.messageID] == $0 }
    }
    mutating func propose(_ id:UUID, fields:Set<RBItem>, removing messages:[RBOutgoing] = []) throws -> RBPlan {
        guard let point = try history().first(where:{$0.id == id}) else { throw RBDenial.unavailable }
        guard !fields.isEmpty || !messages.isEmpty, fields.isSubset(of:changes(point)), matchesReview(messages) else { throw RBDenial.invalid }
        let plan = RBPlan(account:owner,revision:revision,point:id,fields:fields,messages:messages)
        activePlan = plan
        return plan
    }
    mutating func cancel() { activePlan = nil }
    mutating func editBio(_ value:String) { profile.bio = value; revision += 1 }
    mutating func signOut() { signedIn = nil; activePlan = nil }
    mutating func apply(_ id:UUID) throws -> Int {
        let saved = try history()
        guard let plan = activePlan, plan.account == owner, id == plan.id, plan.revision == revision,
              let point = saved.first(where:{$0.id == plan.point}),
              !plan.fields.isEmpty || !plan.messages.isEmpty, matchesReview(plan.messages),
              plan.fields.isSubset(of:changes(point)) else { throw RBDenial.changed }
        activePlan = nil
        var next = profile
        for item in plan.fields { next.copy(item,from:point.profile) }
        guard mode != .write else { throw RBDenial.write }
        let reviewedIDs = Set(plan.messages.map(\.messageID))
        profile = next
        outgoing.removeAll { reviewedIDs.contains($0.messageID) }
        for id in reviewedIDs { recipientCopies.removeValue(forKey:id) }
        revision += 1
        return plan.fields.count
    }
}
