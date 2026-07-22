// RES-005 follow-up: can a float16-resident vector store still be scanned inside the NFR-1 budget?
// Strategy: keep the matrix resident as Float16 (half the RAM), convert one tile at a time to
// Float32 scratch, sgemv the tile, accumulate. Tile scratch stays small and constant.
import Foundation
import Accelerate

let dim = 512
let TILE = 8192            // vectors per tile -> 8192*512*4 = 16 MB scratch

func build(_ count: Int) -> ([Float], [Float16]) {
    var f32 = [Float](repeating: 0, count: count*dim)
    var seed: UInt64 = 24681357
    for r in 0..<count {
        var norm: Float = 0
        for i in 0..<dim {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let v = Float(seed >> 40) / Float(1<<24) - 0.5
            f32[r*dim+i] = v; norm += v*v
        }
        norm = sqrt(norm)
        for i in 0..<dim { f32[r*dim+i] /= norm }
    }
    return (f32, f32.map { Float16($0) })
}

func scanF32(_ m: [Float], _ q: [Float], _ n: Int) -> Float {
    var s = [Float](repeating: 0, count: n)
    m.withUnsafeBufferPointer { mp in q.withUnsafeBufferPointer { qp in
        cblas_sgemv(CblasRowMajor, CblasNoTrans, Int32(n), Int32(dim), 1.0,
                    mp.baseAddress!, Int32(dim), qp.baseAddress!, 1, 0.0, &s, 1) } }
    var best: Float = 0; var idx: vDSP_Length = 0
    vDSP_maxvi(s, 1, &best, &idx, vDSP_Length(n)); return best
}

func scanF16Tiled(_ m: [Float16], _ q: [Float], _ n: Int) -> Float {
    var scratch = [Float](repeating: 0, count: TILE*dim)
    var scores  = [Float](repeating: 0, count: n)
    m.withUnsafeBufferPointer { mp in
      q.withUnsafeBufferPointer { qp in
        scores.withUnsafeMutableBufferPointer { scp in
          scratch.withUnsafeMutableBufferPointer { sp in
            var row = 0
            while row < n {
                let rows = min(TILE, n - row)
                let elems = rows*dim
                var src = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: mp.baseAddress! + row*dim),
                                        height: 1, width: vImagePixelCount(elems), rowBytes: elems*2)
                var dst = vImage_Buffer(data: sp.baseAddress!,
                                        height: 1, width: vImagePixelCount(elems), rowBytes: elems*4)
                vImageConvert_Planar16FtoPlanarF(&src, &dst, 0)
                cblas_sgemv(CblasRowMajor, CblasNoTrans, Int32(rows), Int32(dim), 1.0,
                            sp.baseAddress!, Int32(dim), qp.baseAddress!, 1, 0.0,
                            scp.baseAddress! + row, 1)
                row += rows
            }
          }
        }
      }
    }
    var best: Float = 0; var idx: vDSP_Length = 0
    vDSP_maxvi(scores, 1, &best, &idx, vDSP_Length(n)); return best
}

print("=== fp32 resident vs fp16 resident + tiled convert (512-dim, cosine == dot) ===")
for n in [30_000, 300_000] {
    let (f32, f16) = build(n)
    let q = Array(f32[0..<dim])
    _ = scanF32(f32, q, n); _ = scanF16Tiled(f16, q, n)   // warm

    var t = Date(); var chk: Float = 0
    for _ in 0..<20 { chk += scanF32(f32, q, n) }
    let msF32 = Date().timeIntervalSince(t)*1000/20

    t = Date(); var chk2: Float = 0
    for _ in 0..<20 { chk2 += scanF16Tiled(f16, q, n) }
    let msF16 = Date().timeIntervalSince(t)*1000/20

    print(String(format: "%7d vectors | fp32 %6.1f ms @ %6.1f MB | fp16 %6.1f ms @ %6.1f MB | top-score delta %.6f",
                 n, msF32, Double(n*dim*4)/1_048_576, msF16, Double(n*dim*2)/1_048_576,
                 abs(chk/20 - chk2/20)))
}
