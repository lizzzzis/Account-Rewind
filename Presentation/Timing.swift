import AVFoundation
import Foundation
for path in CommandLine.arguments.dropFirst() {
let a=AVURLAsset(url:URL(fileURLWithPath:path))
let t=a.tracks(withMediaType:.video).first!
let r=try AVAssetReader(asset:a)
let reader=AVAssetReaderTrackOutput(track:t,outputSettings:nil)
r.add(reader)
r.startReading()
var pts:[Double]=[]
while let f=reader.copyNextSampleBuffer(){pts.append(CMSampleBufferGetPresentationTimeStamp(f).seconds)}
pts.sort()
print(path, "samples",pts.count,"duration",a.duration.seconds)
let gaps=zip(pts,pts.dropFirst()).map{($0.0,$0.1-$0.0)}.filter{$0.1 > 0.045}.sorted{$0.1 > $1.1}
print("Gaps >45ms:",gaps.count,gaps.prefix(10).map{String(format:"%.2f+%.3f",$0.0,$0.1)})
print("Wave frames",pts.filter{$0>17 && $0<20}.count)
}
