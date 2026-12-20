import Foundation
import JavaScriptCore
import CoreLocation
import SwiftUI

actor Engine {
    private let js = JSContext()!
    private var loaded = false
    func compute<T:Decodable>(_ kind:T.Type, orbit:Orbit, site:Site, at:Date, forecast:Bool) -> T? {
        if !loaded {
            for file in ["sgp4","orbit"] {
                guard let url = Bundle.main.url(forResource:file,withExtension:"txt"),
                      let code = try? String(contentsOf:url,encoding:.utf8) else { return nil }
                js.evaluateScript(code)
                if js.exception != nil { return nil }
            }
            loaded = true
        }
        guard let elements = orbit.elements else { return nil }
        js.exception = nil
        let args: [Any] = [elements,site.lat,site.lon,site.metres,at.timeIntervalSince1970,forecast]
        guard let value = js.objectForKeyedSubscript("solve")?.call(withArguments:args),
              value.isString, let result = value.toString() else { return nil }
        return try? JSONDecoder().decode(T.self,from:Data(result.utf8))
    }
}

actor Feed {
    private let root = FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0]
    private let base = "https://celestrak.org/NORAD/elements/gp.php?"
    private let prefs = UserDefaults.standard
    private func local(_ key:String) -> URL { root.appendingPathComponent("orbit-"+key+".json") }
    private func read<T:Decodable>(_ kind:T.Type, _ url:URL?) -> [T]? {
        guard let url, let data = try? Data(contentsOf:url),
              let rows = try? JSONDecoder().decode([T].self,from:data), !rows.isEmpty else {return nil}
        return rows
    }
    func knownExtras() -> [Int:Orbit] {
        var known = [Int:Orbit]()
        if let terra = read(Orbit.self,Bundle.main.url(forResource:"seed",withExtension:"json"))?.first(where:{$0.id == 25994}) {
            known[25994] = terra
        }
        let files = (try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("orbit-cat-") && file.pathExtension == "json" {
            if let value = read(Orbit.self,file)?.first {known[value.id] = value}
        }
        return known
    }
    func cached<T:Decodable>(_ kind:T.Type, key:String) -> [T] {
        read(kind,local(key)) ?? read(kind,Bundle.main.url(forResource:key,withExtension:"json")) ?? []
    }
    func refresh<T:Decodable>(_ kind:T.Type, key:String, id:Int? = nil) async throws -> [T] {
        let radio = key == "links"
        let url = radio ? "https://db.satnogs.org/api/transmitters/" : base + (id.map {"CATNR=\($0)"} ?? "GROUP=active") + "&FORMAT=json"
        let now = Date().timeIntervalSince1970
        if now - prefs.double(forKey:"ok."+key) < (radio ? 86400 : 21600),
           let rows = read(kind,local(key)) { return rows }
        guard (radio || now > prefs.double(forKey:"gp.pause")),
              now - prefs.double(forKey:"try."+key) >= 900 else {throw URLError(.resourceUnavailable)}
        prefs.set(now,forKey:"try."+key)
        var request = URLRequest(url:URL(string:url)!,timeoutInterval:40)
        request.setValue("RosaOrbit/1.0 (iOS)",forHTTPHeaderField:"User-Agent")
        let (data, response) = try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            if !radio {prefs.set(now+900,forKey:"gp.pause")}
            throw URLError(.badServerResponse)
        }
        let rows = try JSONDecoder().decode([T].self,from:data)
        guard !rows.isEmpty else {throw URLError(.cannotParseResponse)}
        try data.write(to:local(key),options:.atomic)
        prefs.set(now,forKey:"ok."+key)
        return rows
    }
}

@MainActor final class Tracker: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published var catalog = [Orbit]()
    @Published var radios = [Int:[Channel]]()
    @Published var chosen: Orbit?
    @Published var site: Site?
    @Published var fix: Fix?
    @Published var forecast: Forecast?
    @Published var favorites = Set(UserDefaults.standard.array(forKey:"stars") as? [Int] ?? [25544,20580,27607,27424,39084,25994])
    @Published var notice = ""
    @Published var radioNote = ""
    @Published var locationNote = ""
    @Published var solutionNote = ""
    @Published var busy = false
    @Published var looking = false
    @Published var locating = false
    private let gps = CLLocationManager()
    private let feed = Feed()
    private let engine = Engine()
    private var generation = UUID()
    private var lastForecast = Date.distantPast
    private var extras = [Int:Orbit]()
    private var lastPoint = Date.distantPast
    var links: [Channel] { radios[chosen?.id ?? -1] ?? [] }

    override init() {
        super.init()
        gps.delegate = self
        gps.desiredAccuracy = kCLLocationAccuracyHundredMeters
        if let data = UserDefaults.standard.data(forKey:"manualSite"),
           let saved = try? JSONDecoder().decode(Site.self,from:data), saved.valid {
            site = saved
            locationNote = "Estación manual"
        }
    }
    func locate() {
        locating = true
        switch gps.authorizationStatus {
        case .notDetermined: gps.requestWhenInUseAuthorization()
        case .authorizedAlways,.authorizedWhenInUse: gps.requestLocation()
        default: locating = false; locationNote = "Activa Ubicación en Ajustes o introduce las coordenadas."
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if locating && manager.authorizationStatus != .notDetermined { locate() }
    }
    func locationManager(_ manager: CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard locating else { return }
        locating = false
        guard let p = locations.last, p.horizontalAccuracy >= 0, abs(p.timestamp.timeIntervalSinceNow) < 300 else {
            locationNote = "No hay posición reciente. Vuelve a intentar."
            return
        }
        setSite(Site(lat:p.coordinate.latitude,lon:p.coordinate.longitude,metres:p.verticalAccuracy >= 0 ? p.altitude : 0),manual:false)
        locationNote = "GPS ±\(Int(p.horizontalAccuracy)) m · \(p.timestamp.formatted(date:.omitted,time:.shortened))"
    }
    func locationManager(_ manager: CLLocationManager,didFailWithError error:Error) {
        locating = false
        locationNote = "GPS no disponible. Puedes usar coordenadas manuales."
    }
    func setSite(_ value:Site, manual:Bool = true) {
        guard value.valid else { return }
        locating = false
        site = value
        locationNote = manual ? "Estación manual" : "GPS"
        if manual {UserDefaults.standard.set(try? JSONEncoder().encode(value),forKey:"manualSite")}
        else {UserDefaults.standard.removeObject(forKey:"manualSite")}
        reset()
    }
    func select(_ orbit:Orbit) {
        chosen = orbit
        UserDefaults.standard.set(orbit.id,forKey:"satellite")
        reset()
    }
    func star(_ id:Int) {
        if favorites.contains(id) { favorites.remove(id) } else {favorites.insert(id)}
        UserDefaults.standard.set(Array(favorites),forKey:"stars")
    }
    private func reset() {
        generation = UUID()
        fix = nil; forecast = nil; solutionNote = ""
        lastForecast = .distantPast
        Task {await tick()}
    }
    func tick() async {
        guard let chosen,let site else { return }
        let key = generation, now = Date()
        let position = await engine.compute(Fix.self,orbit:chosen,site:site,at:now,forecast:false)
        guard key == generation, now >= lastPoint else {return}
        lastPoint = now
        fix = position
        solutionNote = position == nil ? "Órbita no válida para esta fecha." : ""
        if position != nil && now.timeIntervalSince(lastForecast) > 180 {
            lastForecast = now
            let future = await engine.compute(Forecast.self,orbit:chosen,site:site,at:now,forecast:true)
            if key == generation {forecast = future}
        }
    }
    private func install(_ list:[Orbit]) {
        var rows = Dictionary(list.map {($0.id,$0)},uniquingKeysWith:{a,b in a.EPOCH >= b.EPOCH ? a : b})
        for (id,sat) in extras where (rows[id]?.EPOCH ?? "") < sat.EPOCH {rows[id] = sat}
        catalog = rows.values.sorted {$0.name < $1.name}
        let id = chosen?.id ?? UserDefaults.standard.integer(forKey:"satellite")
        if let target = rows[id] ?? rows[25544] ?? catalog.first { select(target) }
    }
    func lookup(_ id:Int) async {
        guard !looking, (1...999999999).contains(id) else {return}
        looking = true
        defer {looking = false}
        do {
            let rows = try await feed.refresh(Orbit.self,key:"cat-\(id)",id:id)
            guard let sat = rows.first(where:{$0.id == id}) else {throw URLError(.badServerResponse)}
            extras[id] = sat
            catalog.removeAll {$0.id == id}
            catalog.insert(sat,at:0)
            select(sat)
            notice = ""
        } catch {notice = "NORAD \(id) sin datos disponibles o consulta limitada. Intenta más tarde."}
    }
    private func index(_ rows:[Channel]) {
        radios = Dictionary(grouping:rows,by:{$0.norad_cat_id ?? -1}).mapValues { items in
            items.sorted { ($0.priority,$0.description) < ($1.priority,$1.description) }
        }
    }
    func load() async {
        guard !busy else {return}
        busy = true
        defer {busy = false}
        if catalog.isEmpty {
            let seed = await feed.cached(Orbit.self,key:"seed")
            extras = await feed.knownExtras()
            install(seed)
            index(await feed.cached(Channel.self,key:"links"))
        }
        async let radio = feed.refresh(Channel.self,key:"links")
        do {
            let rows = try await feed.refresh(Orbit.self,key:"seed")
            install(rows)
            notice = ""
        } catch {notice = "CelesTrak no disponible. Se conservan las órbitas locales."}
        do {index(try await radio);radioNote = ""}
        catch {radioNote = "SatNOGS sin actualizar. Se usan datos locales."}
    }
}
