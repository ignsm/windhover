import CoreML

struct HandModel {
    enum Failure: Error {
        case missing(String)
    }

    private let model: MLModel

    init(name: String, folder: URL) throws {
        let url = folder.appendingPathComponent(name).appendingPathExtension("mlmodelc")
        guard FileManager.default.fileExists(atPath: url.path) else { throw Failure.missing(name) }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuAndNeuralEngine
        model = try MLModel(contentsOf: url, configuration: configuration)
    }

    func outputs(_ names: [String], for image: MLMultiArray) -> [[Float]]? {
        guard let input = try? MLDictionaryFeatureProvider(dictionary: ["image": image]),
              let result = try? model.prediction(from: input) else { return nil }
        let arrays = names.compactMap { result.featureValue(for: $0)?.multiArrayValue }
        guard arrays.count == names.count else { return nil }
        return arrays.map { MLShapedArray<Float>(converting: $0).scalars }
    }
}
