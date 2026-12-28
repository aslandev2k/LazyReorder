import SwiftUI

/// What the picture of a person does, however a page draws it: it is made of the initials, and it tells the name to
/// the tooltip and to VoiceOver.
///
/// ```swift
/// PersonPicture(name: person.name) { initials in
///     Text(initials).font(.caption.bold()).frame(width: 24, height: 24).border(.primary)
/// }
/// ```
struct PersonPicture<Picture: View>: View {
    let name: String
    @ViewBuilder let picture: (_ initials: String) -> Picture

    var body: some View {
        picture(Self.initials(of: name))
            .help(name)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
    }

    /// The first letters of the first and the last word.
    static func initials(of name: String) -> String {
        let words = name.split(separator: " ")
        let ends = words.count > 1 ? [words[0], words[words.count - 1]] : Array(words)
        return ends.compactMap(\.first).map { $0.uppercased() }.joined()
    }

    /// Which of a page's colors is this person's: the same name has the same one at each start of the app, which
    /// `hashValue` would not give.
    static func colorIndex(of name: String, colorCount: Int) -> Int {
        Int(name.unicodeScalars.reduce(UInt(0)) { $0 &* 31 &+ UInt($1.value) } % UInt(colorCount))
    }
}

#Preview {
    PersonPicture(name: "Ada Lovelace") { initials in
        Text(initials).font(.caption.bold()).frame(width: 24, height: 24).border(.primary)
    }
    .padding()
    .preferredColorScheme(.dark)
}
