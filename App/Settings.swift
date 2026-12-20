import SwiftUI

struct Catalog: View {
    @ObservedObject var t:Tracker
    @State private var query = ""
    @State private var filter = 0
    @Environment(\.dismiss) private var dismiss
    var results: [Orbit] {
        let q = query.trimmingCharacters(in:.whitespacesAndNewlines)
        let filtered = t.catalog.filter { item in
            switch filter {
            case 1: guard t.favorites.contains(item.id) else {return false}
            case 2: guard t.radios[item.id]?.contains(where:{$0.live}) == true else {return false}
            case 3: guard credits[item.id] != nil else {return false}
            default: break
            }
            return q.isEmpty || item.name.localizedCaseInsensitiveContains(q) || item.OBJECT_NAME.localizedCaseInsensitiveContains(q) || String(item.id).contains(q)
        }
        let first = filtered.filter {t.favorites.contains($0.id)}
        return first + filtered.filter {!t.favorites.contains($0.id)}
    }
    var body: some View {
        NavigationStack {
            let items = results
            List {
                Picker("Tipo",selection:$filter) {
                    Text("Todos").tag(0);Text("Favoritos").tag(1);Text("Radio").tag(2);Text("3D").tag(3)
                }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                if let n = Int(query), (1...999999999).contains(n) {
                    Button(t.looking ? "Consultando…" : "Consultar NORAD \(String(n)) en CelesTrak") {
                        Task {
                            await t.lookup(n)
                            if t.chosen?.id == n && t.notice.isEmpty {dismiss()}
                        }
                    }.disabled(t.looking)
                }
                if !t.notice.isEmpty { Text(t.notice).foregroundStyle(.orange).font(.caption) }
                Section("\(items.count) objetos") {
                    ForEach(items) { o in
                        HStack {
                            Button {t.select(o);dismiss()} label:{
                                VStack(alignment:.leading,spacing:4) {
                                    Text(o.name).bold().foregroundStyle(.white)
                                    HStack {
                                        Text("NORAD "+String(o.id)).font(.caption.monospaced())
                                        if t.radios[o.id] != nil {Image(systemName:"waveform")}
                                        if credits[o.id] != nil {Image(systemName:"cube")}
                                    }.font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button {t.star(o.id)} label:{Image(systemName:t.favorites.contains(o.id) ? "star.fill":"star")}.buttonStyle(.borderless).accessibilityLabel("Favorito")
                        }
                    }
                }
                if items.isEmpty {Text("Busca por nombre o consulta el número NORAD completo.")}
            }.navigationTitle("Satélites").navigationBarTitleDisplayMode(.inline)
                .searchable(text:$query,prompt:"Nombre o número NORAD")
                .toolbar {Button("Cerrar"){dismiss()}}
        }
    }
}
struct Station: View {
    @ObservedObject var t:Tracker
    @Environment(\.dismiss) private var dismiss
    @State private var lat = ""
    @State private var lon = ""
    @State private var alt = "0"
    var position: Site? {
        func number(_ value:String) -> Double? {Double(value.replacingOccurrences(of:",",with:".").trimmingCharacters(in:.whitespaces))}
        guard let a = number(lat),let b = number(lon),let h = number(alt) else {return nil}
        let p = Site(lat:a,lon:b,metres:h)
        return p.valid ? p : nil
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Posición de observación") {
                    if let p = t.site {Text(String(format:"%.5f°, %.5f°  ·  %.0f m",p.lat,p.lon,p.metres)).monospacedDigit()}
                    Button("Actualizar desde GPS"){t.locate()}.disabled(t.locating)
                    Text(t.locationNote).font(.caption)
                }
                Section {
                    TextField("Latitud (−90 a 90)",text:$lat)
                    TextField("Longitud (−180 a 180)",text:$lon)
                    TextField("Altitud en metros",text:$alt)
                    Button("Guardar estación manual") {
                        if let position {t.setSite(position);dismiss()}
                    }.disabled(position == nil)
                } header:{Text("Estación manual")} footer:{Text("Usa grados decimales y signo negativo al oeste o al sur. El apuntador requiere que estés en la estación seleccionada.")}
                .keyboardType(.numbersAndPunctuation)
                Section("Datos") {
                    Button(t.busy ? "Actualizando…" : "Actualizar catálogos") {Task {await t.load()}}.disabled(t.busy)
                    Text("Los cálculos se hacen en el teléfono. Las consultas de órbitas y frecuencias no envían coordenadas. El mapa usa Apple Maps. La cámara no guarda imágenes.").font(.footnote)
                    Link("Política de privacidad",destination:URL(string:"https://github.com/donttellmeimcute/rosa-orbit/blob/main/PRIVACY.md")!)
                    Link("Soporte",destination:URL(string:"https://github.com/donttellmeimcute/rosa-orbit/blob/main/SUPPORT.md")!)
                    Link("CelesTrak · elementos GP",destination:URL(string:"https://celestrak.org/NORAD/elements/")!)
                    Link("SatNOGS DB · colaboradores",destination:URL(string:"https://db.satnogs.org/about/")!)
                    Link("Frecuencias · CC BY-SA 4.0",destination:URL(string:"https://creativecommons.org/licenses/by-sa/4.0/")!)
                    Link("Modelos NASA y créditos",destination:URL(string:"https://github.com/donttellmeimcute/rosa-orbit")!)
                    DisclosureGroup("satellite.js · MIT") {
                        if let url = Bundle.main.url(forResource:"SatelliteLicense",withExtension:"txt"),
                           let text = try? String(contentsOf:url,encoding:.utf8) {Text(text).font(.caption)}
                    }
                }
            }.navigationTitle("Mi estación").navigationBarTitleDisplayMode(.inline)
                .toolbar {Button("Cerrar"){dismiss()}}
                .onAppear {if let p = t.site {lat = String(p.lat);lon = String(p.lon);alt = String(p.metres)}}
        }
    }
}
