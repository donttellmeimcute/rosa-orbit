import SwiftUI
import MapKit
import SceneKit

extension Color {
    static let space = Color(red:0.025,green:0.055,blue:0.105)
    static let panel = Color(red:0.065,green:0.108,blue:0.166)
    static let signal = Color(red:0.39,green:0.94,blue:0.82)
}
extension View {
    func card() -> some View {
        padding(16).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color.panel,in:RoundedRectangle(cornerRadius:22))
            .overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.07)))
    }
}
let credits = [25544:"ISS · NASA / Michael D. Carbajal",20580:"Hubble · NASA Science",
               27424:"Aqua · NASA / Christopher R. Meaney",25994:"Terra · NASA / Christian A. Lopez",
               39084:"Landsat 8 · NASA / Christopher R. Meaney"]
struct Spacecraft: UIViewRepresentable {
    let id: Int
    func makeUIView(context:Context) -> SCNView {
        let v = SCNView()
        let scene = SCNScene()
        v.scene = scene
        v.backgroundColor = .clear
        v.allowsCameraControl = true
        v.autoenablesDefaultLighting = false
        v.antialiasingMode = .multisampling4X
        guard let url = Bundle.main.url(forResource:String(id),withExtension:"mesh"),
              let d = try? Data(contentsOf:url), d.count >= 8 else {return v}
        func count(_ offset:Int) -> Int { d.withUnsafeBytes {Int($0.loadUnaligned(fromByteOffset:offset,as:UInt32.self))} }
        let n = count(0), faces = count(4)
        guard n>0,n<65536,faces>0,d.count == 8+24*n+6*faces else {return v}
        func source(_ type: SCNGeometrySource.Semantic,_ at:Int) -> SCNGeometrySource {
            SCNGeometrySource(data:d,semantic:type,vectorCount:n,usesFloatComponents:true,componentsPerVector:3,
                              bytesPerComponent:4,dataOffset:at,dataStride:12)
        }
        let index = SCNGeometryElement(data:d.subdata(in:(8+24*n)..<d.count),primitiveType:.triangles,primitiveCount:faces,bytesPerIndex:2)
        let geo = SCNGeometry(sources:[source(.vertex,8),source(.normal,8+12*n)],elements:[index])
        let mat = SCNMaterial()
        mat.diffuse.contents = UIColor(white:0.92,alpha:1)
        mat.specular.contents = UIColor.white
        mat.lightingModel = .blinn
        mat.isDoubleSided = true
        geo.materials = [mat]
        let node = SCNNode(geometry:geo)
        node.eulerAngles = SCNVector3(0.36,0.54,-0.2)
        if id == 25544 || id == 25994 { node.eulerAngles.y = 1.13 }
        scene.rootNode.addChildNode(node)
        func light(_ pos:SCNVector3, _ color:UIColor, _ power:CGFloat) {
            let l = SCNNode()
            l.light = SCNLight();l.light?.type = .omni;l.light?.color = color;l.light?.intensity = power
            l.position = pos
            scene.rootNode.addChildNode(l)
        }
        light(SCNVector3(-2,3,4),.white,1300)
        light(SCNVector3(2,-2,1),.systemTeal,800)
        light(SCNVector3(0,2,-3),.systemBlue,950)
        let camera = SCNNode()
        camera.camera = SCNCamera();camera.camera?.fieldOfView = 43; camera.camera?.zNear = 0.01
        camera.position = SCNVector3(0,0,3.55)
        scene.rootNode.addChildNode(camera);v.pointOfView = camera
        v.defaultCameraController.target = SCNVector3Zero
        return v
    }
    func updateUIView(_ view:SCNView,context:Context) {}
}

struct GroundMap: View {
    let point: Fix
    let site: Site
    let path: [Waypoint]
    var body: some View {
        Map(initialPosition:.region(MKCoordinateRegion(center:CLLocationCoordinate2D(latitude:point.lat,longitude:point.lon),span:MKCoordinateSpan(latitudeDelta:100,longitudeDelta:175)))) {
            if !path.isEmpty {
                MapPolyline(coordinates:path.map {CLLocationCoordinate2D(latitude:$0.lat,longitude:$0.lon)})
                    .stroke(Color.signal,style:StrokeStyle(lineWidth:2,dash:[5,3]))
            }
            Marker("Estación",systemImage:"antenna.radiowaves.left.and.right",coordinate:CLLocationCoordinate2D(latitude:site.lat,longitude:site.lon)).tint(.indigo)
            Annotation("Satélite",coordinate:CLLocationCoordinate2D(latitude:point.lat,longitude:point.lon)) {
                Image(systemName:"antenna.radiowaves.left.and.right").foregroundStyle(Color.space).padding(9).background(Color.signal,in:Circle())
            }
        }.mapStyle(.standard(elevation:.flat,emphasis:.muted,pointsOfInterest:.excludingAll))
            .frame(height:235).clipShape(RoundedRectangle(cornerRadius:20))
    }
}
struct Dial: View {
    let point: Fix
    var body: some View {
        ZStack {
            ForEach(0..<36,id:\.self) {i in
                Capsule().fill(i % 9 == 0 ? Color.signal : .white.opacity(0.36))
                    .frame(width:2,height:i % 3 == 0 ? 10 : 4)
                    .offset(y:-63).rotationEffect(.degrees(Double(i)*10))
            }
            ForEach(0..<3,id:\.self) {i in
                Circle().stroke(.white.opacity(0.15)).frame(width:CGFloat(38*(i+1)))
            }
            Text("N").font(.caption2.bold()).offset(y:-49)
            Image(systemName:"location.north.fill").foregroundStyle(point.el >= 0 ? Color.signal : .orange)
                .rotationEffect(.degrees(point.az)).font(.title3)
            Circle().fill(point.el >= 0 ? Color.signal : .orange)
                .frame(width:11,height:11).shadow(color:.mint,radius:7)
                .offset(y:-57*max(0,min(1,1-point.el/90))).rotationEffect(.degrees(point.az))
        }.frame(width:138,height:138).accessibilityHidden(true)
    }
}
