import SwiftUI

/// Former module-rail destinations. Home is now a single day surface;
/// these remain as named destinations opened from the global + sheet or day cards.
enum DayDestination: String, Identifiable {
    case tagalog
    case gratitude
    case timer

    var id: String { rawValue }
}
