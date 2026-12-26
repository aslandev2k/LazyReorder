import Foundation

@main enum Main {
    static func main() {
        do {
            switch try Options.parse(Array(CommandLine.arguments.dropFirst())) {
            case .window: DemoApp.main()
            case .help: print(Options.helpText)
            case .probe: RunApp.start(.probe)
            case .measure(let measure): RunApp.start(.measure(measure))
            case .check(let name): RunApp.start(.check(name))
            case .firstPress(let heights): RunApp.start(.firstPress(heights))
            case .scroll(let drops): RunApp.start(.scroll(drops: drops))
            }
        } catch {
            print("\(error.message)\n\n\(Options.helpText)")
            exit(2)
        }
    }
}
