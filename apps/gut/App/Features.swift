/// What Gut does that its page can't: it reads Apple Health, and hears from iOS where its owner stops. The page
/// (web/src/phone.ts in khglynn/gut) says which numbers to read and does all the explaining, so nothing about anyone is in here.
/// It asks with:
///
///     {phone: "send", read, days, day_starts_at}   what to read from Health (`Ask`). Kept, for when iOS wakes the app by itself
///     {phone: "state"}                             how do Health and location stand?
///     {phone: "health"}, {phone: "places"}         ask iOS for the one or the other
///     {phone: "settings"}                          this app's page in Settings, where a no is changed
///
/// and hears back with the window event "phone": {health: "unasked" | "asked" | "none", places: "unasked" | "always" | "in_use" | "no"}.
/// iOS never tells an app whether it may read Health, only that it asked.
enum AppFeatures { @MainActor static let all: [Feature] = [Phone()] }
