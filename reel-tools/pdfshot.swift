// Renders one PDF page to a PNG and finds where some phrases sit on it, so a reel
// can show a real page of a paper and draw highlighter marks over the right lines.
//   pdfshot <paper.pdf> <page, from 0> <scale> <out.png> <out.json> "phrase one" "phrase two" ...
// out.json: {"size": [w, h], "phrases": [[[x, y, w, h], ...one rect per line], ...]}
// (pixels, top-left origin). Phrases match across line breaks and hyphenation.
import AppKit
import PDFKit

let a = CommandLine.arguments
let doc = PDFDocument(url: URL(fileURLWithPath: a[1]))!
let page = doc.page(at: Int(a[2])!)!
let scale = CGFloat(Double(a[3])!)
let box = page.bounds(for: .mediaBox)
let W = Int(box.width * scale), H = Int(box.height * scale)

let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
	space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(gray: 1, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
ctx.scaleBy(x: scale, y: scale)
ctx.translateBy(x: -box.minX, y: -box.minY)
page.draw(with: .mediaBox, to: ctx)
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[4]))

let text = (page.string ?? "") as NSString
var found: [[[Double]]] = []
for phrase in a.dropFirst(6) {
	let pattern = phrase.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
		.joined(separator: "(?:\\s+|-\\s*)")
	let re = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
	var rects: [[Double]] = []
	if let m = re.firstMatch(in: text as String, range: NSRange(location: 0, length: text.length)),
	   let sel = page.selection(for: m.range) {
		for line in sel.selectionsByLine() {
			let r = line.bounds(for: page)
			rects.append([Double((r.minX - box.minX) * scale), Double((box.maxY - r.maxY) * scale),
				Double(r.width * scale), Double(r.height * scale)])
		}
	} else {
		FileHandle.standardError.write("not found: \(phrase)\n".data(using: .utf8)!)
	}
	found.append(rects)
}
let json = try JSONSerialization.data(withJSONObject: ["size": [W, H], "phrases": found])
try json.write(to: URL(fileURLWithPath: a[5]))
print("\(a[4]): \(W)x\(H), \(found.map { $0.count }) lines per phrase")
