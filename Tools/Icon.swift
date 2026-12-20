import AppKit
let dest = URL(fileURLWithPath:"App/Assets.xcassets/AppIcon.appiconset",isDirectory:true)
try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
let info = #"{"info":{"version":1,"author":"xcode"}}"#
try info.write(to:dest.deletingLastPathComponent().appendingPathComponent("Contents.json"),atomically:true,encoding:.utf8)
let spec = #"{"images":[{"size":"1024x1024","idiom":"universal","platform":"ios","filename":"Orbit.png"}],"info":{"version":1,"author":"xcode"}}"#
try spec.write(to:dest.appendingPathComponent("Contents.json"),atomically:true,encoding:.utf8)
let c = CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:4096,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
let mint = CGColor(red:0.32,green:1,blue:0.83,alpha:1)
let ink = CGColor(red:0.02,green:0.05,blue:0.11,alpha:1)
let blue = CGColor(red:0.07,green:0.25,blue:0.39,alpha:1)
let white = CGColor(gray:1,alpha:1)
func gradient(_ a:CGColor,_ b:CGColor) -> CGGradient {
    CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[a,b] as CFArray,locations:[0,1])!
}
c.setFillColor(ink);c.fill(CGRect(x:0,y:0,width:1024,height:1024))
c.translateBy(x:512,y:512)
c.drawRadialGradient(gradient(blue,ink),startCenter:.zero,startRadius:10,endCenter:.zero,endRadius:660,options:[])
c.rotate(by:0.59)
let ring = CGRect(x:-456,y:-151,width:912,height:302)
c.setStrokeColor(mint);c.setLineWidth(28);c.strokeEllipse(in:ring)
c.saveGState()
c.addEllipse(in:CGRect(x:-256,y:-256,width:512,height:512));c.clip()
c.drawLinearGradient(gradient(mint,blue),start:CGPoint(x:0,y:250),end:CGPoint(x:0,y:-240),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
c.clip(to:CGRect(x:-500,y:-500,width:1000,height:500))
c.setStrokeColor(ink);c.setLineWidth(68);c.strokeEllipse(in:ring)
c.setStrokeColor(white);c.setLineWidth(28);c.strokeEllipse(in:ring);c.restoreGState()
c.setFillColor(white);c.fillEllipse(in:CGRect(x:286,y:43,width:116,height:116))
c.setFillColor(mint);c.fillEllipse(in:CGRect(x:-337,y:200,width:38,height:38))
let img = NSBitmapImageRep(cgImage:c.makeImage()!)
try img.representation(using:.png,properties:[:])!.write(to:dest.appendingPathComponent("Orbit.png"))
