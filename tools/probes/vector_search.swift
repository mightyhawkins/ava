import Foundation
import Accelerate

let dim = 512

func makeStore(_ count: Int) -> [Float] {   // flat, row-major, L2-normalised
    var flat = [Float](repeating: 0, count: count*dim)
    var seed: UInt64 = 987654321
    for r in 0..<count {
        var norm: Float = 0
        for i in 0..<dim {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let v = Float(seed >> 40) / Float(1<<24) - 0.5
            flat[r*dim+i] = v; norm += v*v
        }
        norm = sqrt(norm)
        for i in 0..<dim { flat[r*dim+i] /= norm }
    }
    return flat
}

// Normalised vectors => cosine == dot product => whole scan is one matrix-vector multiply.
func scanAccelerate(_ flat: [Float], _ q: [Float], _ count: Int) -> (Int, Float) {
    var scores = [Float](repeating: 0, count: count)
    flat.withUnsafeBufferPointer { fp in
        q.withUnsafeBufferPointer { qp in
            cblas_sgemv(CblasRowMajor, CblasNoTrans, Int32(count), Int32(dim),
                        1.0, fp.baseAddress!, Int32(dim), qp.baseAddress!, 1, 0.0, &scores, 1)
        }
    }
    var idx: vDSP_Length = 0; var best: Float = 0
    vDSP_maxvi(scores, 1, &best, &idx, vDSP_Length(count))
    return (Int(idx), best)
}

func scanScalar(_ flat: [Float], _ q: [Float], _ count: Int) -> (Int, Float) {
    var bi = -1; var bs: Float = -2
    flat.withUnsafeBufferPointer { fp in
        let base = fp.baseAddress!
        for r in 0..<count {
            var dot: Float = 0
            let row = base + r*dim
            for i in 0..<dim { dot += row[i] * q[i] }
            if dot > bs { bs = dot; bi = r }
        }
    }
    return (bi, bs)
}

print("=== VECTOR SEARCH COST (512-dim, L2-normalised, cosine == dot) ===")
for count in [30_000, 300_000] {
    let flat = makeStore(count)
    let q = Array(flat[0..<dim])

    // warm up
    _ = scanAccelerate(flat, q, count)

    var t = Date(); var acc = 0; var chk: Float = 0
    for _ in 0..<20 { let r = scanAccelerate(flat, q, count); acc &+= r.0; chk += r.1 }
    let msAcc = Date().timeIntervalSince(t)*1000/20

    t = Date(); let rs = scanScalar(flat, q, count); acc &+= rs.0; chk += rs.1
    let msScalar = Date().timeIntervalSince(t)*1000

    let mb = Double(count*dim*4)/1_048_576
    print(String(format: "%7d vectors: BLAS %6.1f ms | scalar %7.1f ms | resident %6.1f MB float32  [checksum %d/%.2f]",
                 count, msAcc, msScalar, mb, acc, chk))
    print(String(format: "                  float16 would be %.1f MB, int8 %.1f MB", mb/2, mb/4))
}
