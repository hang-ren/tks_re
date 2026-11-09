import Foundation
import AVFoundation
import AppKit

let args = CommandLine.arguments
guard args.count >= 4 else {
    print("usage: extract_video_frames <input.avi> <outdir> <step>")
    exit(1)
}
let inputURL = URL(fileURLWithPath: args[1])
let outDir = URL(fileURLWithPath: args[2])
let step = max(1, Int(args[3]) ?? 1)
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let asset = AVURLAsset(url: inputURL)
let duration = CMTimeGetSeconds(asset.duration)
print("duration=\(duration)")
let tracks = asset.tracks(withMediaType: .video)
guard let track = tracks.first else {
    print("no video track")
    exit(2)
}
print("size=\(track.naturalSize) fps=\(track.nominalFrameRate)")

let generator = AVAssetImageGenerator(asset: asset)
generator.appliesPreferredTrackTransform = true
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero

let fps = Double(track.nominalFrameRate > 0 ? track.nominalFrameRate : 9)
let total = Int(duration * fps)
var saved = 0
var index = 0
while index < total {
    let t = CMTime(value: CMTimeValue(Double(index) / fps * 600), timescale: 600)
    do {
        let cg = try generator.copyCGImage(at: t, actualTime: nil)
        let rep = NSBitmapImageRep(cgImage: cg)
        if let data = rep.representation(using: .png, properties: [:]) {
            let name = String(format: "f%04d.png", index)
            try data.write(to: outDir.appendingPathComponent(name))
            saved += 1
        }
    } catch {
        print("frame \(index) failed: \(error)")
    }
    index += step
}
print("saved \(saved) frames")
