import LazyReorder

/// What a request is about, and what a person knows.
nonisolated enum SupportTopic: String, CaseIterable, Identifiable, Sendable {
    case billing = "Billing", login = "Login", shipping = "Shipping", api = "API", refund = "Refund"

    var id: Self { self }
    var title: String { rawValue }
}

/// One request of a customer. Its `id` is the number that people read to each other.
nonisolated struct SupportRequest: Identifiable, Equatable, Sendable {
    let id: Int
    let subject: String
    let customer: String
    let topic: SupportTopic
    let plan: String
    let minutesLeft: Int
    var isUrgent = false
    /// Who is writing the answer right now. The request is locked for that long.
    var answeredBy: String?
    /// What a search looks through, made once. Made anew for each letter that is typed, it would cost 1.5 ms more for
    /// 10,000 requests (6 ms in place of 4.5, release build).
    let searchedText: String

    init(
        id: Int, subject: String, customer: String, topic: SupportTopic, plan: String, minutesLeft: Int, isUrgent: Bool = false,
        answeredBy: String? = nil
    ) {
        self.id = id
        self.subject = subject
        self.customer = customer
        self.topic = topic
        self.plan = plan
        self.minutesLeft = minutesLeft
        self.isUrgent = isUrgent
        self.answeredBy = answeredBy
        searchedText = "\(id) \(subject) \(customer)".lowercased()
    }

    var isLocked: Bool { answeredBy != nil }
    /// Hours and minutes, as "0:07" or "31:40".
    var timeLeft: String { "\(minutesLeft / 60):\(minutesLeft % 60 < 10 ? "0" : "")\(minutesLeft % 60)" }
}

/// Someone on duty. Their `id` is the number of their gate, and the key that sends a request there.
nonisolated struct SupportPerson: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let topics: [SupportTopic]
    let limit: Int
    /// When they are back, for someone who is away.
    var awayUntil: String?

    var isAway: Bool { awayUntil != nil }
    var firstName: String { String(name.prefix { $0 != " " }) }
}

/// Where a request can be: these are the groups of the page's container.
nonisolated enum SupportListID: Hashable, Sendable {
    case queue
    case person(SupportPerson.ID)
}

typealias SupportMove = LazyReorderMove<SupportRequest.ID, SupportListID>
