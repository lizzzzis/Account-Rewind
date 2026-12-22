import AVFoundation
import AppKit
import CoreGraphics
import Foundation

let a=CommandLine.arguments
let url=URL(fileURLWithPath:a[1])
let movie=AVURLAsset(url:url)
guard let track=movie.tracks(withMediaType:.video).first else { fatalError("Missing video") }
print(url.lastPathComponent,track.naturalSize,String(format:"%.3f s  %.3f fps  %.2f Mbps",movie.duration.seconds,track.nominalFrameRate,track.estimatedDataRate/1e6))
if a.count<3 {exit(0)}
let samples=a[3].split(separator:",").map{Double($0)!}
let cw=Int(a[4])!, columns=Int(a[5])!
let ch=Int(Double(cw)*track.naturalSize.height/track.naturalSize.width)
let rows=(samples.count+columns-1)/columns
let ctx=CGContext(data:nil,width:cw*columns,height:ch*rows,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.interpolationQuality = .high
let g=AVAssetImageGenerator(asset:movie)
g.requestedTimeToleranceBefore=CMTime(value:1,timescale:30)
g.requestedTimeToleranceAfter=CMTime(value:1,timescale:30)
for (i,t) in samples.enumerated() {
    try autoreleasepool {
        let photo=try g.copyCGImage(at:CMTime(seconds:t,preferredTimescale:600),actualTime:nil)
        ctx.draw(photo,in:CGRect(x:(i%columns)*cw,y:(rows-1-i/columns)*ch,width:cw,height:ch))
    }
}
let pic=NSBitmapImageRep(cgImage:ctx.makeImage()!)
try pic.representation(using:.jpeg,properties:[.compressionFactor:0.94])!.write(to:URL(fileURLWithPath:a[2]))
