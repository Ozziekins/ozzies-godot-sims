// Pulls exact frames out of a phone video for the reel's camera cuts.
//   camera_frames <video.mov> <camera_frames.json> <out dir> [width height]
// camera_frames.json: {"frames": [[output frame number, source seconds], ...]}
import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let video = URL(fileURLWithPath: args[1])
let list = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2]))) as! [String: Any]
let outDir = URL(fileURLWithPath: args[3])
let W = args.count > 5 ? Int(args[4])! : 1080
let H = args.count > 5 ? Int(args[5])! : 1920
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let frames = (list["frames"] as! [[Double]]).map { (Int($0[0]), $0[1]) }

let gen = AVAssetImageGenerator(asset: AVURLAsset(url: video))
gen.appliesPreferredTrackTransform = true
gen.requestedTimeToleranceBefore = .zero
gen.requestedTimeToleranceAfter = .zero
gen.maximumSize = CGSize(width: W, height: H)

var byTime: [CMTime: [Int]] = [:]     // several output frames can show the same moment
var times: [NSValue] = []
for (n, s) in frames {
	let t = CMTime(seconds: s, preferredTimescale: 6000)
	if byTime[t] == nil { times.append(NSValue(time: t)) }
	byTime[t, default: []].append(n)
}
let group = DispatchGroup()
var count = 0
let lock = NSLock()
for _ in times { group.enter() }
gen.generateCGImagesAsynchronously(forTimes: times) { requested, image, _, result, error in
	defer { group.leave() }
	guard let img = image, result == .succeeded, let ns = byTime[requested] else {
		print("failed at \(requested.seconds): \(String(describing: error))")
		return
	}
	// fill exactly W x H (centre crop if the aspect differs)
	let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
		space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
	let s = max(Double(W) / Double(img.width), Double(H) / Double(img.height))
	let dw = Double(img.width) * s, dh = Double(img.height) * s
	ctx.interpolationQuality = .high
	ctx.draw(img, in: CGRect(x: (Double(W) - dw) / 2, y: (Double(H) - dh) / 2, width: dw, height: dh))
	let frame = ctx.makeImage()!
	for n in ns {
		let url = outDir.appendingPathComponent(String(format: "f%05d.jpg", n))
		let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
		CGImageDestinationAddImage(dest, frame, [kCGImageDestinationLossyCompressionQuality: 0.93] as CFDictionary)
		CGImageDestinationFinalize(dest)
	}
	lock.lock(); count += ns.count; let c = count; lock.unlock()
	if c % 100 == 0 { print("\(c)/\(times.count)") }
}
group.wait()
print("wrote \(count) frames to \(outDir.path)")
