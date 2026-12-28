/// The visitors' form of a children's science museum, always the same at the start.
enum FormData {
    static let start = FormQuestionnaire(groups: [
        FormGroup(id: .bank, blocks: bank),
        FormGroup(id: .aboutYou, blocks: aboutYou),
        FormGroup(id: .yourVisit, blocks: yourVisit),
        FormGroup(id: .closing, blocks: closing),
    ])

    private static let aboutYou = [
        FormBlock(id: "welcome", kind: .welcome, title: "Hello, explorer!", helpText: "A few questions about your day at the museum. Parents may help."),
        FormBlock(id: "name", kind: .shortText, title: "What should we call you?", helpText: "Your first name, or one you made up."),
        choice("age", "How old are you?", "It helps us build rooms for everybody.", ["Under 5", "5 to 7", "8 to 10", "11 to 13", "14 or older"]),
        choice("school", "Did you come with your school?", "Clubs and holiday camps count too.", ["Yes", "No"]),
        FormBlock(
            id: "class", kind: .shortText, title: "Which school, and which class?", helpText: "We write to your class about new rooms.",
            condition: FormCondition(questionID: "school", optionID: "Yes")
        ),
    ]

    private static let yourVisit = [
        FormBlock(id: "museum", kind: .picture, title: "This is us, seen from the playground."),
        FormBlock(id: "day", kind: .date, title: "Which day were you here?", helpText: "Your ticket has it, if you still have one."),
        choice("room", "Which room did you stay in the longest?", "Pick the one you did not want to leave.", [
            "Bubble Lab", "Gravity Hall", "Giant Gears", "The Dark Maze", "Under the Pond", "Planetarium", "Workshop",
        ]),
        FormBlock(
            id: "fun", kind: .rating, title: "How much fun was it?", helpText: "Climb as high as you like.",
            lowestGradeName: "Not much", highestGradeName: "Best day ever"
        ),
        choice("broken", "Did anything not work?", "Things that get touched all day get tired.", ["Yes", "No", "I'm not sure"]),
        FormBlock(
            id: "what broke", kind: .longText, title: "What was broken, and where was it?", helpText: "We fix it the same evening.",
            condition: FormCondition(questionID: "broken", optionID: "Yes")
        ),
    ]

    private static let closing = [
        FormBlock(
            id: "read out", kind: .statement, title: "Every idea gets read out loud",
            helpText: "On Monday mornings, by somebody in a lab coat. Last year a visitor of six asked for a slide between the floors. It opens in spring."
        ),
        FormBlock(id: "own room", kind: .longText, title: "If you could build a room here, what would be in it?", helpText: "Nothing is too big, too loud or too wet."),
        FormBlock(
            id: "again", kind: .rating, title: "Would you come again?", helpText: "The top step means tomorrow.",
            lowestGradeName: "Never", highestGradeName: "Tomorrow"
        ),
        FormBlock(
            id: "consent", kind: .consent, title: "May we keep your answers?",
            helpText: "Only we read them, and we delete them after a year. If you are under 16, ask a grown-up to tick the box.",
            options: [FormOption(id: "consent", text: "Yes, you may keep them")]
        ),
    ]

    private static let bank = [
        choice("travel", "How did you get here?", "The longest part of the way counts.", ["On foot", "By bike", "Bus or tram", "Train", "Car"]),
        FormBlock(id: "machine", kind: .shortText, title: "What is your favorite machine?", helpText: "It does not have to be one of ours."),
        FormBlock(
            id: "way", kind: .rating, title: "How easy was it to find your way around?", helpText: "Think of the stairs, too.",
            lowestGradeName: "I got lost", highestGradeName: "Easy"
        ),
        choice("café", "Did you eat at the café?", "The picnic room does not count.", ["Yes", "No"]),
        choice("meal", "What did you have?", "Pick the one you liked best.", ["Soup", "A sandwich", "Cake", "Just a drink"], shownFor: "café"),
        FormBlock(id: "surprise", kind: .longText, title: "Tell us about something that surprised you", helpText: "Three sentences are plenty."),
        FormBlock(id: "birthday", kind: .date, title: "When is your birthday?", helpText: "We send you a card with a riddle."),
        FormBlock(id: "planets", kind: .picture, title: "The Planetarium, open until eight on Fridays.", scene: .planets),
        choice("experiment", "Which experiment would you do again, right now?", "One only. We know it is hard.", [
            "Square bubbles", "Lightning in a jar", "The egg drop", "Walking on custard", "Invisible ink", "The dry ice volcano",
            "A bridge of paper", "Singing glasses", "The upside-down room",
        ]),
        FormBlock(id: "scientist", kind: .shortText, title: "What would you ask a scientist?", helpText: "We pass the best ones on."),
        FormBlock(
            id: "noise", kind: .rating, title: "How loud was it?", helpText: "Some rooms have quiet hours.",
            lowestGradeName: "Like a library", highestGradeName: "Like a rocket"
        ),
        choice("company", "Who came with you?", "Pick the most of them.", ["Parents", "Grandparents", "Friends", "Brothers or sisters", "My class", "Just me"]),
        choice("lift", "Did you use the lift?", "The glass one beside Giant Gears.", ["Yes", "No"]),
        FormBlock(
            id: "lift ease", kind: .rating, title: "How easy was the lift to use?", helpText: "Buttons, doors and room to turn.",
            lowestGradeName: "Hard", highestGradeName: "Easy", condition: FormCondition(questionID: "lift", optionID: "Yes")
        ),
        FormBlock(id: "last visit", kind: .date, title: "When were you here before?", helpText: "About is good enough."),
        FormBlock(id: "never change", kind: .longText, title: "What should we never change?", helpText: "We ask before each new floor plan."),
        FormBlock(
            id: "lost", kind: .statement, title: "Lost a glove?",
            helpText: "What we find lies in the green box at the cloakroom for a month. After that the workshop makes puppets out of it."
        ),
        FormBlock(id: "town", kind: .shortText, title: "Which town do you live in?", helpText: "The name is enough, no street."),
    ]

    private static func choice(_ id: String, _ title: String, _ helpText: String, _ options: [String], shownFor questionID: String? = nil) -> FormBlock {
        FormBlock(
            id: id, kind: .choice, title: title, helpText: helpText, options: options.map { FormOption(id: $0, text: $0) },
            condition: questionID.map { FormCondition(questionID: $0, optionID: "Yes") }
        )
    }
}
