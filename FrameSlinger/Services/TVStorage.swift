import Foundation

final class TVStorage: Sendable {
    private enum Keys {
        static let rememberedTVs = "ca.brambilla.FrameSlinger.rememberedTVs"
        static let selectedTVID = "ca.brambilla.FrameSlinger.selectedTVID"
    }

    private let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private func defaults() -> UserDefaults {
        if let suiteName, let custom = UserDefaults(suiteName: suiteName) {
            return custom
        }
        return .standard
    }

    func loadTVs() -> [FrameTV] {
        guard let data = defaults().data(forKey: Keys.rememberedTVs),
              let tvs = try? JSONDecoder().decode([FrameTV].self, from: data) else {
            return []
        }
        return tvs
    }

    func saveTVs(_ tvs: [FrameTV]) {
        if let data = try? JSONEncoder().encode(tvs) {
            defaults().set(data, forKey: Keys.rememberedTVs)
        }
    }

    func loadSelectedTVID() -> String? {
        defaults().string(forKey: Keys.selectedTVID)
    }

    func saveSelectedTVID(_ id: String?) {
        defaults().set(id, forKey: Keys.selectedTVID)
    }

    /// Merges newly discovered TVs with remembered TVs, preserving saved auth tokens
    /// and updating DHCP IP addresses when a TV matches by stable `duid`.
    @discardableResult
    func mergeDiscovered(_ discovered: [FrameTV]) -> (tvs: [FrameTV], selectedID: String?) {
        var existing = loadTVs()

        for fresh in discovered {
            if let index = existing.firstIndex(where: { $0.id == fresh.id || $0.host == fresh.host }) {
                var updated = fresh
                updated.authToken = existing[index].authToken ?? fresh.authToken
                existing[index] = updated
            } else {
                existing.append(fresh)
            }
        }

        existing.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        saveTVs(existing)

        var selectedID = loadSelectedTVID()
        if selectedID == nil || !existing.contains(where: { $0.id == selectedID }) {
            selectedID = existing.first?.id
            saveSelectedTVID(selectedID)
        }

        return (existing, selectedID)
    }

    @discardableResult
    func upsert(_ tv: FrameTV, select: Bool = false) -> [FrameTV] {
        var existing = loadTVs()
        if let index = existing.firstIndex(where: { $0.id == tv.id || $0.host == tv.host }) {
            var updated = tv
            if updated.authToken == nil {
                updated.authToken = existing[index].authToken
            }
            existing[index] = updated
        } else {
            existing.append(tv)
        }

        existing.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        saveTVs(existing)

        if select {
            saveSelectedTVID(tv.id)
        }
        return existing
    }

    @discardableResult
    func updateAuthToken(_ token: String, forTVID id: String) -> [FrameTV] {
        var existing = loadTVs()
        if let index = existing.firstIndex(where: { $0.id == id }) {
            existing[index].authToken = token
            saveTVs(existing)
        }
        return existing
    }

    @discardableResult
    func removeTV(id: String) -> (tvs: [FrameTV], selectedID: String?) {
        var existing = loadTVs()
        existing.removeAll { $0.id == id }
        saveTVs(existing)

        var selectedID = loadSelectedTVID()
        if selectedID == id {
            selectedID = existing.first?.id
            saveSelectedTVID(selectedID)
        }
        return (existing, selectedID)
    }
}
