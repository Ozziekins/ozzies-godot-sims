// Pulls the audio out of a phone video as 48 kHz mono 16-bit WAV, optionally
// through Apple's Voice Isolation (AUSoundIsolation) to take out room echo and air.
//   voice_prep <video.mov> <out.wav> [isolation 0-100, default 0]
// Compile: swiftc -swift-version 5 -O voice_prep.swift -o voice_prep
import AVFoundation
import AudioToolbox
import Foundation

let args = CommandLine.arguments
let src = URL(fileURLWithPath: args[1])
let dst = URL(fileURLWithPath: args[2])
let mix = args.count > 3 ? Float(args[3])! : 0
let RATE = 48000.0

// 1) decode the whole audio track to mono float
let asset = AVURLAsset(url: src)
let track = asset.tracks(withMediaType: .audio)[0]
let reader = try AVAssetReader(asset: asset)
let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
	AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: RATE, AVNumberOfChannelsKey: 1,
	AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
	AVLinearPCMIsBigEndianKey: false])
reader.add(out)
reader.startReading()
var samples: [Float] = []
while let sb = out.copyNextSampleBuffer(), let bb = CMSampleBufferGetDataBuffer(sb) {
	let n = CMBlockBufferGetDataLength(bb)
	var chunk = [Float](repeating: 0, count: n / 4)
	_ = chunk.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(bb, atOffset: 0, dataLength: n, destination: $0.baseAddress!) }
	samples += chunk
}
let fmt = AVAudioFormat(standardFormatWithSampleRate: RATE, channels: 1)!

func buffer(_ s: [Float]) -> AVAudioPCMBuffer {
	let b = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(s.count))!
	b.frameLength = AVAudioFrameCount(s.count)
	s.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }
	return b
}

// 2) voice isolation, rendered offline
var result = samples
if mix > 0 {
	let engine = AVAudioEngine()
	let player = AVAudioPlayerNode()
	let desc = AudioComponentDescription(componentType: kAudioUnitType_Effect, componentSubType: 0x766f6973, // 'vois'
		componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
	let iso = AVAudioUnitEffect(audioComponentDescription: desc)
	engine.attach(player)
	engine.attach(iso)
	engine.connect(player, to: iso, format: fmt)
	engine.connect(iso, to: engine.mainMixerNode, format: fmt)
	try engine.enableManualRenderingMode(.offline, format: fmt, maximumFrameCount: 4096)
	if let p = iso.auAudioUnit.parameterTree?.allParameters.first(where: { $0.identifier.lowercased().contains("mix") || $0.address == 0 }) {
		p.value = mix
	}
	try engine.start()
	// pad the end so the unit's latency doesn't swallow the last word
	let pad = Int(RATE)
	player.scheduleBuffer(buffer(samples + [Float](repeating: 0, count: pad)), completionHandler: nil)
	player.play()
	let rb = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096)!
	var rendered: [Float] = []
	let total = samples.count + pad
	while rendered.count < total {
		let st = try engine.renderOffline(AVAudioFrameCount(min(4096, total - rendered.count)), to: rb)
		guard st == .success else { break }
		rendered += Array(UnsafeBufferPointer(start: rb.floatChannelData![0], count: Int(rb.frameLength)))
	}
	engine.stop()
	// line the result back up with the video (find the unit's delay by cross-correlating a loud bit)
	var best = 0, bestScore: Float = -.infinity
	for lag in 0..<min(pad, 8000) {
		var s: Float = 0
		var i = 0
		while i + lag < rendered.count, i < samples.count { s += samples[i] * rendered[i + lag]; i += 6 }
		if s > bestScore { bestScore = s; best = lag }
	}
	result = Array(rendered[best..<min(rendered.count, best + samples.count)])
	FileHandle.standardError.write("isolation \(mix)% · latency \(best) samples\n".data(using: .utf8)!)
}

do {
	let file = try AVAudioFile(forWriting: dst, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: RATE,
		AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false], commonFormat: .pcmFormatFloat32, interleaved: false)
	try file.write(from: buffer(result))
}
print("\(args[2]): \(String(format: "%.2f", Double(result.count) / RATE)) s")
