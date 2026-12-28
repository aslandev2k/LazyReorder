/// The trip as it is when the page opens. Its dates are fixed, so it is the same trip on every day of the year.
nonisolated enum TripStart {
    static let baixa = TripArea(name: "Baixa", east: 0, north: 0)
    static let chiado = TripArea(name: "Chiado", east: -0.4, north: 0)
    static let bairroAlto = TripArea(name: "Bairro Alto", east: -0.7, north: 0.3)
    static let alfama = TripArea(name: "Alfama", east: 0.6, north: 0.1)
    static let graca = TripArea(name: "Graça", east: 0.5, north: 0.7)
    static let avenida = TripArea(name: "Avenida", east: -0.6, north: 1)
    static let estrela = TripArea(name: "Estrela", east: -2, north: 0.3)
    static let caisDoSodre = TripArea(name: "Cais do Sodré", east: -0.6, north: -0.5)
    static let alcantara = TripArea(name: "Alcântara", east: -3.6, north: -0.8)
    static let belem = TripArea(name: "Belém", east: -6, north: -1.4)
    static let xabregas = TripArea(name: "Xabregas", east: 2, north: 1.5)
    static let saldanha = TripArea(name: "Saldanha", east: -1.4, north: 2.9)
    static let parqueDasNacoes = TripArea(name: "Parque das Nações", east: 3.7, north: 6.3)
    static let airport = TripArea(name: "Airport", east: 0.2, north: 7)

    static let groups = days + ideas
    static let dates = "9 to 12 April"

    static let days = [
        TripGroup(id: "friday", title: "Friday", day: TripDay(number: 1, weekday: .friday, date: "9 April", starts: TripTime(6, 40)), entries: [
            TripEntry(id: "flight-in", name: "Flight from Newark lands", place: "The flight in", kind: .travel, area: airport, minutes: 50,
                      booking: .init(time: TripTime(6, 40), phrase: "The flight lands", role: .arrival), tip: "Two bags to wait for. The metro leaves from the hall."),
            TripEntry(id: "tarts-chiado", name: "Custard tarts at the counter", place: "The pastry shop", kind: .food, area: chiado, minutes: 30, price: 4,
                      opens: TripTime(8), closes: TripTime(23), tip: "Eat them standing, still warm, with cinnamon."),
            TripEntry(id: "castle", name: "São Jorge Castle", place: "The castle", kind: .sight, area: alfama, minutes: 75, price: 15,
                      opens: TripTime(9), closes: TripTime(21), tip: "Up by bus 737, down on foot. The peacocks are real."),
            TripEntry(id: "sardines", name: "Grilled sardines in Alfama", place: "The grill", kind: .food, area: alfama, minutes: 75, price: 18,
                      opens: TripTime(12), closes: TripTime(16), tip: "No sign on the door. Follow the smoke."),
            TripEntry(id: "hotel", name: "Hotel Rua da Prata, check-in", place: "The hotel", kind: .travel, area: baixa, minutes: 30,
                      booking: .init(time: TripTime(15), phrase: "The hotel expects you"), tip: "Ask for the back, away from the tram."),
            TripEntry(id: "viewpoint", name: "Viewpoint of Senhora do Monte", place: "The viewpoint", kind: .outdoors, area: graca, minutes: 45,
                      tip: "The highest one. All of the city, and the river behind it."),
            TripEntry(id: "fado", name: "Dinner and fado", place: "Dinner", kind: .food, area: alfama, minutes: 120, price: 55,
                      booking: .init(time: TripTime(20), phrase: "Dinner is"), tip: "Table for two, near the door. Quiet while they sing."),
        ]),
        TripGroup(id: "saturday", title: "Saturday", day: TripDay(number: 2, weekday: .saturday, date: "10 April", starts: TripTime(9, 30)), entries: [
            TripEntry(id: "jeronimos", name: "Jerónimos Monastery", place: "The monastery", kind: .sight, area: belem, minutes: 90, price: 18,
                      opens: TripTime(9, 30), closes: TripTime(18), closedOn: [.monday], tip: "The cloister first. The church can wait."),
            TripEntry(id: "market-hall", name: "Lunch in the market hall", place: "The market hall", kind: .food, area: caisDoSodre, minutes: 75, price: 22,
                      opens: TripTime(10), closes: TripTime(23, 30), tip: "One gets the seats, the other gets the octopus."),
            TripEntry(id: "boat", name: "Boat on the Tagus", place: "The boat", kind: .outdoors, area: caisDoSodre, minutes: 120, price: 32,
                      booking: .init(time: TripTime(14), phrase: "The boat leaves"), tip: "Pier 3. Sit on the left for the bridge."),
            TripEntry(id: "lx-factory", name: "Shops under the bridge", place: "The old factory", kind: .indoors, area: alcantara, minutes: 75,
                      opens: TripTime(10), closes: TripTime(20), tip: "A print works once. The bookshop kept a press."),
            TripEntry(id: "sunset", name: "Sunset at Santa Catarina", place: "The terrace", kind: .outdoors, area: bairroAlto, minutes: 60,
                      tip: "Bring a jacket, the wind turns when the sun goes."),
        ]),
        TripGroup(id: "sunday", title: "Sunday", day: TripDay(number: 3, weekday: .sunday, date: "11 April", starts: TripTime(9)), entries: []),
        TripGroup(id: "monday", title: "Monday", day: TripDay(number: 4, weekday: .monday, date: "12 April", starts: TripTime(8)), entries: [
            TripEntry(id: "tram-28", name: "Tram 28, end to end", place: "The tram", kind: .sight, area: baixa, minutes: 60, price: 3,
                      opens: TripTime(6), closes: TripTime(22), tip: "Before nine there are seats, and no one takes pictures."),
            TripEntry(id: "tins", name: "Sardine tins to take home", place: "The tin shop", kind: .indoors, area: baixa, minutes: 45, price: 24,
                      opens: TripTime(10), closes: TripTime(19), closedOn: [.sunday], tip: "They wrap each one in paper, and tie it."),
            TripEntry(id: "flight-home", name: "Flight home to Newark", place: "The flight home", kind: .travel, area: airport, minutes: 120,
                      booking: .init(time: TripTime(14, 30), phrase: "The flight home checks in", role: .departure), tip: "In the air by half past four."),
        ]),
    ]

    /// What a group of ideas has in it, for the sign at its name.
    static func kind(ofIdeasIn groupID: TripGroup.ID) -> TripKind? { ideas.first { $0.id == groupID }?.entries.first?.kind }

    static let ideas = [
        TripGroup(id: "sights", title: "Sights", entries: [
            TripEntry(id: "tile-museum", name: "National Tile Museum", place: "The tile museum", kind: .sight, area: xabregas, minutes: 90, price: 10,
                      opens: TripTime(10), closes: TripTime(18), closedOn: [.monday], tip: "The long wall shows the city before the earthquake."),
            TripEntry(id: "belem-tower", name: "Belém Tower", place: "The tower", kind: .sight, area: belem, minutes: 60, price: 15,
                      opens: TripTime(9, 30), closes: TripTime(18), closedOn: [.monday], tip: "One stair for all. Look for the stone rhinoceros."),
            TripEntry(id: "carmo", name: "Carmo Convent, open to the sky", place: "The convent", kind: .sight, area: chiado, minutes: 60, price: 7,
                      opens: TripTime(10), closes: TripTime(19), closedOn: [.sunday], tip: "The roof fell in 1755, and nobody put it back."),
            TripEntry(id: "pantheon", name: "National Pantheon", place: "The pantheon", kind: .sight, area: alfama, minutes: 45, price: 10,
                      opens: TripTime(10), closes: TripTime(18), closedOn: [.monday], tip: "Up to the terrace. It took 284 years to build."),
            TripEntry(id: "sao-roque", name: "Church of São Roque", place: "The church", kind: .sight, area: bairroAlto, minutes: 30,
                      opens: TripTime(10), closes: TripTime(18), closedOn: [.monday], tip: "Plain outside. Go in."),
        ]),
        TripGroup(id: "food", title: "Food", entries: [
            TripEntry(id: "bifana", name: "Bifana, standing up", place: "The sandwich bar", kind: .food, area: baixa, minutes: 30, price: 5,
                      opens: TripTime(9), closes: TripTime(20), closedOn: [.sunday], tip: "Pork, garlic, bread, mustard. Nothing else."),
            TripEntry(id: "seafood", name: "Clams and prawns by weight", place: "The seafood house", kind: .food, area: avenida, minutes: 90, price: 42,
                      opens: TripTime(12), closes: TripTime(23, 30), closedOn: [.monday], tip: "Take a number. End with the steak sandwich."),
            TripEntry(id: "ginjinha", name: "Ginjinha, one small glass", place: "The cherry bar", kind: .food, area: baixa, minutes: 30, price: 2,
                      opens: TripTime(9), closes: TripTime(22), tip: "With the cherry or without. With."),
            TripEntry(id: "arcades", name: "Coffee under the arcades", place: "The café", kind: .food, area: baixa, minutes: 45, price: 6,
                      opens: TripTime(8), closes: TripTime(23), closedOn: [.sunday], tip: "The poet's table is the one in the corner."),
            TripEntry(id: "petiscos", name: "Small plates and red wine", place: "The tavern", kind: .food, area: bairroAlto, minutes: 90, price: 28,
                      opens: TripTime(18), closes: TripTime(23), tip: "Six tables. Come at six."),
        ]),
        TripGroup(id: "outdoors", title: "Outdoors", entries: [
            TripEntry(id: "flea-market", name: "Feira da Ladra, the flea market", place: "The flea market", kind: .outdoors, area: graca, minutes: 75,
                      opens: TripTime(9), closes: TripTime(18), closedOn: [.monday, .wednesday, .thursday, .friday, .sunday], tip: "Old tiles are cheap here. Ask where they are from."),
            TripEntry(id: "ferry", name: "Ferry to Cacilhas and back", place: "The ferry", kind: .outdoors, area: caisDoSodre, minutes: 75, price: 3,
                      opens: TripTime(6), closes: TripTime(23), tip: "The best view of Lisbon costs as much as a coffee."),
            TripEntry(id: "estrela-garden", name: "Estrela garden, in the shade", place: "The garden", kind: .outdoors, area: estrela, minutes: 60,
                      opens: TripTime(7), closes: TripTime(23), tip: "A bandstand, a kiosk, and very old trees."),
            TripEntry(id: "bikes", name: "By bike along the river", place: "The bike hire", kind: .outdoors, area: caisDoSodre, minutes: 90, price: 12,
                      opens: TripTime(9), closes: TripTime(18, 30), tip: "Flat all the way, for once."),
            TripEntry(id: "arch", name: "On top of the Rua Augusta arch", place: "The arch", kind: .outdoors, area: baixa, minutes: 30, price: 4,
                      opens: TripTime(10), closes: TripTime(19), tip: "The square, the river, and the clock from behind."),
        ]),
        TripGroup(id: "rainy-day", title: "Rainy day", entries: [
            TripEntry(id: "oceanarium", name: "Oceanarium", place: "The oceanarium", kind: .indoors, area: parqueDasNacoes, minutes: 120, price: 25,
                      opens: TripTime(10), closes: TripTime(20), tip: "One tank, four oceans, two sea otters."),
            TripEntry(id: "gulbenkian", name: "Gulbenkian Museum", place: "The Gulbenkian", kind: .indoors, area: saldanha, minutes: 120, price: 14,
                      opens: TripTime(10), closes: TripTime(18), closedOn: [.tuesday], tip: "One man's taste, from Egypt to Lalique."),
            TripEntry(id: "bookshops", name: "The old bookshops of Chiado", place: "The bookshop", kind: .indoors, area: chiado, minutes: 60,
                      opens: TripTime(10), closes: TripTime(21), tip: "One of them has been open since 1732."),
            TripEntry(id: "coaches", name: "Coach Museum", place: "The coach museum", kind: .indoors, area: belem, minutes: 60, price: 8,
                      opens: TripTime(10), closes: TripTime(18), closedOn: [.monday], tip: "Gold, velvet, and no springs."),
        ]),
    ]
}
