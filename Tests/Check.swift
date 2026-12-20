import Foundation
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
        print("OK",catalog.count,"orbits",radio.count,"channels, Doppler, coordinates, pointer")
    }
}
