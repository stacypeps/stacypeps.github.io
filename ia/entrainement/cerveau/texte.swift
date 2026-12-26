import Vision
import AppKit
let d = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: [String]]
for (k, l) in d { var out: [(Int, Float)] = []
  for p in l { autoreleasepool {
    let r = VNRecognizeTextRequest(); r.recognitionLevel = .fast; r.usesLanguageCorrection = false
    guard let i = NSImage(contentsOfFile: p)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
    let s = 512.0 / Double(max(i.width, i.height)); let c = CGContext(data: nil, width: Int(Double(i.width)*s), height: Int(Double(i.height)*s), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: 5)!
    c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
    try? VNImageRequestHandler(cgImage: c.makeImage()!).perform([r])
    let t = VNDetectTextRectanglesRequest(); try? VNImageRequestHandler(cgImage: c.makeImage()!).perform([t])
    out.append((r.results?.count ?? 0, Float(t.results?.count ?? 0))) } }
  print(k, l.count, "lignes lues >=", [1,2,3,4,6].map { n in "\(n):\(out.filter { $0.0 >= n }.count)" }, "zones de texte >=", [2,4,6,8,12].map { n in "\(n):\(out.filter { Int($0.1) >= n }.count)" }, k == "faux" ? "\(out.map { "\($0.0)/\(Int($0.1))" })" : "")
}
