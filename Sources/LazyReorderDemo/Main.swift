import Foundation

@main enum Main {
    static func main() {
        do {
            switch try DemoCommand.parse(Array(CommandLine.arguments.dropFirst())) {
            case .window: DemoApp.main()
            case .help: print(DemoCommand.helpText)
            case .probe: RunApp.start(.probe)
            case .measure(let measure): RunApp.start(.measure(measure))
            case .check(let name): RunApp.start(.check(name))
            case .firstPress(let heights): RunApp.start(.firstPress(heights))
            case .scroll(let drops, let readers): RunApp.start(.scroll(drops: drops, readers: readers))
            }
        } catch {
            print("\(error.message)\n\n\(DemoCommand.helpText)")
            exit(2)
        }
    }
}
