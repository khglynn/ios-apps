/// The page listens and takes photos itself, once iOS lets the app. What it can't do is be on the Home Screen: it says what's left of the
/// day, and Glances hands that to the widgets (Widgets/Left.swift has the words it's said in).
enum AppFeatures { @MainActor static let all: [Feature] = [Glances()] }
