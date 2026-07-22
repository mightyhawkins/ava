import Foundation
import NaturalLanguage
import FoundationModels

// ---------- helpers ----------
func cosine(_ a: [Float], _ b: [Float]) -> Float {
    var dot: Float = 0, na: Float = 0, nb: Float = 0
    for i in 0..<min(a.count, b.count) { dot += a[i]*b[i]; na += a[i]*a[i]; nb += b[i]*b[i] }
    return dot / (sqrt(na)*sqrt(nb) + 1e-9)
}

let ce = NLContextualEmbedding(language: .english)!
try! ce.load()
let dim = ce.dimension

func embedPooled(_ s: String) -> [Float] {
    guard let r = try? ce.embeddingResult(for: s, language: .english) else { return [] }
    var sum = [Float](repeating: 0, count: dim); var n: Float = 0
    r.enumerateTokenVectors(in: r.string.startIndex..<r.string.endIndex) { vec, _ in
        for i in 0..<min(dim, vec.count) { sum[i] += Float(vec[i]) }
        n += 1; return true
    }
    if n > 0 { for i in 0..<dim { sum[i] /= n } }
    return sum
}

let se = NLEmbedding.sentenceEmbedding(for: .english)!
func embedSentence(_ s: String) -> [Float] {
    (se.vector(for: s) ?? []).map { Float($0) }
}

// ---------- retrieval discrimination test ----------
// Query shares almost no vocabulary with its target. Distractors are plausible vault notes.
let cases: [(query: String, target: String, distractors: [String])] = [
    ("how do I stop my notes becoming a graveyard of half finished thoughts",
     "Capture is cheap and review is expensive. Without a recurring pass over recent entries, the vault accumulates fragments nobody revisits, and the collection loses its value as a thinking tool.",
     ["The espresso machine needs descaling every two months using citric acid solution.",
      "Quarterly revenue grew twelve percent driven largely by enterprise renewals.",
      "Swift concurrency uses structured tasks and actors to isolate mutable state.",
      "The garden beds need mulching before the first frost arrives in October."]),

    ("what did we decide about charging customers per seat versus usage",
     "After debate we landed on consumption-based billing. Per-user pricing punished teams for onboarding colleagues and created friction precisely where we wanted adoption to be frictionless.",
     ["Mulching suppresses weeds and retains moisture through the dry summer months.",
      "The typography scale uses a 1.25 ratio starting from a 16 pixel base size.",
      "Migrating the database required a careful backfill of the new foreign key column.",
      "Sourdough starter should double in volume within six hours of feeding."]),

    ("why does the team keep missing deadlines even though everyone is busy",
     "Utilisation is not throughput. When every person is booked to capacity there is no slack to absorb variability, so queues form and lead times stretch even as individual output stays high.",
     ["The kitchen extension requires planning permission because of the rear boundary.",
      "Cosine similarity measures the angle between two vectors regardless of magnitude.",
      "Annual leave carries over to a maximum of five days into the following year.",
      "The bicycle chain should be replaced roughly every three thousand kilometres."]),
]

print("=== RETRIEVAL DISCRIMINATION (rank of true target among 5 candidates) ===")
for (name, embed) in [("NLContextualEmbedding(mean-pooled)", embedPooled),
                      ("NLEmbedding.sentenceEmbedding", embedSentence)] {
    var correct = 0, margins: [Float] = []
    for c in cases {
        let q = embed(c.query)
        let scored = ([c.target] + c.distractors).map { (cosine(q, embed($0)), $0) }
        let sorted = scored.sorted { $0.0 > $1.0 }
        let targetScore = scored[0].0
        let best = sorted[0].0
        let runnerUp = sorted.first(where: { $0.1 != c.target })?.0 ?? 0
        if sorted[0].1 == c.target { correct += 1 }
        margins.append(targetScore - runnerUp)
        _ = best
    }
    let avgMargin = margins.reduce(0,+) / Float(margins.count)
    print(String(format: "%-38s top-1 correct: %d/%d   avg margin over best distractor: %+.4f",
                 (name as NSString).utf8String!, correct, cases.count, avgMargin))
}

// ---------- throughput ----------
print("\n=== EMBEDDING THROUGHPUT (NLContextualEmbedding, mean-pooled) ===")
let para = "Knowledge management systems fail when they impose structure on the user rather than adapting to the structure the user already has. The retrieval layer should observe and index, never dictate. "
let chunk = String(repeating: para, count: 2)   // ~ 60 words, comfortably under 256 tokens
let N = 300
let t0 = Date()
for _ in 0..<N { _ = embedPooled(chunk) }
let elapsed = Date().timeIntervalSince(t0)
print(String(format: "%d chunks in %.2fs  =>  %.0f chunks/sec", N, elapsed, Double(N)/elapsed))
print(String(format: "extrapolated: 30,000 chunks (~3k notes) => %.1f min", (30000.0/(Double(N)/elapsed))/60))
print(String(format: "extrapolated: 300,000 chunks (10x target) => %.1f min", (300000.0/(Double(N)/elapsed))/60))

// ---------- brute-force vector scan cost ----------
print("\n=== BRUTE-FORCE COSINE SCAN (query vs N stored vectors) ===")
for count in [30_000, 300_000] {
    var store = [[Float]](); store.reserveCapacity(count)
    var seed: UInt64 = 12345
    for _ in 0..<count {
        var v = [Float](repeating: 0, count: dim)
        for i in 0..<dim { seed = seed &* 6364136223846793005 &+ 1442695040888963407; v[i] = Float(seed >> 40) / Float(1<<24) - 0.5 }
        store.append(v)
    }
    let q = store[0]
    let s0 = Date()
    var best: Float = -2
    for v in store { let c = cosine(q, v); if c > best { best = c } }
    let ms = Date().timeIntervalSince(s0) * 1000
    print(String(format: "%7d vectors x %d dims: %.1f ms (naive scalar loop)", count, dim, ms))
    store.removeAll()
}

// ---------- Apple Intelligence availability (reranking candidate) ----------
print("\n=== SystemLanguageModel (FoundationModels) availability ===")
let model = SystemLanguageModel.default
switch model.availability {
case .available: print("available: YES — on-device LLM usable for opt-in reranking")
case .unavailable(let reason): print("available: NO — reason: \(reason)")
@unknown default: print("available: unknown")
}
