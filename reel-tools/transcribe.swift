// On-device transcription with word timings using macOS 26+ SpeechAnalyzer.
//   transcribe2 <audio.wav> <out.json> [locale, default en-GB] [hint words, comma-separated]
import AVFoundation
import Foundation
import Speech

@main
struct Main {
	static func main() async throws {
		let args = CommandLine.arguments
		let url = URL(fileURLWithPath: args[1])
		let outURL = URL(fileURLWithPath: args[2])
		guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "en-GB")) else {
			print("no supported locale"); exit(1)
		}
		print("locale \(locale.identifier)")
		let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
		if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
			print("downloading speech model…")
			try await req.downloadAndInstall()
		}
		let analyzer = SpeechAnalyzer(modules: [transcriber])
		if args.count > 4 {
			// words the speaker is likely to say (names, made-up words) nudge the recogniser
			let ctx = AnalysisContext()
			ctx.contextualStrings[.general] = args[4].split(separator: ",").map { String($0) }
			try await analyzer.setContext(ctx)
		}
		let file = try AVAudioFile(forReading: url)
		var words: [[String: Any]] = []
		var full = ""
		let collector = Task {
			for try await r in transcriber.results {
				full += String(r.text.characters)
				for run in r.text.runs {
					let piece = String(r.text[run.range].characters)
					if let tr = run.audioTimeRange {
						words.append(["w": piece, "t": tr.start.seconds, "d": tr.duration.seconds])
					}
				}
			}
		}
		if let last = try await analyzer.analyzeSequence(from: file) {
			try await analyzer.finalizeAndFinish(through: last)
		} else {
			await analyzer.cancelAndFinishNow()
		}
		try await collector.value
		let json = try JSONSerialization.data(withJSONObject: ["text": full, "words": words], options: [.prettyPrinted])
		try json.write(to: outURL)
		print("words: \(words.count)\n\(full)")
	}
}
