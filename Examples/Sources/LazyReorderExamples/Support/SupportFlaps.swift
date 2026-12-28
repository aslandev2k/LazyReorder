import SwiftUI

/// The size of one flap, and of the letter on it.
struct SupportFlapSize: Hashable {
    let letterSize: CGFloat
    let width: CGFloat
    let height: CGFloat
    var gap: CGFloat = 1

    /// From one flap to the next.
    var pitch: CGFloat { width + gap }

    static let row = Self(letterSize: 14, width: 8.5, height: 20)
    static let signRow = Self(letterSize: 13.5, width: 8.5, height: 18)
    static let wideRow = Self(letterSize: 16, width: 10, height: 23)
    static let load = Self(letterSize: 21, width: 14, height: 27)
    static let count = Self(letterSize: 40, width: 27, height: 46, gap: 2)
}

/// Some flaps side by side that say one thing, such as a number or a subject.
struct SupportFlapField: Equatable {
    var text: String
    var x: CGFloat = 0
    let cellCount: Int
    var ink = SupportPaint.warmWhite
    var flap = SupportPaint.flap
    var axis = SupportPaint.graphiteAxis
    /// Numbers stand at the right end of their field, as on every board.
    var isRightAligned = false

    /// One letter for each flap. What is too long ends after a whole word.
    var letters: [Character] {
        var text = Array(text.uppercased())
        if text.count > cellCount {
            let end = text[...cellCount].lastIndex(of: " ") ?? cellCount
            text = Array(text[..<end])
            while let last = text.last, " ,.".contains(last) { text.removeLast() }
        }
        let blanks = [Character](repeating: " ", count: cellCount - text.count)
        return isRightAligned ? blanks + text : text + blanks
    }
}

/// One turn of the flaps, 0.4 s for all of them together, from left to right.
struct SupportFlapTurn: Equatable {
    enum From: Equatable {
        /// Over some other letters to the right one: the row shows something new.
        case otherLetters
        /// Once around, to the same letter: the row only came here, and can be read all the time.
        case sameLetters
        /// From what stood there. Flaps that keep their letter stand still.
        case text(String)
    }

    let start: Date
    let from: From

    static let duration = 0.4
    private static let durationOfOneFlap = 0.24
    private static let alphabet = Array("AEHKMNORSTX0123456789")

    var end: Date { start.addingTimeInterval(Self.duration) }

    /// The letter that goes, the one that comes, and how far the flap between them has fallen, from 0 to 1. `nil`: this
    /// flap stands still.
    /// - Parameter variation: another one for each field, so that no two of them roll over the same letters.
    func fall(of letter: Character, at place: Int, of cellCount: Int, was before: Character?, variation: Int = 0, now: Date) -> (from: Character, to: Character, share: Double)? {
        let delay = (Self.duration - Self.durationOfOneFlap) * Double(place) / Double(max(cellCount, 1))
        let share = min(max((now.timeIntervalSince(start) - delay) / Self.durationOfOneFlap, 0), 1)
        var letters = [letter, letter]
        switch from {
        case .sameLetters: if letter == " " { return nil }
        case .text: if before == letter { return nil } else { letters[0] = before ?? " " }
        case .otherLetters:
            // 8 and 5 share no divisor with the 21 letters: so all of them come by, and not the same three again and again.
            let first = (place &+ variation) &* 8 &+ Int(letter.unicodeScalars.first?.value ?? 0)
            letters = [Self.alphabet[first % Self.alphabet.count], Self.alphabet[(first &* 5 &+ 4) % Self.alphabet.count], letter]
        }
        let step = min(Int(share * Double(letters.count - 1)), letters.count - 2)
        return (letters[step], letters[step + 1], share * Double(letters.count - 1) - Double(step))
    }
}

/// Split flaps, all in one drawing: a flap that falls shows halves of two letters, which no `Text` does.
struct SupportFlaps: View {
    let fields: [SupportFlapField]
    let size: SupportFlapSize
    /// `nil` while nothing turns. Only then is there no clock that asks for a new picture with each frame.
    var turn: SupportFlapTurn?

    var body: some View {
        if let turn {
            TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in drawing(turn: turn, now: timeline.date) }
        } else {
            drawing(turn: nil, now: .distantPast)
        }
    }

    private func drawing(turn: SupportFlapTurn?, now: Date) -> some View {
        Canvas { canvas, canvasSize in
            canvas.withCGContext { context in
                let letters = SupportFlapLetters(size: size.letterSize)
                for field in fields {
                    draw(field, in: context, middle: (canvasSize.height / 2).rounded(), letters: letters, turn: turn, now: now)
                }
            }
        }
    }

    private func draw(
        _ field: SupportFlapField, in context: CGContext, middle: CGFloat, letters: SupportFlapLetters, turn: SupportFlapTurn?, now: Date
    ) {
        let characters = field.letters
        var before: [Character]?
        if case .text(let text) = turn?.from {
            var old = field
            old.text = text
            before = old.letters
        }
        let boxes = characters.indices.map { place in
            CGRect(x: field.x + CGFloat(place) * size.pitch, y: middle - size.height / 2, width: size.width, height: size.height)
        }
        context.setFillColor(field.flap.cgColor)
        context.fill(boxes)
        context.setFillColor(field.ink.cgColor)
        let variation = field.text.unicodeScalars.reduce(0) { ($0 * 3 + Int($1.value)) % 997 }
        for (place, box) in zip(characters.indices, boxes) {
            guard let fall = turn?.fall(of: characters[place], at: place, of: characters.count, was: before?[place], variation: variation, now: now) else {
                letters.draw(characters[place], in: box, of: context)
                continue
            }
            drawFalling(fall, in: box, of: context, field: field, letters: letters)
        }
        // The axis, where each flap is cut in two: one sees through to what is behind.
        context.setFillColor(field.axis.cgColor)
        context.fill(boxes.map { CGRect(x: $0.minX, y: middle - 0.5, width: $0.width, height: size.letterSize > 30 ? 1.5 : 0.5) })
    }

    /// Behind: the upper half of the new letter and the lower half of the old one. Before them the flap comes down: the
    /// old upper half gets flat, then the new lower half opens.
    private func drawFalling(
        _ fall: (from: Character, to: Character, share: Double), in box: CGRect, of context: CGContext, field: SupportFlapField,
        letters: SupportFlapLetters
    ) {
        let upper = CGRect(x: box.minX, y: box.minY, width: box.width, height: box.height / 2)
        let lower = upper.offsetBy(dx: 0, dy: box.height / 2)
        func half(_ letter: Character, _ area: CGRect, height: Double, isFalling: Bool) {
            context.saveGState()
            context.translateBy(x: 0, y: box.midY)
            context.scaleBy(x: 1, y: height)
            context.translateBy(x: 0, y: -box.midY)
            context.clip(to: area)
            if isFalling {
                context.setFillColor(field.flap.cgColor)
                context.fill(area)
                // The flap leans forward, away from the light above.
                context.setFillColor(CGColor(gray: 0, alpha: 0.35 * (1 - height)))
                context.fill(area)
            }
            context.setFillColor(field.ink.cgColor)
            letters.draw(letter, in: box, of: context)
            context.restoreGState()
        }
        half(fall.to, upper, height: 1, isFalling: false)
        half(fall.from, lower, height: 1, isFalling: false)
        let isUpperHalf = fall.share < 0.5
        let height = max(abs(cos(fall.share * .pi)), 0.02)
        half(isUpperHalf ? fall.from : fall.to, isUpperHalf ? upper : lower, height: height, isFalling: true)
        context.setFillColor(field.ink.cgColor)
    }
}
