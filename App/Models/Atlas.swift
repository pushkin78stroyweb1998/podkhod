import Foundation

/// Атлас мышц: описания групп и контуры тела (спереди и сзади).
struct MuscleInfo: Codable, Identifiable, Hashable {
    let key: String
    let name: String
    let latin: String
    let location: String
    let function: String
    let tip: String
    let exerciseCount: Int

    var id: String { key }
}

struct BodyShape: Codable, Hashable {
    /// Группа атласа; nil — голова и колени (не выбираются).
    let key: String?
    /// Многоугольники в координатах 100 × 200: [x1, y1, x2, y2, …].
    let polys: [[Double]]
}

struct MuscleAtlas: Codable {
    let muscles: [MuscleInfo]
    let front: [BodyShape]
    let back: [BodyShape]

    func info(_ key: String) -> MuscleInfo? { muscles.first { $0.key == key } }

    /// На какой стороне тела мышцу видно лучше (для автопереключения вида).
    func side(of key: String) -> Bool {
        front.contains { $0.key == key }
    }

    static func load(from data: Data) throws -> MuscleAtlas {
        try JSONDecoder().decode(MuscleAtlas.self, from: data)
    }

    static let bundled: MuscleAtlas = {
        guard let url = Bundle.main.url(forResource: "atlas", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let atlas = try? MuscleAtlas.load(from: data) else {
            fatalError("atlas.json не найден в бандле приложения")
        }
        return atlas
    }()
}
