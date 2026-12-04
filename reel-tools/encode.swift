// Turns Godot Movie Maker output (a folder of PNG frames + a WAV) into an
// H.264/AAC .mp4 using macOS's own AVFoundation, so no ffmpeg is needed.
//
//   swiftc -swift-version 5 -O encode.swift -o encode
//   ./encode <frames dir> <fps> <audio.wav or -> <out.mp4>
import AVFoundation
import Foundation
import ImageIO

let args = CommandLine.arguments
guard args.count == 5, let fps = Int32(args[2]) else {
	print("usage: encode <frames dir> <fps> <audio.wav or -> <out.mp4>")
	exit(1)
}
let dir = URL(fileURLWithPath: args[1])
let audioPath = args[3]
let out = URL(fileURLWithPath: args[4])
let fm = FileManager.default
let frames = try fm.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".png") }.sorted()
guard !frames.isEmpty else {
	print("no .png frames in \(dir.path)")
	exit(1)
}

func loadImage(_ name: String) -> CGImage {
	let src = CGImageSourceCreateWithURL(dir.appendingPathComponent(name) as CFURL, nil)!
	return CGImageSourceCreateImageAtIndex(src, 0, nil)!
}

let first = loadImage(frames[0])
let W = first.width
let H = first.height
try? fm.removeItem(at: out)
let writer = try AVAssetWriter(outputURL: out, fileType: .mp4)

let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
	AVVideoCodecKey: AVVideoCodecType.h264,
	AVVideoWidthKey: W,
	AVVideoHeightKey: H,
	AVVideoCompressionPropertiesKey: [
		AVVideoAverageBitRateKey: 24_000_000,
		AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
		AVVideoExpectedSourceFrameRateKey: fps,
		AVVideoMaxKeyFrameIntervalKey: fps * 2,
	],
	AVVideoColorPropertiesKey: [
		AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
		AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
		AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
	],
])
video.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
	kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
	kCVPixelBufferWidthKey as String: W,
	kCVPixelBufferHeightKey as String: H,
])
writer.add(video)

var audio: AVAssetWriterInput? = nil
var reader: AVAssetReader? = nil
var readerOut: AVAssetReaderTrackOutput? = nil
if audioPath != "-" {
	let asset = AVURLAsset(url: URL(fileURLWithPath: audioPath))
	let track = asset.tracks(withMediaType: .audio).first!
	let desc = track.formatDescriptions.first as! CMAudioFormatDescription
	let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)!.pointee
	reader = try AVAssetReader(asset: asset)
	readerOut = AVAssetReaderTrackOutput(track: track, outputSettings: [
		AVFormatIDKey: kAudioFormatLinearPCM,
		AVLinearPCMIsFloatKey: false,
		AVLinearPCMBitDepthKey: 16,
		AVLinearPCMIsNonInterleaved: false,
		AVLinearPCMIsBigEndianKey: false,
	])
	reader!.add(readerOut!)
	let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
		AVFormatIDKey: kAudioFormatMPEG4AAC,
		AVNumberOfChannelsKey: Int(asbd.mChannelsPerFrame),
		AVSampleRateKey: asbd.mSampleRate,
		AVEncoderBitRateKey: 192_000,
	])
	a.expectsMediaDataInRealTime = false
	writer.add(a)
	audio = a
}

writer.startWriting()
writer.startSession(atSourceTime: .zero)
reader?.startReading()

let group = DispatchGroup()
var index = 0
let space = CGColorSpace(name: CGColorSpace.sRGB)!
group.enter()
video.requestMediaDataWhenReady(on: DispatchQueue(label: "video")) {
	while video.isReadyForMoreMediaData {
		if index >= frames.count {
			video.markAsFinished()
			group.leave()
			return
		}
		autoreleasepool {
			let img = index == 0 ? first : loadImage(frames[index])
			var buffer: CVPixelBuffer?
			CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
			let pb = buffer!
			CVPixelBufferLockBaseAddress(pb, [])
			let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: W, height: H, bitsPerComponent: 8,
				bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: space,
				bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
			ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
			CVPixelBufferUnlockBaseAddress(pb, [])
			adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: fps))
			index += 1
			if index % 300 == 0 {
				print("frame \(index)/\(frames.count)")
			}
		}
	}
}

if let a = audio {
	group.enter()
	let end = CMTime(value: CMTimeValue(frames.count), timescale: fps)
	a.requestMediaDataWhenReady(on: DispatchQueue(label: "audio")) {
		while a.isReadyForMoreMediaData {
			if let sample = readerOut!.copyNextSampleBuffer(), CMSampleBufferGetPresentationTimeStamp(sample) < end {
				a.append(sample)
			} else {
				a.markAsFinished()
				group.leave()
				return
			}
		}
	}
}

group.wait()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
if writer.status == .completed {
	print("wrote \(out.path) · \(W)x\(H) · \(frames.count) frames at \(fps) fps")
} else {
	print("failed: \(String(describing: writer.error))")
	exit(1)
}
