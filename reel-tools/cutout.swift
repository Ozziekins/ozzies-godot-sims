// Cuts the person (or main subject) out of a photo with Vision and saves a
// transparent PNG cropped to them, for sticker-style cut-outs in a reel.
//   cutout <photo.jpg> <out.png>
import AppKit
import CoreImage
import Vision

let a = CommandLine.arguments
let input = CIImage(contentsOf: URL(fileURLWithPath: a[1]))!
let req = VNGenerateForegroundInstanceMaskRequest()
let handler = VNImageRequestHandler(ciImage: input)
try handler.perform([req])
guard let obs = req.results?.first else { print("no subject found"); exit(1) }
let masked = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: true)
let img = CIImage(cvPixelBuffer: masked)
let ctx = CIContext()
let png = ctx.pngRepresentation(of: img, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
try png.write(to: URL(fileURLWithPath: a[2]))
print("\(a[2]): \(Int(img.extent.width))x\(Int(img.extent.height))")
