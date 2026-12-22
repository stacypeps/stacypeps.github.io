import Foundation
import CoreLocation

// MARK: - Découpage de la galerie en « Moments » (soirée, sortie, voyage)
// Calcul 100 % local et déterministe : dates et positions déjà présentes dans les photos.
// Pas de nom de ville : le demander à un service de cartes enverrait la position hors de l'iPhone.

enum MomentSplitter {
    struct Shot { let date: Date; let location: CLLocation? }
    struct Segment: Equatable { var range: Range<Int>; var trip: Bool }

    static let pause: TimeInterval = 6 * 3600          // une pause plus longue ferme le moment
    static let tripPause: TimeInterval = 36 * 3600     // en voyage, on enjambe la nuit
    static let farFromHome: CLLocationDistance = 80_000
    static let minShots = 8
    static let minMinutes = 3                          // une rafale seule n'est pas un moment
    static let minSpan: TimeInterval = 15 * 60

    /// `shots` doit être trié du plus ancien au plus récent.
    static func split(_ shots: [Shot], calendar: Calendar = .current) -> [Segment] {
        guard !shots.isEmpty else { return [] }
        let home = home(shots, calendar: calendar)

        var raw: [Range<Int>] = []
        var start = 0
        for i in 1..<max(shots.count, 1) where shots[i].date.timeIntervalSince(shots[i - 1].date) > pause {
            raw.append(start..<i); start = i
        }
        raw.append(start..<shots.count)

        var out: [Segment] = []
        for r in raw {
            let located = r.compactMap { shots[$0].location }
            let trip = home.map { h in !located.isEmpty && located[located.count / 2].distance(from: h) > farFromHome } ?? false
            if trip, let last = out.last, last.trip,
               shots[r.lowerBound].date.timeIntervalSince(shots[last.range.upperBound - 1].date) < tripPause {
                out[out.count - 1].range = last.range.lowerBound..<r.upperBound
            } else {
                out.append(Segment(range: r, trip: trip))
            }
        }
        return out.filter { s in
            let r = s.range
            return r.count >= minShots
                && shots[r.upperBound - 1].date.timeIntervalSince(shots[r.lowerBound].date) >= minSpan
                && Set(r.map { Int(shots[$0].date.timeIntervalSince1970 / 60) }).count >= minMinutes
        }
    }

    /// La zone où l'on a pris des photos le plus de jours différents (au moins 5), sinon inconnue.
    /// On compte les jours et pas les photos : un voyage très photographié n'est pas la maison.
    static func home(_ shots: [Shot], calendar: Calendar) -> CLLocation? {
        var days: [String: Set<Date>] = [:], sample: [String: CLLocation] = [:]
        for s in shots {
            guard let l = s.location else { continue }
            let k = "\(Int((l.coordinate.latitude * 10).rounded()))|\(Int((l.coordinate.longitude * 10).rounded()))"
            days[k, default: []].insert(calendar.startOfDay(for: s.date))
            if sample[k] == nil { sample[k] = l }
        }
        guard let best = days.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) }), best.value.count >= 5 else { return nil }
        return sample[best.key]
    }

    static func title(from a: Date, to b: Date, trip: Bool, calendar: Calendar = .current) -> String {
        let fr = Locale(identifier: "fr_FR")
        if calendar.isDate(a, inSameDayAs: b) || (!trip && b.timeIntervalSince(a) < 24 * 3600) {
            let s = a.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(fr))
            return s.prefix(1).uppercased() + s.dropFirst()
        }
        let s = (a..<b).formatted(Date.IntervalFormatStyle(locale: fr).day().month(.wide).year())
        return trip ? "Voyage, \(s)" : s
    }
}
