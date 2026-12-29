import Foundation

/// Text of the app itself: Turkish on a Turkish Mac, English elsewhere.
func L(_ english: String, _ turkish: String) -> String { inTurkish ? turkish : english }
private let inTurkish = Locale.preferredLanguages.first?.hasPrefix("tr") == true
