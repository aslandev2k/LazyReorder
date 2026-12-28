/// The board as it is at each start: a payments team, one week before the holidays.
enum KanbanData {
    static let personNames = ["Mira Okafor", "Jonas Weber", "Ada Lindqvist", "Tomas Rey", "Priya Nair"]

    static let columns = [
        KanbanColumn(id: .backlog, cards: [
            KanbanCard(id: "PAY-171", title: "Decide which banks we drop in 2027", labels: [.payouts], priority: .high, personName: "Mira Okafor", dueDate: .january(8), commentCount: 14, isPinned: true),
            KanbanCard(id: "PAY-168", title: "Show the exchange rate before a customer confirms", labels: [.checkout], personName: "Ada Lindqvist", doneSubtaskCount: 0, subtaskCount: 4, commentCount: 3),
            KanbanCard(id: "PAY-166", title: "Split one payment over two cards", labels: [.checkout, .mobile], personName: "Tomas Rey", subtaskCount: 6, commentCount: 9),
            KanbanCard(id: "PAY-163", title: "Pay out on Saturdays", labels: [.payouts], personName: "Jonas Weber", commentCount: 2, blockedBy: "the bank's weekend window"),
            KanbanCard(id: "PAY-160", title: "Export the ledger as one file for each month", labels: [.ledger], personName: "Priya Nair", subtaskCount: 3),
            KanbanCard(id: "PAY-159", title: "Remember the last card on a shared tablet, but never its number", labels: [.mobile, .fraud], personName: "Ada Lindqvist", commentCount: 6),
            KanbanCard(id: "PAY-157", title: "Receipts in Portuguese", labels: [.checkout], personName: "Tomas Rey", subtaskCount: 2),
            KanbanCard(id: "PAY-154", title: "Warn a shop before its reserve runs out", labels: [.payouts, .ledger], personName: "Mira Okafor", dueDate: .january(15), commentCount: 1),
            KanbanCard(id: "PAY-151", title: "Retire the old refund form", labels: [.checkout], personName: "Jonas Weber", subtaskCount: 5),
            KanbanCard(id: "PAY-148", title: "Name the fee on every statement line", labels: [.ledger], personName: "Priya Nair", commentCount: 4),
            KanbanCard(id: "PAY-144", title: "Ask for a second factor only when the amount is unusual", labels: [.fraud], personName: "Ada Lindqvist", doneSubtaskCount: 1, subtaskCount: 3, commentCount: 7),
            KanbanCard(id: "PAY-139", title: "Dark receipts", labels: [.mobile], personName: "Tomas Rey"),
        ]),
        KanbanColumn(id: .ready, cards: [
            KanbanCard(id: "PAY-138", title: "Renew the card network certificate", labels: [.checkout], priority: .urgent, personName: "Jonas Weber", dueDate: .december(18), doneSubtaskCount: 1, subtaskCount: 3, commentCount: 5, isPinned: true),
            KanbanCard(id: "PAY-142", title: "Refund a part of an order", labels: [.checkout, .ledger], priority: .high, personName: "Mira Okafor", dueDate: .december(21), subtaskCount: 5, commentCount: 8),
            KanbanCard(id: "PAY-145", title: "Hold payouts to a bank account that is new", labels: [.fraud, .payouts], personName: "Priya Nair", dueDate: .december(22), subtaskCount: 4, commentCount: 2),
            KanbanCard(id: "PAY-147", title: "Tap to pay on the new phones", labels: [.mobile], personName: "Tomas Rey", commentCount: 3, blockedBy: "the test devices"),
            KanbanCard(id: "PAY-150", title: "Say why a card was declined", labels: [.checkout], personName: "Ada Lindqvist", dueDate: .january(6), subtaskCount: 2, commentCount: 11),
            KanbanCard(id: "PAY-153", title: "Round the tax once, at the end", labels: [.ledger], personName: "Priya Nair", subtaskCount: 1),
        ]),
        KanbanColumn(id: .inProgress, cards: [
            KanbanCard(id: "PAY-134", title: "Match bank transfers by their reference", labels: [.ledger], personName: "Jonas Weber", dueDate: .december(15), doneSubtaskCount: 2, subtaskCount: 6, commentCount: 4),
            KanbanCard(id: "PAY-129", title: "Shops are paid twice after a timeout", labels: [.payouts, .ledger], priority: .urgent, personName: "Priya Nair", dueDate: .december(16), doneSubtaskCount: 3, subtaskCount: 4, commentCount: 23),
            KanbanCard(id: "PAY-136", title: "Keep the basket when the bank's page fails", labels: [.checkout, .mobile], priority: .high, personName: "Ada Lindqvist", dueDate: .december(18), doneSubtaskCount: 1, subtaskCount: 3, commentCount: 6, blockedBy: "PAY-138"),
        ]),
        KanbanColumn(id: .review, cards: [
            KanbanCard(id: "PAY-126", title: "Block a stolen card within one minute", labels: [.fraud], priority: .high, personName: "Tomas Rey", dueDate: .december(17), doneSubtaskCount: 5, subtaskCount: 5, commentCount: 12),
            KanbanCard(id: "PAY-131", title: "Close the books on the 31st without a night shift", labels: [.ledger], personName: "Mira Okafor", dueDate: .december(23), doneSubtaskCount: 4, subtaskCount: 4, commentCount: 9),
            KanbanCard(id: "PAY-133", title: "One checkout for web and app", labels: [.checkout, .mobile], personName: "Ada Lindqvist", dueDate: .december(14), doneSubtaskCount: 5, subtaskCount: 6, commentCount: 17, isLocked: true),
        ]),
        KanbanColumn(id: .testing, cards: [
            KanbanCard(id: "PAY-124", title: "Send payouts in the shop's own currency", labels: [.payouts], personName: "Jonas Weber", dueDate: .december(17), doneSubtaskCount: 6, subtaskCount: 6, commentCount: 5),
        ]),
        KanbanColumn(id: .done, cards: [
            KanbanCard(id: "PAY-121", title: "Show the fee before the shop agrees to it", labels: [.checkout], personName: "Mira Okafor", dueDate: .december(16), doneSubtaskCount: 3, subtaskCount: 3, commentCount: 6),
            KanbanCard(id: "PAY-118", title: "Find a payment by the last four digits", labels: [.ledger], personName: "Priya Nair", doneSubtaskCount: 2, subtaskCount: 2, commentCount: 1),
            KanbanCard(id: "PAY-117", title: "Stop asking for the postcode twice", labels: [.checkout], personName: "Ada Lindqvist", commentCount: 3),
            KanbanCard(id: "PAY-115", title: "Freeze a shop that is under review", labels: [.fraud], priority: .high, personName: "Tomas Rey", doneSubtaskCount: 4, subtaskCount: 4, commentCount: 10),
            KanbanCard(id: "PAY-112", title: "Payout calendar for bank holidays", labels: [.payouts], personName: "Jonas Weber", doneSubtaskCount: 1, subtaskCount: 1),
            KanbanCard(id: "PAY-110", title: "Larger digits on the card form", labels: [.mobile], personName: "Ada Lindqvist", commentCount: 2),
            KanbanCard(id: "PAY-107", title: "Audit log for every manual entry", labels: [.ledger], personName: "Priya Nair", doneSubtaskCount: 5, subtaskCount: 5, commentCount: 8, isLocked: true),
            KanbanCard(id: "PAY-104", title: "Undo a refund within ten minutes", labels: [.checkout, .ledger], personName: "Mira Okafor", doneSubtaskCount: 3, subtaskCount: 3, commentCount: 4),
        ]),
    ]
}
