import LazyReorder

/// What a request is about, and what a person knows.
nonisolated enum SupportTopic: String, CaseIterable, Identifiable, Sendable {
    case billing = "Billing", login = "Login", shipping = "Shipping", api = "API", refund = "Refunds"

    var id: Self { self }
    var title: String { rawValue }
    /// As it is written inside a sentence.
    var words: String { self == .api ? title : title.lowercased() }
}

/// One request of a customer. Its `id` is the number that people read to each other.
nonisolated struct SupportRequest: Identifiable, Equatable, Sendable {
    let id: Int
    let subject: String
    let customer: String
    let topic: SupportTopic
    let plan: String
    let minutesLeft: Int
    var isImportant = false
    /// Who is writing the answer right now. The request is locked for that long.
    var answeredBy: String?
    /// What a search looks through, made once. Made anew for each letter that is typed, it would cost 1.5 ms more for
    /// 10,000 requests (6 ms in place of 4.5, release build).
    let searchedText: String

    init(
        id: Int, subject: String, customer: String, topic: SupportTopic, plan: String, minutesLeft: Int, isImportant: Bool = false,
        answeredBy: String? = nil
    ) {
        self.id = id
        self.subject = subject
        self.customer = customer
        self.topic = topic
        self.plan = plan
        self.minutesLeft = minutesLeft
        self.isImportant = isImportant
        self.answeredBy = answeredBy
        searchedText = "\(id) \(subject) \(customer)".lowercased()
    }

    /// The answer is due in a moment, and nobody is at it.
    var isNearlyDue: Bool { minutesLeft <= 5 && !isLocked }
    var isLocked: Bool { answeredBy != nil }
}

/// Someone on duty. Their `id` is the key that gives them a request.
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
