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
    private var sampleTime = 0.0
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
                self.sampleTime = ProcessInfo.processInfo.systemUptime
                self.rotation = data.attitude.rotationMatrix
                let accuracy = data.magneticField.accuracy
                self.warning = (accuracy == .uncalibrated || accuracy == .low) ? "Aleja los imanes y mueve el iPhone en forma de ocho." : ""
            }
        }
    }
    func stop() { motion.stopDeviceMotionUpdates();rotation = nil }
    func direction(_ p:Fix) -> Aim? {
        guard let m = rotation, ProcessInfo.processInfo.systemUptime - sampleTime < 0.75 else {return nil}
        let v = Aim.northWestUp(az:p.az,el:p.el)
        return Aim(right:m.m11*v.x + m.m12*v.y + m.m13*v.z,
                   up:m.m21*v.x + m.m22*v.y + m.m23*v.z,
                   forward: -(m.m31*v.x + m.m32*v.y + m.m33*v.z))
    }
}

struct CameraSample {
    let direction: Aim
    let offset: CGPoint?
}

// Keep ARSCNView in charge of its session delegate. Sample its current frame
// on the main thread. A sky target needs orientation, not world translation.
struct SkyCamera: UIViewRepresentable {
    let fix: Fix
    @Binding var sample: CameraSample?
    @Binding var message: String
    func makeCoordinator() -> Driver {Driver(self)}
    func makeUIView(context:Context) -> ARSCNView {
        let view = ARSCNView(frame:.zero)
        view.preferredFramesPerSecond = 30
        let driver = context.coordinator
        driver.view = view
        view.delegate = driver
        let config = AROrientationTrackingConfiguration()
        config.worldAlignment = .gravityAndHeading
        view.session.run(config)
        driver.start()
        return view
    }
    func updateUIView(_ uiView:ARSCNView,context:Context) {context.coordinator.parent = self}
    static func dismantleUIView(_ view:ARSCNView,coordinator:Driver) {
        coordinator.stop()
        view.delegate = nil
        view.session.pause()
    }
    final class Driver: NSObject, ARSCNViewDelegate {
        var parent: SkyCamera
        weak var view: ARSCNView?
        private var timer: Timer?
        private var previous = -1.0
        private var lastFrame = 0.0
        private var failed = false
        init(_ owner:SkyCamera) {parent = owner}
        func start() {
            lastFrame = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval:1.0/30,repeats:true) { [weak self] _ in self?.readFrame() }
            self.timer = timer
            RunLoop.main.add(timer,forMode:.common)
        }
        func stop() {
            timer?.invalidate()
            timer = nil
            view = nil
        }
        func session(_ session:ARSession,didFailWithError error:Error) {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.view != nil else {return}
                self.failed = true
                self.clear("Cámara sin seguimiento. Cambia a Giro y vuelve a abrir AR.")
            }
        }
        func clear(_ text:String) {
            if parent.sample != nil {parent.sample = nil}
            if parent.message != text {parent.message = text}
        }
        private func readFrame() {
            guard !failed, let view,view.bounds.width > 0,view.bounds.height > 0 else {return}
            let now = ProcessInfo.processInfo.systemUptime
            guard let frame = view.session.currentFrame, frame.timestamp != previous else {
                if now - lastFrame > 0.5 {clear("Esperando la cámara…")}
                return
            }
            previous = frame.timestamp
            lastFrame = now
            let cam = frame.camera
            guard case .normal = cam.trackingState else {
                clear("Calibrando AR. Mueve el iPhone despacio.")
                return
            }
            if !parent.message.isEmpty {parent.message = ""}
            let v = Aim.northWestUp(az:parent.fix.az,el:parent.fix.el)
            let ray = SIMD4<Float>(Float(-v.y),Float(v.z),Float(-v.x),0)
            let local = cam.viewMatrix(for:.portrait) * ray
            let direction = Aim(right:Double(local.x),up:Double(local.y),forward:Double(-local.z))
            var offset: CGPoint?
            if local.z < -0.01 {
                let q = cam.transform.columns.3 + ray * 20
                let p = cam.projectPoint(SIMD3(q.x,q.y,q.z),orientation:.portrait,viewportSize:view.bounds.size)
                offset = CGPoint(x:p.x-view.bounds.midX,y:p.y-view.bounds.midY)
            }
            parent.sample = CameraSample(direction:direction,offset:offset)
        }
    }
}

struct GuidanceOverlay: View {
    let guide: PointerGuide?
    private var accent: Color {guide?.belowHorizon == true ? .orange : .signal}
    var body: some View {
        ZStack {
            if let guide {
                if let p = guide.marker {
                    Image(systemName:"dot.scope")
                        .font(.system(size:32,weight:.bold))
                        .foregroundStyle(accent)
                        .frame(width:42,height:42).background(.black.opacity(0.8),in:Circle())
                        .offset(x:p.x,y:p.y)
                }
                Image(systemName:"arrow.up")
                    .font(.system(size:33,weight:.heavy))
                    .rotationEffect(.degrees(guide.arrowAngle))
                    .foregroundStyle(.black)
                    .frame(width:56,height:56)
                    .background(accent,in:Circle())
                    .overlay(Circle().stroke(.black,lineWidth:3))
                    .shadow(color:.black.opacity(0.9),radius:5,y:2)
                    .offset(x:guide.arrowOffset.x,y:guide.arrowOffset.y)
                    .accessibilityLabel("Flecha de apuntado")
                    .accessibilityIdentifier("orbit.pointer.arrow")
            }
            Image(systemName:guide?.aligned == true ? "checkmark.circle.fill" : "plus.viewfinder")
                .font(.system(size:54,weight:.medium))
                .foregroundStyle(guide?.aligned == true ? Color.signal : .white)
                .shadow(color:.black,radius:3)
        }.allowsHitTesting(false)
    }
}

struct Pointer: View {
    @ObservedObject var tracker: Tracker
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var compass = Compass()
    @State private var ar = false
    @State private var sample: CameraSample?
    @State private var message = ""
    @State private var active = false

    private func toggle() async {
        if ar {ar = false;sample = nil;message = "";return}
        guard AROrientationTrackingConfiguration.isSupported else {message = "ARKit no está disponible.";return}
        guard [.authorizedAlways,.authorizedWhenInUse].contains(CLLocationManager().authorizationStatus) else {
            message = "Activa la ubicación para alinear la cámara al norte verdadero."
            return
        }
        let allowed = await AVCaptureDevice.requestAccess(for:.video)
        guard allowed,active else {message = "Permite el uso de Cámara en Ajustes para activar AR.";return}
        // Keep the motion stream alive even if the camera cannot track the sky.
        sample = nil;message = "Alineando al norte…";ar = true
    }

    #if targetEnvironment(simulator)
    // Exercises the actual overlay without claiming a simulated camera fix.
    private var scenario: String? {
        ProcessInfo.processInfo.arguments.first(where:{$0.hasPrefix("--aim=")}).map { String($0.dropFirst(6)) }
    }
    private func preview(_ test:String) -> some View {
        GeometryReader { geo in
            let below = test == "horizon"
            let fallback = test == "motion"
            let point = Fix(az:115,el:below ? -24 : 33,km:900,lat:0,lon:0,alt:420,rate:0)
            let direction = below ? Aim(right:0.6,up:-0.8,forward:0) : Aim(right:0.12,up:0.09,forward:0.988686)
            let guide = PointerGuide(elevation:point.el,camera:fallback ? nil : direction,
                                     motion:Aim(right:-0.8,up:0.6,forward:0),
                                     projection:CGPoint(x:72,y:-54),size:geo.size)
            ZStack {
                LinearGradient(colors:below ? [.indigo,Color.space] : [.blue,.white,.cyan],startPoint:.top,endPoint:.bottom)
                controls(point:point,guide:guide)
                GuidanceOverlay(guide:guide).zIndex(1)
                Text("SIMULACIÓN").font(.caption.bold()).offset(y:186).foregroundStyle(.black).padding(4)
            }.frame(width:geo.size.width,height:geo.size.height)
        }.ignoresSafeArea().onAppear {ar = true}
    }
    #endif
    var body: some View {
        #if targetEnvironment(simulator)
        if let scenario {preview(scenario)} else {live}
        #else
        live
        #endif
    }
    private var live: some View {
        GeometryReader { geo in
            let point = tracker.fix
            let guide = point.flatMap {
                PointerGuide(elevation:$0.el, camera:ar ? sample?.direction : nil,
                             motion:compass.direction($0),projection:sample?.offset,size:geo.size)
            }
            ZStack {
                Color.space
                if ar,let point,phase == .active {
                    SkyCamera(fix:point,sample:$sample,message:$message)
                        .frame(width:geo.size.width,height:geo.size.height)
                } else {
                    RadialGradient(colors:[Color.teal.opacity(0.22),Color.space],center:.center,startRadius:0,endRadius:350)
                    ForEach([120,220,300],id:\.self) { n in
                        Circle().stroke(.white.opacity(0.13),style:StrokeStyle(lineWidth:1,dash:[3,6])).frame(width:CGFloat(n))
                    }
                }
                controls(point:point,guide:guide)
                GuidanceOverlay(guide:guide).zIndex(1)
            }
            .frame(width:geo.size.width,height:geo.size.height)
            .sensoryFeedback(.success,trigger:guide?.aligned == true) { _,new in new }
        }.ignoresSafeArea()
        .onAppear {active = true;compass.start()}
        .onDisappear {active = false;compass.stop()}
        .onChange(of:phase) {_,value in
            if value != .active {compass.stop();sample = nil}
            else {compass.start()}
        }
        .onChange(of:tracker.fix == nil) {_,missing in if missing {sample = nil}}
    }
    private func controls(point:Fix?,guide:PointerGuide?) -> some View {
        VStack(spacing:8) {
            HStack {
                Button {dismiss()} label:{Image(systemName:"xmark.circle.fill").font(.title)}.accessibilityLabel("Cerrar")
                Spacer()
                Text(ar ? "CÁMARA AR" : "GIROSCOPIO").font(.caption.bold()).tracking(2)
                Spacer()
                Button(ar ? "Giro" : "AR") { Task {await toggle()} }.buttonStyle(.borderedProminent).tint(.teal)
            }
            Text(tracker.chosen?.name ?? "").font(.title2.bold()).lineLimit(1)
            if let point {
                Text(String(format:"AZ %.1f°    EL %+.1f°",point.az,point.el)).monospacedDigit()
                if point.el < 0 {Text("Bajo el horizonte · sin visibilidad").bold().foregroundStyle(.orange)}
            }
            Spacer()
            if let guide {
                Text(guide.aligned ? "En la mira" : String(format:"%.1f° de separación",guide.aim.error)).font(.title2.bold())
                if guide.aim.forward < 0 { Text("El satélite está detrás de ti.").font(.subheadline.bold()) }
                if ar && !guide.usingCamera {Text("Guía por giroscopio").foregroundStyle(Color.signal)}
                if !guide.usingCamera && compass.magnetic {Text("Norte magnético · aproximado").foregroundStyle(.orange)}
            } else {
                Text(point == nil ? "Esperando la posición del satélite…" : "Esperando la orientación del iPhone…")
            }
            if !message.isEmpty {Text(message).font(.footnote)}
            if guide?.usingCamera != true && !compass.warning.isEmpty {Text(compass.warning).font(.footnote)}
            if let guide, !guide.aligned {
                Text(guide.belowHorizon ? "La flecha naranja indica la dirección calculada." : "Gira el iPhone en la dirección de la flecha.").font(.footnote)
            }
        }.multilineTextAlignment(.center).foregroundStyle(.white).shadow(color:.black,radius:3)
            .padding(.horizontal,20).padding(.top,65).padding(.bottom,46)
            .background(LinearGradient(colors:[.black.opacity(0.9),.clear,.clear,.black.opacity(0.9)],startPoint:.top,endPoint:.bottom))
    }
}
