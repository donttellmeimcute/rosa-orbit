import SwiftUI
import ARKit
import CoreMotion
import AVFoundation
import CoreLocation
import simd

@MainActor final class Compass: ObservableObject {
    private let motion = CMMotionManager()
    private let location = CLLocationManager()
    @Published var rotation: CMRotationMatrix?
    @Published var warning = ""
    @Published var magnetic = false
    func start() {
        guard !motion.isDeviceMotionActive else {return}
        let frames = CMMotionManager.availableAttitudeReferenceFrames()
        let authorized = [.authorizedAlways,.authorizedWhenInUse].contains(location.authorizationStatus)
        magnetic = !(authorized && frames.contains(.xTrueNorthZVertical))
        let frame: CMAttitudeReferenceFrame = magnetic ? .xMagneticNorthZVertical : .xTrueNorthZVertical
        guard motion.isDeviceMotionAvailable, frames.contains(frame) else {
            warning = "Este equipo no ofrece giroscopio y brújula calibrada."
            return
        }
        warning = "Calibrando brújula…"
        motion.showsDeviceMovementDisplay = true
        motion.deviceMotionUpdateInterval = 1.0/30
        motion.startDeviceMotionUpdates(using:frame,to:.main) { [weak self] data,error in
            Task { @MainActor in
                guard let self, self.motion.isDeviceMotionActive else {return}
                guard let data else {self.warning = "No hay lectura de orientación."; return}
                self.rotation = data.attitude.rotationMatrix
                let accuracy = data.magneticField.accuracy
                self.warning = (accuracy == .uncalibrated || accuracy == .low) ? "Aleja los imanes y mueve el iPhone en forma de ocho." : ""
            }
        }
    }
    func stop() { motion.stopDeviceMotionUpdates();rotation = nil }
    func direction(_ p:Fix) -> Aim? {
        guard let m = rotation else {return nil}
        let v = Aim.northWestUp(az:p.az,el:p.el)
        return Aim(right:m.m11*v.x + m.m12*v.y + m.m13*v.z,
                   up:m.m21*v.x + m.m22*v.y + m.m23*v.z,
                   forward: -(m.m31*v.x + m.m32*v.y + m.m33*v.z))
    }
}

// The optical axis is -Z. ARKit's gravityAndHeading frame is east, up, south.
struct SkyCamera: UIViewRepresentable {
    var fix: Fix
    @Binding var direction: Aim?
    @Binding var offset: CGPoint?
    @Binding var message: String
    func makeCoordinator() -> Driver {Driver(self)}
    func makeUIView(context:Context) -> ARSCNView {
        let view = ARSCNView(frame:.zero)
        let driver = context.coordinator
        driver.view = view
        view.session.delegate = driver
        view.session.delegateQueue = .main
        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravityAndHeading
        view.session.run(config)
        return view
    }
    func updateUIView(_ uiView:ARSCNView,context:Context) {context.coordinator.parent = self}
    static func dismantleUIView(_ view:ARSCNView,coordinator:Driver) {
        view.session.delegate = nil
        view.session.pause()
        coordinator.view = nil
    }
    final class Driver: NSObject, ARSessionDelegate {
        var parent: SkyCamera
        weak var view: ARSCNView?
        var previous = 0.0
        init(_ owner:SkyCamera) {parent = owner}
        func session(_ session:ARSession,didFailWithError error:Error) {
            parent.message = "No se pudo alinear la cámara. Usa el modo Giro o revisa los permisos."
            parent.direction = nil;parent.offset = nil
        }
        func session(_ session:ARSession,didUpdate frame:ARFrame) {
            guard let view,frame.timestamp - previous > 0.032,view.bounds.width > 0 else {return}
            previous = frame.timestamp
            let cam = frame.camera
            guard case .normal = cam.trackingState else {
                parent.direction = nil;parent.offset = nil
                parent.message = "Mueve despacio el iPhone hacia un objeto iluminado para calibrar."
                return
            }
            parent.message = ""
            let v = Aim.northWestUp(az:parent.fix.az,el:parent.fix.el)
            let ray = SIMD4<Float>(Float(-v.y),Float(v.z),Float(-v.x),0)
            let local = cam.viewMatrix(for:.portrait) * ray
            parent.direction = Aim(right:Double(local.x),up:Double(local.y),forward:Double(-local.z))
            guard local.z < -0.01 else {parent.offset = nil;return}
            let q = cam.transform.columns.3 + ray * 20
            let p = cam.projectPoint(SIMD3(q.x,q.y,q.z),orientation:.portrait,viewportSize:view.bounds.size)
            parent.offset = CGPoint(x:p.x-view.bounds.midX,y:p.y-view.bounds.midY)
        }
    }
}

struct Pointer: View {
    @ObservedObject var tracker: Tracker
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var compass = Compass()
    @State private var ar = false
    @State private var ray: Aim?
    @State private var pixel: CGPoint?
    @State private var message = ""
    @State private var locked = false
    @State private var active = false
    private func toggle() async {
        if ar { ar = false;message = "";compass.start();return }
        guard ARWorldTrackingConfiguration.isSupported else {message = "ARKit no está disponible.";return}
        guard [.authorizedAlways,.authorizedWhenInUse].contains(CLLocationManager().authorizationStatus) else {
            message = "Activa la ubicación para alinear la cámara al norte verdadero."
            return
        }
        let allowed = await AVCaptureDevice.requestAccess(for:.video)
        guard allowed,active else {message = "Permite el uso de Cámara en Ajustes para activar AR.";return}
        compass.stop()
        ray = nil;pixel = nil;message = "Alineando al norte…";ar = true
    }
    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let point = tracker.fix
            let aim = ar ? ray : point.flatMap {compass.direction($0)}
            let above = (point?.el ?? -90) >= 0
            ZStack {
                Color.space
                if ar,let point,phase == .active {
                    SkyCamera(fix:point,direction:$ray,offset:$pixel,message:$message)
                } else {
                    RadialGradient(colors:[Color.teal.opacity(0.22),Color.space],center:.center,startRadius:0,endRadius:350)
                    ForEach([120,220,320],id:\.self) { n in
                        Circle().stroke(.white.opacity(0.13),style:StrokeStyle(lineWidth:1,dash:[3,6])).frame(width:CGFloat(n))
                    }
                }
                if let aim, above || !ar {
                    let radius = min(size.width,size.height)*0.35
                    let a = aim.arrow * .pi / 180
                    let inside = ar && pixel.map{abs($0.x) < size.width/2-28 && abs($0.y) < size.height/2-175} == true
                    if inside,let pixel {
                        Image(systemName:"dot.scope").font(.system(size:42)).foregroundStyle(Color.mint).offset(x:pixel.x,y:pixel.y)
                    } else if aim.error > 3 {
                        Image(systemName:"location.north.fill").font(.system(size:35))
                            .rotationEffect(.degrees(aim.arrow)).foregroundStyle(above ? Color.mint : Color.orange)
                            .offset(x:sin(a)*radius,y:-cos(a)*radius)
                    }
                }
                Image(systemName:"plus.viewfinder").font(.system(size:64,weight:.light))
                    .foregroundStyle(locked ? Color.mint : Color.white).shadow(radius:4)
                VStack(spacing:10) {
                    HStack {
                        Button {dismiss()} label:{Image(systemName:"xmark.circle.fill").font(.title)}
                        Spacer()
                        Text(ar ? "CÁMARA AR" : "GIROSCOPIO").font(.caption.bold()).tracking(2)
                        Spacer()
                        Button(ar ? "Giro" : "AR") { Task {await toggle()} }.buttonStyle(.borderedProminent).tint(.teal)
                    }
                    Text(tracker.chosen?.name ?? "").font(.title2.bold()).lineLimit(1)
                    if let point {Text(String(format:"AZ %.1f°    EL %+.1f°",point.az,point.el)).monospacedDigit()}
                    if !above {Text("Bajo el horizonte · espera el siguiente pase").foregroundStyle(.orange)}
                    Spacer()
                    if let aim, above || !ar {
                        Text(locked ? "En la mira" : String(format:"%.1f° de separación",aim.error)).font(.title2.bold())
                    }
                    if !ar && compass.magnetic {Text("Norte magnético · aproximado").foregroundStyle(.orange)}
                    if !message.isEmpty {Text(message)}
                    if !ar && !compass.warning.isEmpty {Text(compass.warning)}
                    Text("Apunta con la cámara trasera y sigue la flecha.").font(.footnote)
                }.multilineTextAlignment(.center).foregroundStyle(.white).shadow(color:.black,radius:3)
                    .padding(.horizontal,22).padding(.top,66).padding(.bottom,48)
                    .background(LinearGradient(colors:[.black.opacity(0.9),.clear,.clear,.black.opacity(0.9)],startPoint:.top,endPoint:.bottom))
            }
            .onChange(of:above && (aim?.error ?? 180) < 3) {_,value in locked = value}
            .sensoryFeedback(.success,trigger:locked) { _,new in new }
        }.ignoresSafeArea()
        .onAppear {active = true;compass.start()}
        .onDisappear {active = false;compass.stop()}
        .onChange(of:phase) {_,value in
            if value != .active {compass.stop();ray = nil;pixel = nil}
            else if !ar {compass.start()}
        }
    }
}
