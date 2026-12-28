import SwiftUI
import AVFoundation
import Combine

struct Tone: Codable, Equatable {
    var name, track, hint: String
    var level: Double
    var artist, era: String?
    var routing: Routing
    var valid: Bool {
        !name.isEmpty && routing.valid && (0...100).contains(level)
    }
    var color: Color {
        let artistName=artist ?? name
        if artistName.hasPrefix("Cleaners") {return Color(red:0.43,green:0.88,blue:0.79)}
        if artistName.hasPrefix("My Bloody") {return Color(red:1,green:0.48,blue:0.68)}
        if name.hasPrefix("Eric Clapton · Dominos") {return Color(red:0.54,green:0.79,blue:1)}
        if artistName.hasPrefix("Wild West") {return Color(red:0.96,green:0.55,blue:0.31)}
        if artistName.hasPrefix("Badfinger") {return Color(red:0.46,green:0.87,blue:1)}
        if artistName.hasPrefix("Love") {return Color(red:0.98,green:0.86,blue:0.45)}
        if artistName.hasPrefix("Jimi") {return Color(red:0.76,green:0.66,blue:1)}
        return Color(red:1,green:0.69,blue:0.39)
    }
    static var empty:Tone {
        Tone(name:"New chain",track:"Custom",hint:"",level:50,routing:Routing())
    }
}

final class Rig: ObservableObject {
    let folder = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("OpenPedals/Presets")
    @Published var bank = [Tone]()
    @Published var tone = Tone.empty { didSet {apply()} }
    @Published var master = 12.0 { didSet { apply() } }
    @Published var bypass = false { didSet { apply() } }
    @Published var bufferFrames = 64
    @Published var live = false
    @Published var pending = false
    @Published var status = "Connect iRig USB  •  Select FX  •  Start with the Orange volume low"
    @Published var input = 0.0
    @Published var output = 0.0
    @Published var warning = ""
    @Published var pedalIndex=0
    @Published var selected = "My Bloody Valentine"
    var count = 0
    var lastAudio = Date()
    init() {
        do {
            let fm = FileManager.default
            let old = folder.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Twin/Presets")
            let migrate = !fm.fileExists(atPath:folder.path)
            try fm.createDirectory(at:folder,withIntermediateDirectories:true)
            if migrate, fm.fileExists(atPath:old.path) {
                for file in try fm.contentsOfDirectory(at:old,includingPropertiesForKeys:nil) where file.pathExtension.lowercased()=="json" {
                    try fm.copyItem(at:file,to:folder.appendingPathComponent(file.lastPathComponent))
                }
            }
            reload()
            choose(selected)
        } catch { warning = error.localizedDescription }
    }
    func reload() {
        let fm = FileManager.default
        let stock = Bundle.main.resourceURL!.appendingPathComponent("Presets")
        var next = [Tone](), bad = [String]()
        for dir in [stock,folder] {
            guard let urls = try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) else {bad.append(dir.path); continue}
            for url in urls.sorted(by:{$0.lastPathComponent > $1.lastPathComponent}) where url.pathExtension.lowercased() == "json" {
                if let data = try? Data(contentsOf:url), data.count < 32768,
                   let p = try? JSONDecoder().decode(Tone.self,from:data), p.valid,
                   !next.contains(where:{$0.name == p.name}) {
                    // Keep the saved source intact. Show it again if either sound changes.
                    if p.name == "My Bloody Valentine · 8768D",
                       next.contains(where:{$0.name == "My Bloody Valentine" && $0.routing == p.routing && $0.level == p.level}) {continue}
                    next.append(p)
                }
                else {bad.append(url.lastPathComponent)}
            }
        }
        let order = ["My Bloody Valentine","Badfinger","Love","Cleaners from Venus","Eric Clapton","Eric Clapton · Dominos","Wild West"]
        next.sort { (order.firstIndex(of:$0.name) ?? order.count) < (order.firstIndex(of:$1.name) ?? order.count) }
        if next != bank { bank = next }
        let note = bad.isEmpty ? "" : "Skipped invalid or duplicate presets • " + bad.joined(separator:", ")
        if note != warning { warning = note }
    }
    func choose(_ name:String) {
        guard let preset = bank.first(where:{$0.name == name}) else {return}
        let focus:Effect = preset.name.hasPrefix("Eric Clapton · Dominos") ? .boost : (preset.name == "Badfinger" ? .preamp : .chorus)
        pedalIndex=preset.routing.blocks.firstIndex(where:{$0.effect == focus || $0.effect == .spring}) ?? 0
        selected = name
        tone = preset
        bypass = false
    }
    func blank(){
        selected=""
        pedalIndex=0
        tone=Tone.empty
        bypass=false
    }
    func save() {
        var copy = tone
        copy.artist = nil
        copy.name = String(tone.name.prefix(50)) + " · " + String(UUID().uuidString.prefix(5))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
        do {
            try encoder.encode(copy).write(to:folder.appendingPathComponent(UUID().uuidString+".json"),options:.atomic)
            reload()
            choose(copy.name)
        } catch {
            let alert = NSAlert(error:error)
            alert.runModal()
        }
    }
    func apply() {
        let patch=tone.routing
        let pedals=patch.blocks.map(\.bridge)
        pedals.withUnsafeBufferPointer { buffer in
            openPedalsSet(Float(tone.level),Float(master),bypass ? 1 : 0,Float(patch.blend),
                    buffer.baseAddress,Int32(buffer.count))

        }
    }
    func stop(_ text:String = "Input off") {
        openPedalsStop()
        live = false
        input = 0
        output = 0
        status = text
    }
    func selectBuffer(_ size:Int) {
        guard !pending, size != bufferFrames, [0,32,64,128].contains(size) else {return}
        let previous=bufferFrames
        bufferFrames=size
        guard live else {return}
        // Core Audio negotiates the device size before starting the stream.
        // openPedalsStart stops the previous stream and restores its buffer first.
        if openPedalsStart(0,Int32(size)) != 0 {
            bufferFrames=previous
            if openPedalsStart(0,Int32(previous)) != 0 {
                stop("Could not restart iRig USB. Reconnect and start input again.")
                return
            }
        }
        lastAudio=Date()
        status="Restarting iRig USB…"
    }
    func toggle() {
        if live { stop(); return }
        pending = true
        AVCaptureDevice.requestAccess(for:.audio) { allowed in
            DispatchQueue.main.async {
                self.pending = false
                guard allowed else {self.status = "Allow OpenPedals in System Settings → Privacy & Security → Microphone";return}
                self.apply()
                let code = openPedalsStart(0, Int32(self.bufferFrames))
                let errors = ["","Connect iRig USB and retry","Set iRig USB to 48 kHz in Audio MIDI Setup","No guitar input","Can't start iRig USB. Close other audio apps and retry."]
                if code != 0 {self.status = errors[Int(code)];return}
                self.live = true
                self.lastAudio = Date()
                self.status = "Starting iRig USB…"
            }
        }
    }
    func tick() {
        count += 1
        if count % 40 == 0 { reload() }
        guard live else {return}
        if openPedalsFault() != 0 {stop("Input unavailable. Reconnect the iRig.");return}
        let frames = openPedalsFrames()
        if frames > 0 {
            lastAudio = Date()
            status = "iRig USB   /   \(openPedalsRate()) Hz   /   \(frames) frames"
            if bufferFrames != 0 && frames != bufferFrames {status += " (requested \(bufferFrames))"}
        } else if Date().timeIntervalSince(lastAudio)>2 {stop("No audio. Reconnect iRig USB and restart input.");return}
        input = max(input*0.78,Double(openPedalsPeak(0)))
        output = max(output*0.78,Double(openPedalsPeak(1)))
    }
}

struct Panel: View {
    @StateObject var rig = Rig()
    let clock = Timer.publish(every:0.05,on:.main,in:.common).autoconnect()
    func slider(_ title:String,_ value:Binding<Double>) -> some View {
        VStack {
            HStack { Text(title); Spacer(); Text(String(Int(value.wrappedValue))).monospacedDigit() }
            Slider(value:value,in:0...100,step:1).accessibilityLabel(title)
        }
    }
    func meter(_ label:String,_ peak:Double) -> some View {
        HStack {
            Text(label).font(.caption.monospaced())
            GeometryReader { proxy in
                ZStack(alignment:.leading){
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(peak>0.94 ? Color.red : .mint)
                        .frame(width:proxy.size.width*min(1,peak))
                }
            }.frame(height:5).accessibilityValue("\(Int(peak*100)) percent")
        }
    }
    var presets:some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators:true) {
                HStack(spacing:10) {
                    ForEach(rig.bank,id:\.name){ tone in
                        let active=rig.selected==tone.name
                        Button { if !active {rig.choose(tone.name)} } label:{
                            VStack(alignment:.leading,spacing:4) {
                                HStack(spacing:6){
                                    Circle().fill(tone.color).frame(width:7,height:7)
                                    Text(tone.artist ?? tone.name).font(.callout.weight(.semibold))
                                        .lineLimit(1).minimumScaleFactor(0.72)
                                    Spacer(minLength:0)
                                    if active {Image(systemName:"checkmark").font(.caption.bold())}
                                }
                                Text(tone.track).font(.system(size:13,weight:.bold))
                                    .lineLimit(2).minimumScaleFactor(0.85)
                            }.foregroundColor(active ? tone.color : Color(white:0.86))
                                .padding(.horizontal,12).frame(width:166,height:60)
                                .background(active ? tone.color.opacity(0.13) : Color.white.opacity(0.055))
                                .cornerRadius(10)
                                .overlay(RoundedRectangle(cornerRadius:10).stroke(active ? tone.color : .clear,lineWidth:1.5))
                        }.buttonStyle(.plain).help(tone.hint)
                    }
                }
                .padding(.horizontal,2)
                .padding(.vertical,3)
            }
            .frame(height:82,alignment:.top)
            .onChange(of:rig.selected) { name in
                if !name.isEmpty { withAnimation { proxy.scrollTo(name) } }
            }
        }
    }
    var bufferControl:some View {
        HStack(spacing:6){
            Text("Buffer").font(.callout)
            HStack(spacing:2){
                ForEach([32,64,128,0],id:\.self){ size in
                    let active = rig.bufferFrames == size
                    Button { rig.selectBuffer(size) } label:{
                        Text(size == 0 ? "Device" : String(size))
                            .font(.callout.weight(.medium).monospacedDigit())
                            .frame(width:size == 0 ? 54 : 35,height:24)
                            .foregroundColor(active ? .black : .white)
                            .background(active ? rig.tone.color : Color.clear)
                            .cornerRadius(5).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                     .accessibilityLabel(size == 0 ? "Device buffer" : "\(size) frames")
                     .accessibilityValue(active ? "Selected" : "")
                }
            }.padding(3).background(Color.white.opacity(0.09)).cornerRadius(7)
        }.fixedSize().disabled(rig.pending)
         .help("Smaller buffers reduce delay. Changing the buffer briefly restarts live input. Device keeps the interface setting.")
    }
    var header:some View {
        HStack(spacing:16){
            Text("OpenPedals").font(.system(size:23,weight:.black,design:.serif)).italic().lineLimit(1).minimumScaleFactor(0.8)
            VStack(spacing:4){ meter("IN",rig.input); meter("OUT",rig.output) }.frame(maxWidth:210)
            Spacer()
            bufferControl
            Toggle("Bypass",isOn:$rig.bypass).toggleStyle(LampSwitch(color:.orange))
            Menu {
                Button("New chain"){rig.blank()}
                Button("Open presets"){NSWorkspace.shared.open(rig.folder)}
            } label:{Text("Settings")}
            .fixedSize().help("New chain and preset folder")
            Button(rig.live ? "Stop input" : "Start input"){rig.toggle()}
                .buttonStyle(.borderedProminent).tint(rig.live ? .red : .indigo).disabled(rig.pending)
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            header
            presets
            ChainEditor(route:$rig.tone.routing,index:$rig.pedalIndex,bypass:rig.bypass,accent:rig.tone.color)
                .id(rig.selected)
            HStack(spacing:24){
                slider("Preset level",$rig.tone.level)
                slider("Master output",$rig.master)
                Button("Reset"){
                    if rig.selected.isEmpty {rig.blank()} else {rig.choose(rig.selected)}
                }
                Button("Save copy"){rig.save()}
            }.tint(rig.tone.color)
            HStack {
                Text(rig.status).font(.caption).foregroundColor(.secondary).lineLimit(2)
                Spacer()
                Text(rig.tone.hint).font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            if !rig.warning.isEmpty {Text(rig.warning).foregroundColor(.orange).lineLimit(2)}
        }
        .padding(20).frame(minWidth:940,idealWidth:1000,maxWidth:1480).preferredColorScheme(.dark)
        .onReceive(clock){_ in rig.tick()}
        .onDisappear {rig.stop()}
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            rig.stop()
        }
    }
}
@main struct OpenPedalsApp: App {
    var body: some Scene {
        Window("OpenPedals",id:"board"){Panel()}.windowResizability(.contentMinSize)
    }
}
