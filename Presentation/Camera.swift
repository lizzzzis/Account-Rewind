// Frame a single simulator recording. Source time and playback time are identical.
import AVFoundation
import CoreImage
import SwiftUI
import AppKit

let args=CommandLine.arguments
let light = args.contains("--light")
let root=URL(fileURLWithPath:args[1],isDirectory:true)
let side=args.count>3 ? Int(args[3])! : 1440
let frame=CGRect(x:0,y:0,width:side,height:side)
let space=CGColorSpace(name:CGColorSpace.sRGB)!
let ci=CIContext(options:[.cacheIntermediates:false,.workingColorSpace:space])
func smooth(_ x:Double)->Double {
    let v=min(1,max(0,x))
    return v*v*v*(10+v*(-15+v*6))
}
func color(_ n:Int,_ alpha:Double=1)->CGColor {
    CGColor(colorSpace:space,components:[CGFloat(n>>16)/255,CGFloat((n>>8)&255)/255,CGFloat(n&255)/255,alpha])!
}
func drawing(_ w:Int,_ h:Int,_ block:(CGContext)->Void)->CIImage {
    let ctx=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:space,
        bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    block(ctx)
    return CIImage(cgImage:ctx.makeImage()!)
}
func gradient(_ colors:[Int],_ stops:[CGFloat]? = nil)->CGGradient {
    CGGradient(colorsSpace:space,colors:colors.map{ color($0) } as CFArray, locations:stops)!
}
func surround(_ dark:Bool, alert:Bool = false)->CIImage {
    drawing(side,side) { ctx in
        let colors = alert ? [0x210920,0x601124,0xBA2039,0xFF9276] : dark
            ? [0x040B20,0x102955,0x235388,0x7EA4CA]
            : [0x98C9F7,0xBDDEFF,0xDDEEFF,0xF4F4FF]
        ctx.drawLinearGradient(gradient(colors,[0,0.31,0.66,1]),start:CGPoint(x:frame.midX,y:frame.maxY),end:CGPoint(x:frame.midX,y:0),options:[])
        let tint = alert ? 0xFF714F : dark ? 0x67C2FF : 0xFAFEFF
        let glow=CGGradient(colorsSpace:space,colors:[color(tint,dark ? 0.23 : 0.36),color(tint,0)] as CFArray,locations:nil)!
        let center=CGPoint(x:frame.width*(dark ? 0.21:0.73),y:frame.height*0.25)
        ctx.drawRadialGradient(glow,startCenter:center,startRadius:0,endCenter:center,endRadius:frame.width*0.81,options:[])
    }
}
let night=surround(true),day=surround(false),crimson=surround(true,alert:true)
let screen=CGRect(x:0,y:0,width:1206,height:2622)
let inset=210
func silhouette(_ offset:CGFloat)->CGPath {
    RoundedRectangle(cornerRadius:186+offset,style:.continuous).path(in:screen.insetBy(dx:-offset,dy:-offset)).cgPath
}
let mask=drawing(1206,2622) { c in
    c.addPath(silhouette(0))
    c.setFillColor(color(0xffffff))
    c.fillPath()
}
func hardware(_ dark:Bool)->CIImage {
    let w=1206+2*inset,h=2622+2*inset
    return drawing(w,h) { c in
        c.translateBy(x:CGFloat(inset),y:CGFloat(inset))
        let graphite=[0x33394E,0xAAAFBF,0x232634,0x71798A,0x191C28,0x979DAF,0x313344]
        let silver=[0x818FA4,0xFFFFFF,0xB0BDC9,0xFAFAFE,0xA2AAB6,0xFFFFFF,0x9EAEBA]
        let steel=gradient(dark ? graphite:silver,[0,0.09,0.22,0.46,0.73,0.92,1])
        func shell(_ pad:CGFloat,_ fill:CGColor) {
            c.addPath(silhouette(pad)); c.setFillColor(fill); c.fillPath()
        }
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-33),blur:84,color:color(0x01081E,0.52))
        shell(32,color(0x0C1420))
        c.restoreGState()
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-9),blur:15,color:color(0x061126,0.38))
        shell(31,color(0x0C1420))
        c.restoreGState()
        for (x,y,len) in [(-44,2041,106),(-44,1794,198),(-44,1550,198),(1235,1642,324)] {
            c.saveGState()
            let button=CGRect(x:x,y:y,width:15,height:len)
            c.addPath(CGPath(roundedRect:button,cornerWidth:7,cornerHeight:7,transform:nil))
            c.clip()
            c.drawLinearGradient(steel,start:CGPoint(x:button.minX,y:0),end:CGPoint(x:button.maxX,y:0),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            c.restoreGState()
        }
        c.saveGState()
        c.addPath(silhouette(33)); c.clip()
        c.drawLinearGradient(steel,start:CGPoint(x:55,y:2670),end:CGPoint(x:1170,y:-30),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        c.restoreGState()
        shell(31,color(dark ? 0x484E62:0xDFE6EF))
        c.saveGState()
        c.addPath(silhouette(29)); c.clip()
        c.drawLinearGradient(steel,start:CGPoint(x:1220,y:2620),end:CGPoint(x:12,y:-30),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        c.restoreGState()
        shell(23,color(0x1C1D22))
        shell(20,color(0x030305))
        shell(1,color(0x060609))
    }.transformed(by:CGAffineTransform(translationX:-CGFloat(inset),y:-CGFloat(inset)))
}

final class Phone {
    let reader:AVAssetReader
    let output:AVAssetReaderTrackOutput
    var next:CMSampleBuffer?
    var image:CIImage?
    let shell:CIImage
    let duration:Double
    var count=0
    init(_ name:String) throws {
        let url=root.appendingPathComponent(name+".mp4")
        let asset=AVURLAsset(url:url)
        duration=asset.duration.seconds
        let track=asset.tracks(withMediaType:.video).first!
        precondition(track.naturalSize == screen.size)
        reader=try AVAssetReader(asset:asset)
        output=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
        output.alwaysCopiesSampleData=false
        reader.add(output)
        shell = hardware(!light)
        precondition(reader.startReading())
        next=output.copyNextSampleBuffer()
    }
    func read(_ t:Double) {
        var newest:CMSampleBuffer?
        while let f=next, image == nil && newest == nil || CMSampleBufferGetPresentationTimeStamp(f).seconds <= t {
            newest=f
            next=output.copyNextSampleBuffer()
            count+=1
        }
        if let latest=newest,let pb=CMSampleBufferGetImageBuffer(latest) {
            let recorded = CIImage(cvPixelBuffer: pb)
            let display = recorded
            image=display.applyingFilter("CIBlendWithAlphaMask",parameters:[kCIInputBackgroundImageKey:shell,kCIInputMaskImageKey:mask])
                .cropped(to:shell.extent)
        }
    }
    // Pitch the display, frame and its contact shadow as a single rigid plane.
    // CI uses an upward Y axis. Near points below the center have a smaller divisor.
    func draw(_ stage:CIImage,x:Double,y:Double,width:Double,angle:Double,pitch:Double) -> CIImage {
        let scale=Double(side)/1200.0, s=width/1206*scale
        let image=self.image!
        if pitch < 0.000001 {
            let t=CGAffineTransform(translationX:x*scale,y:y*scale).rotated(by:angle).scaledBy(x:s,y:s).translatedBy(x:-603,y:-1311)
            return image.transformed(by:t).composited(over:stage).cropped(to:frame)
        }
        let lens = 2150.0
        let a=cos(angle), b=sin(angle), sn=sin(pitch), cs=cos(pitch)
        let size=width/1206
        let edge=1344.0*size
        // Compensate for the lower edge getting closer. Keep some downward
        // motion at the fingertip but preserve the border even on the tight shot.
        let rise=0.84 * edge * (cs/(1-edge*sn/lens)-1)
        func project(_ u:Double,_ v:Double) -> CIVector {
            let X=(u-603)*size,Y=(v-1311)*size
            let perspective=1/(1+Y*sn/lens)
            let x2=(X*a-Y*cs*b)*perspective
            let y2=(X*b+Y*cs*a)*perspective
            return CIVector(x:(x+x2)*scale,y:(y+rise+y2)*scale)
        }
        let r=image.extent
        return image.applyingFilter("CIPerspectiveTransform",parameters:[
            "inputTopLeft":project(r.minX,r.maxY), "inputTopRight":project(r.maxX,r.maxY),
            "inputBottomLeft":project(r.minX,r.minY), "inputBottomRight":project(r.maxX,r.minY)
        ]).composited(over:stage).cropped(to:frame)
    }
}

let phone = try Phone("Simulator")
let duration = min(Double(args[4])!,phone.duration)
struct Lens {
    let time: Double
    let width: Double
    let y: Double
    init(_ t: Double, _ w: Double, _ v: Double = 0) { time=t; width=w; y=v }
}
// Coordinates are in the 1200 pt presentation space. The approach to
// each control finishes before the app draws the fingertip.
let moves: [Lens] = [
    Lens(0,504), Lens(0.38,504),
    Lens(1.30,630,-27), Lens(3.90,630,-27),
    Lens(4.85,794,314), Lens(6.48,794,314),
    // Reveal the full screen as the sheet leaves and hold for 1.07 s
    // before framing the disclosure arrow.
    Lens(7.08,504), Lens(8.15,504),
    // Keep the entire row in view before moving down with the profile sheet.
    Lens(8.76,660,-148), Lens(8.92,660,-148),
    Lens(9.78,805,333), Lens(11.43,805,333),
    // Check both optional actions on the compact overview.
    Lens(12.02,675,137), Lens(13.20,675,137),
    Lens(13.84,806,336), Lens(15.31,806,336),
    Lens(15.87,695,200), Lens(17.16,695,200),
    Lens(17.86,845,382), Lens(19.22,845,382),
    Lens(19.81,518), Lens(20.64,518),
    Lens(21.33,524), Lens(21.75,524),
    Lens(22.54,510), Lens(22.88,510), Lens(23.65,504), Lens(duration,504)
]
let normal = light ? day : night
func shot(_ t:Double) -> CIImage {
    phone.read(t)
    let danger = smooth((t-0.91)/0.82)*(1-smooth((t-3.77)/0.52))
    let shake = smooth((t-1.22)/0.33)*(1-smooth((t-2.95)/0.43))
    let stage: CIImage
    if danger == 0 {stage = normal}
    else if danger == 1 {stage = crimson}
    else {
        stage = normal.applyingFilter("CIDissolveTransition", parameters:[
            kCIInputTargetImageKey:crimson, kCIInputTimeKey:danger
        ]).cropped(to:frame)
    }
    let i = moves.firstIndex { $0.time > t } ?? moves.count-1
    let a = moves[i-1], b = moves[i]
    let f = smooth((t-a.time)/max(0.001,b.time-a.time))
    let width = a.width + (b.width-a.width)*f
    let y = a.y + (b.y-a.y)*f
    // Perspective reacts only to buttons, never to the list or to scrolling.
    let hits = [6.57,11.36,15.24,17.09,19.13,22.66]
    var pitch = 0.0
    for hit in hits {
        pitch += 0.042*smooth((t-hit+0.12)/0.17)*(1-smooth((t-hit-0.05)/0.27))
    }
    let dx = shake*(2.9*sin(45.1*t)+1.4*sin(73.1*t))
    let dy = shake*(1.9*sin(39.8*t)+1.1*cos(60.2*t))
    let twist = shake*0.0039*sin(47.7*t)
    return phone.draw(stage,x:600+dx,y:600+y+dy,width:width,angle:twist,pitch:pitch)
}
let writer=try AVAssetWriter(outputURL:URL(fileURLWithPath:args[2]),fileType:.mp4)
writer.shouldOptimizeForNetworkUse=true
let colorSettings:[String:Any]=[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]
// Keep the square frame and use HEVC for the full-resolution presentation.
let is4K = side == 3840
var compression: [String: Any] = [
    AVVideoAverageBitRateKey: is4K ? 59_000_000 : 5_300_000,
    AVVideoExpectedSourceFrameRateKey: 60,
    AVVideoMaxKeyFrameIntervalKey: 120
]
if !is4K { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
let settings: [String: Any] = [
    AVVideoCodecKey: is4K ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
    AVVideoWidthKey: side, AVVideoHeightKey: side,
    AVVideoColorPropertiesKey: colorSettings,
    AVVideoCompressionPropertiesKey: compression
]
let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
    kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:side,
    kCVPixelBufferHeightKey as String:side,kCVPixelBufferMetalCompatibilityKey as String:true,
    kCVPixelBufferIOSurfacePropertiesKey as String:[:]])
writer.add(input)
precondition(writer.startWriting())
writer.startSession(atSourceTime:.zero)
let frames=Int((duration*60.0).rounded())
for i in 0..<frames {
    autoreleasepool {
        let t=Double(i)/60
        let image=shot(t)
        while !input.isReadyForMoreMediaData {
            if writer.status == .failed { fatalError(writer.error!.localizedDescription) }
            Thread.sleep(forTimeInterval:0.003)
        }
        var storage:CVPixelBuffer?
        precondition(CVPixelBufferPoolCreatePixelBuffer(nil,adapter.pixelBufferPool!,&storage)==kCVReturnSuccess)
        ci.render(image,to:storage!,bounds:frame,colorSpace:space)
        precondition(adapter.append(storage!,withPresentationTime:CMTime(value:Int64(i),timescale:60)))
    }
    if i%240==0 {print("Frame",i);fflush(stdout)}
}
input.markAsFinished()
let gate=DispatchSemaphore(value:0)
writer.finishWriting { gate.signal() }
gate.wait()
precondition(writer.status == .completed)
print("Read",phone.count,"samples. Wrote",frames,"frames at 60 fps.")
