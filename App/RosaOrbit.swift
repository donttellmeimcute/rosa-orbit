import SwiftUI

@main struct RosaOrbitApp: App {
    @StateObject private var tracker = Tracker()
    var body: some Scene {
        WindowGroup {
            Observatory(t:tracker).preferredColorScheme(.dark).tint(.signal)
        }
    }
}
struct Observatory: View {
    @ObservedObject var t: Tracker
    @State private var catalog = false
    @State private var station = false
    @State private var pointer = false
    @State private var page = 0
    @Environment(\.scenePhase) private var phase
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    HStack {
                        Button {catalog = true} label:{
                            VStack(alignment:.leading,spacing:5) {
                                Text("NORAD  \(String(t.chosen?.id ?? 0))").font(.caption.monospaced().bold()).tracking(1.8).foregroundStyle(Color.signal)
                                HStack {
                                    Text(t.chosen?.name ?? "Catálogo").font(.title.bold()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.57)
                                    Image(systemName:"chevron.down").font(.footnote.bold())
                                }
                            }
                        }.buttonStyle(.plain).accessibilityHint("Abrir catálogo")
                        Spacer()
                        if let sat = t.chosen {
                            Button {t.star(sat.id)} label:{Image(systemName:t.favorites.contains(sat.id) ? "star.fill":"star").font(.title2)}
                                .accessibilityLabel("Favorito")
                        }
                    }
                    if t.site == nil {locationPanel}
                    if let sat = t.chosen, sat.outdated {
                        Label("Elementos de hace más de 72 h. El apuntado puede desviarse.",systemImage:"exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    if !t.notice.isEmpty {Text(t.notice).font(.footnote).foregroundStyle(.orange)}
                    if !t.solutionNote.isEmpty {Text(t.solutionNote).foregroundStyle(.orange)}
                    Picker("Vista",selection:$page) {
                        Text("Órbita").tag(0)
                        Text("Pases").tag(1)
                        Text("Radio").tag(2)
                        Text("3D").tag(3)
                    }.pickerStyle(.segmented)
                    switch page {
                    case 0: orbitPanel
                    case 1: Passes(t:t)
                    case 2: RadioPanel(t:t)
                    default: modelPanel
                    }
                    if let o = t.chosen {
                        Text("Época orbital UTC · " + String(o.EPOCH.prefix(19)).replacingOccurrences(of:"T",with:" ")).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal,18).padding(.vertical,12)
            }
            .background(Color.space.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.principal) {
                    HStack {Image(systemName:"globe.americas.fill").foregroundStyle(Color.signal);Text("Rosa Orbit").bold().fixedSize()}
                }
                ToolbarItemGroup(placement:.topBarTrailing) {
                    if t.busy {ProgressView().controlSize(.small)}
                    Button {catalog = true} label:{Image(systemName:"magnifyingglass")}.accessibilityLabel("Buscar satélite")
                    Button {station = true} label:{Image(systemName:"location.circle")}.accessibilityLabel("Mi estación y ajustes")
                }
            }
            .refreshable {await t.load()}
            .sheet(isPresented:$catalog) {Catalog(t:t)}
            .sheet(isPresented:$station) {Station(t:t)}
            .fullScreenCover(isPresented:$pointer) {Pointer(tracker:t)}
        }
        .task(id:phase) {
            guard phase == .active else {return}
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--simulator-preview") {
                if let n = ProcessInfo.processInfo.arguments.first(where:{$0.hasPrefix("--page=")})?.last?.wholeNumberValue {
                    page = n
                }
                if ProcessInfo.processInfo.arguments.contains(where:{$0.hasPrefix("--aim=")}) { pointer = true }
                t.setSite(Site(lat:19.43,lon:-99.13,metres:2240))
            }
            #endif
            await t.load()
        }
        #if targetEnvironment(simulator)
        .task {
            guard ProcessInfo.processInfo.arguments.contains("--simulator-preview") else {return}
            for _ in 0..<24 {
                if let fix = t.fix, fix.km.isFinite, t.forecast?.path.count == 97, !t.links.isEmpty {
                    try? Data("ready".utf8).write(to:URL.documentsDirectory.appendingPathComponent("smoke.txt"))
                    return
                }
                try? await Task.sleep(for:.milliseconds(500))
            }
        }
        #endif
        .task(id:phase == .active) {
            guard phase == .active else {return}
            while !Task.isCancelled {
                await t.tick()
                try? await Task.sleep(for:.seconds(1))
            }
        }
    }
    var locationPanel: some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Configura tu estación",systemImage:"location.viewfinder").font(.headline)
            Text("Usa tu posición para calcular hacia dónde apuntar y cuándo pasará el satélite.").font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Button(t.locating ? "Buscando…" : "Usar GPS") {t.locate()}.buttonStyle(.borderedProminent).foregroundStyle(Color.space).disabled(t.locating)
                Button("Coordenadas") {station = true}.buttonStyle(.bordered)
            }
            if !t.locationNote.isEmpty {Text(t.locationNote).font(.caption)}
        }.card()
    }
    @ViewBuilder var orbitPanel: some View {
        if let p = t.fix, let site = t.site {
            VStack(alignment:.leading,spacing:15) {
                Label(p.el >= 0 ? "Sobre el horizonte" : "Bajo el horizonte",systemImage:p.el >= 0 ? "arrow.up.right.circle.fill":"arrow.down.right.circle.fill")
                    .font(.subheadline.bold()).foregroundStyle(p.el >= 0 ? Color.signal : .orange)
                HStack {
                    Dial(point:p)
                    Spacer()
                    VStack(alignment:.leading,spacing:12) {
                        metric("Azimut",String(format:"%.1f°",p.az))
                        metric("Elevación",String(format:"%+.1f°",p.el))
                    }.frame(minWidth:100)
                }
                Divider()
                HStack {
                    metric("Distancia",String(format:"%.0f km",p.km),small:true)
                    Spacer()
                    metric("Altitud",String(format:"%.0f km",p.alt),small:true)
                    Spacer()
                    metric("Radial",String(format:"%+.2f km/s",p.rate),small:true)
                }
                Button {pointer = true} label:{
                    Label("Abrir apuntador y AR",systemImage:"viewfinder").font(.headline).frame(maxWidth:.infinity).padding(.vertical,7)
                }.buttonStyle(.borderedProminent).foregroundStyle(Color.space)
            }.card()
            if let next = t.forecast?.passes.first(where:{$0.stop > Date().timeIntervalSince1970}) {
                Button {page = 1} label:{
                    HStack {
                        Image(systemName:"clock")
                        let started = next.start < Date().timeIntervalSince1970
                        Text(started ? "Fin del pase" : "Próximo pase")
                        Spacer()
                        if !next.open || !started { Text(Date(timeIntervalSince1970:started ? next.stop:next.start),style:.timer).monospacedDigit() }
                        else {Text("En curso")}
                        Image(systemName:"chevron.right")
                    }.font(.subheadline.bold()).card()
                }
            }
            GroundMap(point:p,site:site,path:t.forecast?.path ?? []).id(t.chosen?.id)
            Text("Trayectoria terrestre · una órbita").font(.footnote).foregroundStyle(.secondary)
            Button {station = true} label:{Label(t.locationNote,systemImage:"location.fill").font(.footnote)}
        } else if t.site == nil {
            if let id = t.chosen?.id, credits[id] != nil { modelPanel }
            else {Text("Selecciona Radio para ver frecuencias sin activar el GPS.").card()}
        } else if t.solutionNote.isEmpty { ProgressView("Calculando…").card() }
    }
    func metric(_ label:String,_ value:String,small:Bool = false) -> some View {
        VStack(alignment:.leading,spacing:3) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(small ? .subheadline.bold():.title.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
    }
    @ViewBuilder var modelPanel: some View {
        if let id = t.chosen?.id,let source = credits[id] {
            VStack(alignment:.leading,spacing:9) {
                Spacecraft(id:id).id(id).frame(height:268)
                Label("Arrastra para girar y pellizca para acercar.",systemImage:"hand.draw").font(.footnote)
                Text(source+" · Modelo simplificado, orientación ilustrativa.").font(.caption).foregroundStyle(.secondary)
            }.card()
        } else {
            ContentUnavailableView("Sin modelo disponible",systemImage:"cube",description:Text("Explora las misiones con modelo 3D en el catálogo."))
            Button("Elegir satélite"){catalog = true}.buttonStyle(.bordered)
        }
    }
}

struct Passes: View {
    @ObservedObject var t:Tracker
    func clock(_ time:Double) -> String {
        Date(timeIntervalSince1970:time).formatted(date:.omitted,time:.standard)
    }
    var body: some View {
        if t.site == nil {Text("Fija tu estación para calcular los pases.").card()}
        else if let f = t.forecast {
            Text("Próximas 24 h · hora local").font(.headline)
            Text("Horizonte geométrico. La elevación no garantiza visibilidad nocturna ni actividad de radio.").font(.footnote).foregroundStyle(.secondary)
            if !f.passes.contains(where:{$0.stop > Date().timeIntervalSince1970}) {Text("Sin pases en este intervalo.").card()}
            ForEach(f.passes) { p in
                if p.stop > Date().timeIntervalSince1970 {
                    VStack(alignment:.leading,spacing:9) {
                        HStack {
                            Text(p.start <= Date().timeIntervalSince1970 ? "En curso" : Date(timeIntervalSince1970:p.start).formatted(.dateTime.weekday(.wide).day().month())).bold()
                            Spacer()
                            Text(String(format:"Máx. %.1f°",p.peak)).foregroundStyle(Color.signal)
                        }
                        HStack {
                            Text(p.start <= Date().timeIntervalSince1970 ? "Ahora" : clock(p.start))
                            Image(systemName:"arrow.right")
                            Text(p.open ? "Más de 24 h" : clock(p.stop))
                        }.monospacedDigit()
                        Text(String(format:"Azimut inicial %.0f°  ·  final %.0f°",p.rise,p.set)).font(.footnote).foregroundStyle(.secondary)
                    }.card()
                }
            }
        } else if t.solutionNote.isEmpty {ProgressView("Calculando pases…").card()}
    }
}

struct RadioPanel: View {
    @ObservedObject var t:Tracker
    @State private var all = false
    @State private var doppler = true
    var body: some View {
        let rows = t.links.filter{all || $0.live}
        VStack(alignment:.leading,spacing:10) {
            Toggle("Doppler en tiempo real",isOn:$doppler).disabled(t.fix == nil)
            Toggle("Incluir inactivos",isOn:$all)
            Text(t.fix == nil ? "Frecuencias nominales. Configura tu estación para calcular Doppler." : "RX compensa la bajada y TX indica la subida corregida. El estado se toma del catálogo.")
                .foregroundStyle(.secondary).font(.caption)
            if !t.radioNote.isEmpty {Text(t.radioNote).foregroundStyle(.orange).font(.caption)}
        }.card()
        if rows.isEmpty { Text(all ? "No hay frecuencias publicadas para este objeto." : "No hay transmisores activos publicados.").card() }
        LazyVStack(spacing:12) {
            ForEach(rows) { c in
                VStack(alignment:.leading,spacing:10) {
                    Text(c.description).font(.headline)
                    Text([c.live ? "Activo":"Inactivo",c.service,c.invert == true ? "Inversor":nil,c.unconfirmed == true ? "Sin confirmar":nil].compactMap{$0}.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary)
                    Divider()
                    row(c,false)
                    row(c,true)
                }.card()
            }
        }.textSelection(.enabled)
        Text("SatNOGS DB · CC BY-SA 4.0. Confirma el modo operativo y tu autorización antes de transmitir. Rosa Orbit no transmite.").font(.footnote).foregroundStyle(.secondary)
    }
    func row(_ c:Channel,_ tx:Bool) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text((tx ? "↑ TX · SUBIDA  " : "↓ RX · BAJADA  ") + ((tx ? c.uplink_mode ?? c.mode : c.mode) ?? ""))
                .font(.caption.bold()).foregroundStyle(tx ? .orange : Color.signal)
            let base = c.display(tx:tx,rate:0)
            let corrected = c.display(tx:tx,rate:doppler ? (t.fix?.rate ?? 0) : 0)
            Text(corrected).font(.body.monospaced().bold()).minimumScaleFactor(0.7)
            if corrected != base {Text("Nominal · "+base).font(.caption.monospaced()).foregroundStyle(.secondary)}
        }
    }
}
