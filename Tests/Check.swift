import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@main enum Check {
    static func main() throws {
        let args = CommandLine.arguments
        let catalog = try JSONDecoder().decode([Orbit].self,from:Data(contentsOf:URL(fileURLWithPath:args[1])))
        let radio = try JSONDecoder().decode([Channel].self,from:Data(contentsOf:URL(fileURLWithPath:args[2])))
        precondition(catalog.contains { $0.id > 99999 })
        precondition(catalog.first {$0.id == 25544}?.epoch != nil)
        precondition(radio.contains {$0.norad_cat_id == 25544 && $0.uplink_low == 145990000 && $0.downlink_low == 437800000})
        precondition(Channel.tuned(145990000,rate:-7,tx:true)<145990000)
        precondition(Channel.tuned(437800000,rate:-7,tx:false)>437800000)
        precondition(Channel.tuned(437800000,rate:7,tx:false)<437800000)
        precondition(Aim.northWestUp(az:90,el:0).y < -0.99999)
        precondition(Aim.northWestUp(az:0,el:90).z > 0.99999)
        precondition(abs(Aim(right:1,up:0,forward:0).arrow - 90)<0.001)
        precondition(!Site(lat:91,lon:0,metres:0).valid)
        let east = Aim(right:1,up:0,forward:0)
        let west = Aim(right:-1,up:0,forward:0)
        let centered = Aim(right:0,up:0,forward:1)
        let rear = Aim(right:0,up:0,forward:-1)
        let invalid = Aim(right:.nan,up:0,forward:1)
        for size in [CGSize(width:320,height:568),CGSize(width:402,height:874),CGSize(width:440,height:956)] {
            func guide(_ el:Double,_ cam:Aim?,_ motion:Aim?,_ pixel:CGPoint? = nil) -> PointerGuide? {
                PointerGuide(elevation:el,camera:cam,motion:motion,projection:pixel,size:size)
            }
            precondition(guide(1,nil,nil) == nil)
            let fallback = guide(5,nil,west)!
            precondition(!fallback.usingCamera && fallback.arrowOffset.x < 0)
            precondition(guide(9,invalid,east)!.arrowOffset.x > 0)
            let lock = guide(10,centered,nil,CGPoint(x:0,y:0))!
            precondition(lock.aligned && lock.arrowOffset.y < 0 && lock.marker == nil)
            let hidden = guide(-10,centered,nil,CGPoint(x:0,y:0))!
            precondition(hidden.belowHorizon && !hidden.aligned && hidden.arrowOffset.y < 0)
            let back = guide(2,rear,west)!
            precondition(!back.aligned && back.arrowOffset.x > 0 && back.marker == nil)
            let inside = guide(2,Aim(right:0.6,up:0,forward:0.8),west,CGPoint(x:64,y:0))!
            precondition(inside.marker != nil && inside.arrowAngle == 90 && inside.arrowOffset.x < 0)
            let outside = guide(3,east,west,CGPoint(x:3000,y:5))!
            precondition(outside.usingCamera && outside.marker == nil && outside.arrowOffset.x > 0)
            for deg in 0..<360 {
                let a = Double(deg) * Double.pi / 180
                let ray = Aim(right:sin(a),up:cos(a),forward:0)
                for el in [-65.0,0.0,25.0] {
                    let result = guide(el,ray,nil)!
                    let p = result.arrowOffset
                    precondition(hypot(p.x,p.y) >= 60 && abs(p.x)+30 < size.width/2 && abs(p.y)+30 < size.height/2)
                    precondition(Double(p.x)*ray.right - Double(p.y)*ray.up > 0 && result.belowHorizon == (el < 0))
                }
            }
        }
        print("Pointer checks passed: motion fallback, visible marker, horizon, center, behind and full circle")
        print("OK",catalog.count,"orbits",radio.count,"channels, Doppler, coordinates, pointer")
    }
}
