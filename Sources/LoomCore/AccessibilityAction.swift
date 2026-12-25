package struct LoomAccessibilityAction {
    package let name: String
    package let handler: () -> Bool

    package init(name: String, handler: @escaping () -> Bool) {
        self.name = name
        self.handler = handler
    }
}

public struct LoomNamedAction: Equatable {
    public let name: String
    public let index: Int
    public let action: Int32

    public init(name: String, index: Int, action: Int32) {
        self.name = name
        self.index = index
        self.action = action
    }

    public static func offered(by e: Element) -> [LoomNamedAction] {
        guard let action = e.style.onAccessibilityAction, !e.style.disabled else { return [] }
        return names(of: e).enumerated().compactMap { index, name in
            name.isEmpty ? nil : LoomNamedAction(name: name, index: index, action: action)
        }
    }

    public func isOffered(by e: Element) -> Bool {
        guard !e.style.disabled, !e.style.hidden, e.style.onAccessibilityAction == action else { return false }
        let names = Self.names(of: e)
        return names.indices.contains(index) && names[index] == name
    }

    private static func names(of e: Element) -> [String] {
        let names = e.style.accessibilityActions
        return names.isEmpty ? [e.style.accessibilityAction] : names
    }
}

public extension Element {
    var takesSliderSteps: Bool { kind == .slider && !style.disabled && isInteractive }
    func takesAccessibilityActions(interactive: Bool, trust: LoomTrust, link: Bool, hasAdjustables: Bool) -> (press: Bool, adjust: Bool, edit: Bool) {
        let steps = takesSliderSteps || kind == .stepSlider && interactive
        return ((trust == .app && style.onAccessibilityPress != nil || link) ? !style.disabled : interactive, steps || hasAdjustables && style.onAccessibilityAdjust != nil && !style.disabled, steps)
    }
}

public enum LoomSwipeAction {
    public static func offered(to e: Element) -> (row: Element, options: [LoomSwipeOptionFields])? {
        offered(to: e, excluding: LoomNamedAction.offered(by: e))
    }

    fileprivate static func offered(to e: Element, excluding named: [LoomNamedAction]) -> (row: Element, options: [LoomSwipeOptionFields])? {
        var row: Element? = e
        while let x = row, x.style.onReveal == nil { row = x.parent }
        guard let row, !row.style.disabled else { return nil }
        return (row, options(of: row).filter { option in !option.title.isEmpty && !named.contains { $0.name == option.title } })
    }

    public static func action(for id: String, of row: Element) -> Int32? {
        guard !row.style.disabled, let action = row.style.onReveal, options(of: row).contains(where: { $0.id == id }) else { return nil }
        return action
    }

    private static func options(of row: Element) -> [LoomSwipeOptionFields] {
        guard case let .record(fields) = row.style.reveal, !LoomSwipeOptionLists.drags(fields) else { return [] }
        let lists = LoomSwipeOptionLists(fields)
        return LoomSwipeOptionFields.list(lists.leading) + LoomSwipeOptionFields.list(lists.trailing)
    }
}

public struct LoomAccessibilityActions {
    public enum Command: Equatable {
        case move(Int)
        case swipe(id: String, action: Int32)
        case chart(ChartAccessibility.Step)
        case named(LoomNamedAction)
    }

    public private(set) var names: [String] = []
    public private(set) weak var row: Element?
    private var commands: [Command] = []
    private var controlsAt = 0

    public init(hostedNames: [String] = []) {
        names = hostedNames
    }

    public init(for e: Element, moves: [ReorderMove.Action], charts: [(name: String, step: ChartAccessibility.Step)]) {
        let named = LoomNamedAction.offered(by: e)
        let swipe = LoomSwipeAction.offered(to: e, excluding: named)
        let count = moves.count + (swipe?.options.count ?? 0) + charts.count + named.count
        names.reserveCapacity(count)
        commands.reserveCapacity(count)
        for move in moves { append(move.name, .move(move.offset)) }
        if let (target, options) = swipe, let action = target.style.onReveal, !options.isEmpty {
            row = target
            for option in options { append(option.title, .swipe(id: option.id, action: action)) }
        }
        controlsAt = commands.count
        for chart in charts { append(chart.name, .chart(chart.step)) }
        for item in named { append(item.name, .named(item)) }
    }

    private mutating func append(_ name: String, _ command: Command) {
        names.append(name)
        commands.append(command)
    }

    public func selection(at value: Double, matching current: @autoclosure () -> Self) -> Command? {
        guard let index = Int(exactly: value), commands.indices.contains(index) else { return nil }
        let other = current()
        guard row === other.row, commands == other.commands, names == other.names else { return nil }
        return commands[index]
    }

    package func actions(controls: [LoomAccessibilityAction], perform: @escaping (Command) -> Bool) -> [LoomAccessibilityAction] {
        var actions = zip(names, commands).map { name, command in
            LoomAccessibilityAction(name: name) { perform(command) }
        }
        actions.insert(contentsOf: controls, at: controlsAt)
        return actions
    }
}
