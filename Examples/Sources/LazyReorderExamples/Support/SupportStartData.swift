import Foundation

/// The store as the shift begins: the same 10,000 requests at every start, made by a rule from a fixed seed.
nonisolated enum SupportStartData {
    static let queueCount = 10_000
    /// The times left are as of this moment.
    static let timeOfDay = "09:40"

    /// Off the main thread, so that the page is there before its requests are.
    @concurrent static func made() async -> SupportRequestStore { make() }

    static func make() -> SupportRequestStore {
        var random = SeededNumbers(state: 57)
        var requestsByList: [SupportListID: [SupportRequest]] = peoplesRequests
        requestsByList[.queue] = (0..<queueCount).map { place in
            let topic = SupportTopic.allCases.randomElement(using: &random) ?? .billing
            let subject = (subjects[topic]?.randomElement(using: &random) ?? "")
                .replacingOccurrences(of: "#", with: String(Int.random(in: 2_000...9_999, using: &random)))
            let isAnswered = place == 4 || Int.random(in: 0..<60, using: &random) == 0
            return SupportRequest(
                // 10,007 is a prime number, so no number comes twice.
                id: 40_000 + place * 7_919 % 10_007, subject: subject, customer: customers.randomElement(using: &random) ?? "",
                topic: topic, plan: ["Free", "Team", "Team", "Plus", "Corp"].randomElement(using: &random) ?? "",
                // The one with the least time left is the first, and none has more than 100 hours.
                minutesLeft: 4 + place * 59 / 100, isUrgent: !isAnswered && Int.random(in: 0..<8, using: &random) == 0,
                answeredBy: isAnswered ? ["Marta", "Jonas"].randomElement(using: &random) : nil
            )
        }
        return SupportRequestStore(people: people, requestsByList: requestsByList)
    }

    static let people = [
        SupportPerson(id: 1, name: "Priya Raman", topics: [.billing, .refund], limit: 8),
        SupportPerson(id: 2, name: "Tomás Herrera", topics: [.login, .api], limit: 6),
        SupportPerson(id: 3, name: "Ada Lindqvist", topics: [.shipping, .refund, .billing], limit: 8),
        SupportPerson(id: 4, name: "Kwame Mensah", topics: [.api, .login, .billing], limit: 5),
        SupportPerson(id: 5, name: "Yuki Tanaka", topics: [.shipping, .refund], limit: 6, awayUntil: "13:00"),
    ]

    private static let peoplesRequests: [SupportListID: [SupportRequest]] = [
        .person(1): [
            SupportRequest(id: 39_412, subject: "Paid, but still locked out", customer: "Nordlys Coffee", topic: .billing, plan: "Team", minutesLeft: 6, isUrgent: true, answeredBy: "Priya"),
            SupportRequest(id: 39_655, subject: "Refund went to a closed card", customer: "Juno Pharmacy", topic: .refund, plan: "Plus", minutesLeft: 18, isUrgent: true),
            SupportRequest(id: 39_207, subject: "Two invoices for one order", customer: "Atlas Climbing", topic: .billing, plan: "Free", minutesLeft: 41),
            SupportRequest(id: 39_731, subject: "Only half was paid back", customer: "Wren & Co", topic: .refund, plan: "Team", minutesLeft: 73),
        ],
        .person(2): [
            SupportRequest(id: 39_588, subject: "Whole team is locked out", customer: "Sundial Hotels", topic: .login, plan: "Corp", minutesLeft: 9, isUrgent: true, answeredBy: "Tomás"),
            SupportRequest(id: 39_160, subject: "Page 2 repeats page 1", customer: "Parallel Optics", topic: .api, plan: "Plus", minutesLeft: 52),
            SupportRequest(id: 39_844, subject: "Passkey fails in Safari", customer: "Lumen Press", topic: .login, plan: "Team", minutesLeft: 95),
        ],
        .person(4): [
            SupportRequest(id: 39_301, subject: "All calls return 403", customer: "Osprey Freight", topic: .api, plan: "Corp", minutesLeft: 3, isUrgent: true, answeredBy: "Kwame"),
            SupportRequest(id: 39_477, subject: "Webhooks arrive twice", customer: "Kite & Kettle", topic: .api, plan: "Team", minutesLeft: 22, isUrgent: true),
            SupportRequest(id: 39_090, subject: "Token stops after an hour", customer: "Studio Okapi", topic: .api, plan: "Plus", minutesLeft: 47),
            SupportRequest(id: 39_912, subject: "Invite link has expired", customer: "Pinecrest School", topic: .login, plan: "Free", minutesLeft: 88),
            SupportRequest(id: 39_633, subject: "Move us to yearly billing", customer: "Velvet Records", topic: .billing, plan: "Team", minutesLeft: 140),
        ],
        .person(5): [
            SupportRequest(id: 39_266, subject: "Box arrived empty", customer: "Maple Hardware", topic: .shipping, plan: "Team", minutesLeft: 64),
            SupportRequest(id: 39_720, subject: "Return label won't print", customer: "Casa Verde", topic: .refund, plan: "Free", minutesLeft: 180),
        ],
    ]

    private static let subjects: [SupportTopic: [String]] = [
        .billing: [
            "Charged twice in November", "Invoice # has the wrong VAT", "Card declined, plan still on", "Move us to yearly billing",
            "Receipt without company name", "Price went up with no notice", "Billed for 3 seats, we use 2", "Can't open invoice #",
            "Coupon was not taken off", "Need a quote for 40 seats", "Paid, but still locked out", "Two invoices for one order",
            "Put our PO on invoice #", "Billed in USD, not in EUR",
        ],
        .login: [
            "Reset mail never arrives", "Code from the app is refused", "Locked out after 5 tries", "Single sign-on goes in circles",
            "New phone, no backup codes", "Owner left, no one gets in", "Logged out every 10 minutes", "Invite link has expired",
            "Can't change my e-mail", "Two accounts, one address", "Passkey fails in Safari", "Whole team is locked out", "Login page stays blank",
        ],
        .shipping: [
            "Parcel # stuck in Leipzig", "Box arrived empty", "Wrong size in the box", "Tracking has not moved", "Send # to a new address",
            "Customs wants another form", "Left with a neighbour, gone", "Half of order # is missing", "Labels print blank",
            "Pick-up was missed twice", "Can it come before Friday?", "Glass broken on arrival",
        ],
        .api: [
            "Webhooks arrive twice", "Error 500 on /orders", "Rate limit since this morning", "Token stops after an hour",
            "Page 2 repeats page 1", "Dates come back in UTC", "Sandbox rejects test cards", "Need a field for the tax ID",
            "Export stops after 30 s", "Signature check fails", "Stock is 2 hours behind", "All calls return 403",
        ],
        .refund: [
            "Refund # is still not here", "Sent back, no money yet", "Refund went to a closed card", "Only half was paid back",
            "Cancelled in time, still paid", "Return label won't print", "Refund for a broken lamp", "Credit instead of money",
            "Shop closed, need a refund", "Wrong order was refunded",
        ],
    ]

    private static let customers = [
        "Halden Cycles", "Marlowe & Finch", "Nordlys Coffee", "Juno Pharmacy", "Atlas Climbing", "Brightwater Dental", "Casa Verde",
        "Osprey Freight", "Lumen Press", "Tidewater Books", "Kite & Kettle", "Fjord Outdoor", "Pinecrest School", "Studio Okapi",
        "Harbour Vets", "Velvet Records", "Quarry Street Gym", "Maple Hardware", "Bluebird Travel", "Orchard Eyewear",
        "Sable Interiors", "Foxglove Flowers", "Ember Ceramics", "Riva Sailing", "Copperline Tools", "Mossgate Farm",
        "Parallel Optics", "Sundial Hotels", "Wren & Co", "Ivory Key Pianos", "Lantern Theatre", "Saltmarsh Bakery",
    ]
}

/// The same numbers at every start, which the system's own generator does not give.
private nonisolated struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
