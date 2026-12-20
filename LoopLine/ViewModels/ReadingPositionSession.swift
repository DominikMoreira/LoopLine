struct ReadingPositionSession<Position: Equatable> {
    private(set) var storedPosition: Position
    private var hasLocalNavigation = false

    init(position: Position) {
        storedPosition = position
    }

    mutating func receive(_ position: Position) -> Bool {
        guard position != storedPosition else { return false }
        storedPosition = position
        hasLocalNavigation = false
        return true
    }

    mutating func recordLocalNavigation() {
        hasLocalNavigation = true
    }

    mutating func takeLocalChange(
        at currentPosition: @autoclosure () -> Position?
    ) -> (position: Position, previous: Position)? {
        guard hasLocalNavigation else { return nil }
        hasLocalNavigation = false
        guard let position = currentPosition(), position != storedPosition else { return nil }
        let previous = storedPosition
        storedPosition = position
        return (position, previous)
    }
}
