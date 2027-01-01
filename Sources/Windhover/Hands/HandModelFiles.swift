import Foundation

struct HandModelFile {
    let model: String
    let asset: String
    let path: String
    let bytes: Int
    let sha256: String

    static let release = URL(string: "https://github.com/ignsm/windhover/releases/download/hand-models-1/")
    static let models = ["PalmDetector", "HandLandmarks"]
    static let totalBytes = all.reduce(0) { $0 + $1.bytes }

    static let all = [
        HandModelFile(model: "PalmDetector", asset: "PalmDetector.Manifest.json", path: "Manifest.json", bytes: 617,
                      sha256: "1b247edd93eab79306949657903ef8d813b900d2f7da526f3ceb32f9103697d1"),
        HandModelFile(model: "PalmDetector", asset: "PalmDetector.model.mlmodel",
                      path: "Data/com.apple.CoreML/model.mlmodel", bytes: 104_340,
                      sha256: "9d52bd15ff5698bb34805854c3cd04a2f939a5d01da5b91e91a4ed07e63dcd99"),
        HandModelFile(model: "PalmDetector", asset: "PalmDetector.weight.bin",
                      path: "Data/com.apple.CoreML/weights/weight.bin", bytes: 2_284_488,
                      sha256: "5594bee1bbc66f6767cc7db80fe10f48c36984b3e93be1753c7a6d0e3c86605a"),
        HandModelFile(model: "HandLandmarks", asset: "HandLandmarks.Manifest.json", path: "Manifest.json", bytes: 617,
                      sha256: "0eb04a53aeedbe18b1ab309b328d1cce4f44c3953694f5ab1482784354f2ef30"),
        HandModelFile(model: "HandLandmarks", asset: "HandLandmarks.model.mlmodel",
                      path: "Data/com.apple.CoreML/model.mlmodel", bytes: 70_112,
                      sha256: "22b4c71d88f095ec70b800e1ca200f74c6957c301cd04388b995ddfa0b61b602"),
        HandModelFile(model: "HandLandmarks", asset: "HandLandmarks.weight.bin",
                      path: "Data/com.apple.CoreML/weights/weight.bin", bytes: 5_293_246,
                      sha256: "bde1d1aa8290fff6f35b9fcb824daf029e8fa1a4b03b11784053b5435c011a2c"),
    ]
}
