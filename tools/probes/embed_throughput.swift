import Foundation
import NaturalLanguage

let dim = 512
let para = "Knowledge management systems fail when they impose structure on the user rather than adapting to the structure the user already has. The retrieval layer should observe and index, never dictate. "
let chunk = String(repeating: para, count: 2)
let TOTAL = 480

print("cores: active=\(ProcessInfo.processInfo.activeProcessorCount) total=\(ProcessInfo.processInfo.processorCount)")

func pooled(_ ce: NLContextualEmbedding, _ s: String) -> [Float] {
    guard let r = try? ce.embeddingResult(for: s, language: .english) else { return [] }
    var sum = [Float](repeating: 0, count: dim); var n: Float = 0
    r.enumerateTokenVectors(in: r.string.startIndex..<r.string.endIndex) { v, _ in
        for i in 0..<min(dim, v.count) { sum[i] += Float(v[i]) }
        n += 1; return true
    }
    if n > 0 { for i in 0..<dim { sum[i] /= n } }
    return sum
}

for workers in [1, 2, 4, 8] {
    // one model instance per worker
    var models: [NLContextualEmbedding] = []
    for _ in 0..<workers {
        let m = NLContextualEmbedding(language: .english)!
        try! m.load()
        models.append(m)
    }
    let per = TOTAL / workers
    let sink = NSLock(); var checksum: Float = 0

    let t = Date()
    DispatchQueue.concurrentPerform(iterations: workers) { w in
        var local: Float = 0
        for _ in 0..<per { local += pooled(models[w], chunk).first ?? 0 }
        sink.lock(); checksum += local; sink.unlock()
    }
    let el = Date().timeIntervalSince(t)
    let rate = Double(TOTAL)/el
    print(String(format: "workers %d: %d chunks in %5.2fs => %6.1f chunks/sec | 30k=%5.1f min  300k=%5.1f min  [chk %.3f]",
                 workers, TOTAL, el, rate, (30000/rate)/60, (300000/rate)/60, checksum))
    models.forEach { $0.unload() }
}
