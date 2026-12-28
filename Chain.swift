import SwiftUI

// Raw values match Kind in Effects/Chain.hpp.
enum Effect: Int32, CaseIterable {
    case pickup=1, compression, wah, muff, rat, ds, heavy, face, screamer
    case preamp, combo, eq, tape, doubleTrack, plate, echo, boost, cabinet, chorus, acoustic, tremolo, spring, sparkle
    var info: (String,String,String,Double,Double) {
        switch self {
        case .pickup: return ("Pickup EQ","Bass cut","Brightness",50,50)
        case .compression: return ("Compressor","Sustain","Return speed",65,50)
        case .wah: return ("Auto-wah","Depth","Return speed",85,60)
        case .muff: return ("Muff fuzz","Sustain","Tone",76,47)
        case .rat: return ("RAT distortion","Distortion","Treble cut",38,48)
        case .ds: return ("DS-1 distortion","Distortion","Tone",60,48)
        case .heavy: return ("HM-2 distortion","Drive","Bass & mid boost",68,66)
        case .face: return ("Fuzz Face","Fuzz","Brightness",52,60)
        case .screamer: return ("Tube Screamer","Drive","Tone",54,52)
        case .preamp: return ("Tube preamp","Gain","Asymmetry",70,50)
        case .combo: return ("Small combo","Input gain","Presence",50,70)
        case .eq: return ("Mid EQ","Frequency","Cut / boost",56,79)
        case .tape: return ("Tape saturation","Drive","Brightness",50,60)
        case .doubleTrack: return ("Tape double","Mix","Drift speed",25,26)
        case .plate: return ("Plate reverb","Mix","Decay",30,60)
        case .echo: return ("Tape echo","Mix","Delay time",25,40)
        case .boost: return ("Boost","Gain","Treble",36,50)
        case .tremolo: return ("Tremolo","Depth","Speed",29,29)
        case .spring: return ("Spring reverb","Mix","Decay",52,68)
        case .sparkle: return ("String clarity","Bass cut","Ring",85,64)
        case .acoustic: return ("Acoustic","Body","Pick attack",62,64)
        case .chorus: return ("Chorus","Mix","Speed",48,32)
        case .cabinet: return ("Cabinet filter","Bass cut","Brightness",40,52)
        }
    }
    var title: String { info.0 }
    var short: String {
        switch self {
        case .doubleTrack: return "Double"
        case .compression: return "Comp"
        case .sparkle: return "Clarity"
        case .spring: return "Spring"
        case .plate: return "Plate"
        case .echo: return "Echo"
        case .tape: return "Tape"
        case .combo: return "Amp"
        case .rat: return "RAT"
        case .muff: return "Muff"
        case .ds: return "DS-1"
        case .heavy: return "HM-2"
        case .preamp: return "Preamp"
        case .pickup: return "Pickup"
        default: return title
        }
    }
}
extension Effect: Codable {
    init(from decoder:Decoder) throws {
        let data=try decoder.singleValueContainer()
        let key=try data.decode(String.self)
        guard let effect=Self.allCases.first(where: { String(describing:$0)==key }) else {
            throw DecodingError.dataCorruptedError(in:data,debugDescription:"Unknown effect")
        }
        self=effect
    }
    func encode(to encoder:Encoder) throws {
        var data=encoder.singleValueContainer()
        try data.encode(String(describing:self))
    }
}
struct Block: Codable, Equatable {
    var effect: Effect
    var path: Int
    var a,b: Double
    var level: Double = 50
    var enabled: Bool = true
    init(_ effect:Effect,_ path:Int){
        self.effect=effect
        self.path=path
        a=effect.info.3
        b=effect.info.4
    }
    var valid:Bool {
        (0...3).contains(path) && [a,b,level].allSatisfy{ (0...100).contains($0) }
    }
    var bridge:OpenPedalsPedal {
        OpenPedalsPedal(kind:effect.rawValue,path:Int32(path),a:Float(a),b:Float(b),
                  level:Float(level),on:enabled ? 1 : 0)
    }
}
struct Routing: Codable, Equatable {
    var blocks:[Block]=[]
    var blend:Double=0
    var valid:Bool {
        blocks.count<=16 && (0...100).contains(blend) && blocks.allSatisfy(\.valid)
        && blocks.map(\.path)==blocks.map(\.path).sorted()
    }
    var split:Bool { blocks.contains { $0.path==1 || $0.path==2 } }
    func label(_ path:Int)->String {
        if path==0 {return split ? "Before split" : "Pedals"}
        if path==3 {return "After mix"}
        let effects=blocks.filter{$0.path==path && $0.enabled}.map(\.effect)
        if effects.isEmpty {return "Direct"}
        if let dirt=effects.first(where:{[Effect.muff,.rat,.heavy,.ds,.screamer,.face].contains($0)}) {
            return dirt.short
        }
        if effects.allSatisfy({[Effect.compression,.doubleTrack,.pickup,.eq,.chorus].contains($0)}) {return "Clean"}
        return effects[0].short
    }
    mutating func flatten(){
        for i in blocks.indices {blocks[i].path=0}
        blend=0
    }
    mutating func splitFrom(_ i:Int){
        guard !split, blocks.indices.contains(i) else {return}
        for j in blocks.indices {blocks[j].path=j<i ? 0 : 1}
        blend=50
    }
    mutating func remove(_ i:Int){
        blocks.remove(at:i)
        if !split { flatten() }
    }
    @discardableResult mutating func insert(_ block:Block)->Int {
        if (block.path==2 && blend==0) || (block.path==1 && blend==100) {
            blend=50
        }
        let i=blocks.firstIndex(where:{$0.path>block.path}) ?? blocks.count
        blocks.insert(block,at:i)
        return i
    }
}

extension Effect {
    var sound: String {
        switch self {
        case .spring: return "Gives picked notes a metallic splash. Raise Decay to lengthen the trail."
        case .tremolo: return "Pulses the volume of ringing notes. Depth controls the size of each dip."
        case .sparkle: return "Bass cut tames booming low strings. Ring brings out the chime of the upper notes."
        case .acoustic: return "Body adds a woody resonance. Pick attack brings out the first instant of each note."
        case .pickup: return "Trims bass and shapes the sparkle before the next pedal."
        case .compression: return "Keeps fading notes audible. Raise return speed for a quicker recovery after each pick."
        case .wah: return "Harder picking opens the filter. Depth sets how pronounced the vowel sound is."
        case .muff: return "A dense, sustained fuzz. Raise Tone to bring out the rasp above the bass."
        case .rat: return "Adds a gritty edge. Raise Treble cut to soften the high end."
        case .ds: return "Clips the attack for a sharp crunch. Higher Tone makes chords bite."
        case .heavy: return "Adds a grinding growl. The second control brings up bass and nasal mids together."
        case .face: return "A rough, touch-sensitive fuzz. Roll back your guitar volume to clean it up."
        case .screamer: return "Tightens the bass and pushes the mids so lead notes stand out."
        case .preamp: return "Adds breakup before the amp. More asymmetry changes the balance of harmonics."
        case .combo: return "Compresses loud attacks and adds the crunch of a small amp."
        case .eq: return "Choose a frequency, then cut it below 50 or boost it above 50."
        case .tape: return "Rounds off sharp peaks. Raise Drive to thicken the sound."
        case .doubleTrack: return "Blends a slightly late, drifting copy of each note with your playing."
        case .plate: return "Adds a smooth tail behind the notes. Decay sets how long it hangs."
        case .echo: return "Repeats each note more quietly. Short times give a slapback sound."
        case .boost: return "Raises the signal going into the next pedal. More gain can push it into distortion."
        case .cabinet: return "Softens high fizz and trims deep bass like a guitar speaker."
        case .chorus: return "Mixes in a gently shifting copy of the guitar. Raise Speed for a faster shimmer."
        }
    }
    var paint:Color {
        switch self {
        case .boost,.compression,.pickup,.eq: return Color(red:0.60,green:0.84,blue:0.75)
        case .tremolo,.wah,.chorus,.doubleTrack: return Color(red:0.52,green:0.76,blue:0.97)
        case .muff,.face,.ds,.heavy,.screamer,.rat: return Color(red:1,green:0.56,blue:0.48)
        case .spring,.echo,.plate: return Color(red:0.76,green:0.68,blue:0.96)
        default: return Color(red:0.97,green:0.76,blue:0.48)
        }
    }
    func display(_ value:Double,control:Int)->String {
        if self == .eq && control==0 {return "\(Int(730+20*value)) Hz"}
        if self == .tremolo && control==1 {return String(format:"%.1f Hz",1.5+0.075*value)}
        if self == .echo && control==1 {return "\(Int(55+5*value)) ms"}
        return String(Int(value))
    }
}

// The lines and the hit targets use the same coordinates. The split is
// after path 0, the mix is before path 3, exactly as in Rack.tick.
struct Wiring {
    let route: Routing
    let width: CGFloat
    let center:CGFloat=99, rise:CGFloat=49, port:CGFloat=37
    let pitch:CGFloat, fork:CGFloat, join:CGFloat, count:[Int]
    var boxWidth: CGFloat {min(80,pitch*0.82)}
    init(_ r:Routing,width w:CGFloat){
        route=r
        width=w
        let counts=(0...3).map{ path in r.blocks.filter{$0.path==path}.count }
        count=counts
        let parallel=max(counts[1],counts[2])
        let total=CGFloat(counts[0]+counts[3]+parallel)
        let gap:CGFloat=r.split ? 166 : 0
        let step=(w-158-gap)/max(1,total)
        pitch=step
        fork=79+step*CGFloat(counts[0])+28
        join=w-79-step*CGFloat(counts[3])-28
    }
    func point(_ i:Int)->CGPoint {
        let path=route.blocks[i].path
        let j=CGFloat(i-count.prefix(path).reduce(0,+))+0.5
        if !route.split {return CGPoint(x:79+(CGFloat(i)+0.5)*pitch,y:center)}
        if path==0 {return CGPoint(x:79+j*pitch,y:center)}
        if path==3 {return CGPoint(x:width-79-(CGFloat(count[3])-j)*pitch,y:center)}
        let interval=(join-fork-110)/CGFloat(max(count[path],1))
        return CGPoint(x:fork+32+j*interval,y:center+(path==1 ? -rise : rise))
    }
    func cable(_ path:Int)->Path {
        var line=Path()
        if path==0 {
            line.move(to:CGPoint(x:port,y:center))
            if route.split {
                line.addLine(to:CGPoint(x:fork,y:center))
                line.move(to:CGPoint(x:join,y:center))
            }
            line.addLine(to:CGPoint(x:width-port,y:center))
        } else {
            let y=center+(path==1 ? -rise : rise)
            line.move(to:CGPoint(x:fork,y:center))
            line.addCurve(to:CGPoint(x:fork+29,y:y),control1:CGPoint(x:fork+14,y:center),control2:CGPoint(x:fork+7,y:y))
            line.addLine(to:CGPoint(x:join-29,y:y))
            line.addCurve(to:CGPoint(x:join,y:center),control1:CGPoint(x:join-7,y:y),control2:CGPoint(x:join-14,y:center))
        }
        return line
    }
}

struct LampSwitch: ToggleStyle {
    let color:Color
    func makeBody(configuration: Configuration) -> some View {
        Button {configuration.isOn.toggle()} label:{
            HStack(spacing:6){
                configuration.label
                Capsule().fill(configuration.isOn ? color : Color(white:0.34))
                    .frame(width:32,height:18)
                    .overlay(Circle().fill(configuration.isOn ? Color(white:0.13) : .white)
                        .frame(width:14,height:14).offset(x:configuration.isOn ? 7 : -7))
            }
        }.buttonStyle(.plain).accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

struct PedalTile:View {
    let block:Block
    let active:Bool
    let width:CGFloat
    private var paint:Color {block.enabled ? block.effect.paint : Color(white:0.46)}
    func dial(_ amount:Double)->some View {
        Circle().fill(Color(white:0.13))
            .overlay(Rectangle().fill(.white).frame(width:1.5,height:4).offset(y:-3)
                .rotationEffect(.degrees(-135+amount*2.7)))
            .frame(width:12,height:12)
    }
    var body:some View {
        VStack(spacing:7) {
            HStack(spacing:6){dial(block.a);dial(block.b)}
            Text(block.effect.short).font(.system(size:12,weight:.bold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal,2)
            HStack(spacing:5) {
                if block.enabled {
                    Circle().fill(Color(white:0.93)).frame(width:11,height:11)
                        .overlay(Circle().stroke(Color.black.opacity(0.35),lineWidth:2))
                } else {
                    Text("OFF").font(.system(size:9,weight:.heavy,design:.monospaced))
                }
            }.frame(height:12)
        }
        .foregroundColor(Color(white:0.09))
        .frame(width:width,height:68)
        .background(RoundedRectangle(cornerRadius:8).fill(paint.gradient))
        .overlay(RoundedRectangle(cornerRadius:8).stroke(.white.opacity(0.24)))
        .shadow(color:.black.opacity(0.45),radius:2,y:3)
        .overlay(RoundedRectangle(cornerRadius:11).inset(by:-3).stroke(active ? .white : .clear,lineWidth:2))
    }
}

struct SignalDiagram: View {
    let route:Routing
    @Binding var index:Int
    let bypass:Bool
    let top=Color(red:0.47,green:0.85,blue:0.83)
    let bottom=Color(red:1,green:0.62,blue:0.5)
    func port(_ title:String,_ icon:String)->some View {
        VStack(spacing:4){
            Image(systemName:icon).font(.system(size:17))
            Text(title).font(.caption.bold())
        }.frame(width:54,height:54).background(Color(white:0.16)).cornerRadius(12)
    }
    func junction(_ text:String)->some View {
        Text(text).font(.system(size:11,weight:.bold))
            .frame(width:46,height:24).background(Color(white:0.23))
            .clipShape(Capsule()).overlay(Capsule().stroke(.white.opacity(0.28)))
    }
    func branch(_ path:Int,_ w:Wiring)->some View {
        let percent=path==1 ? 100-Int(route.blend) : Int(route.blend)
        let color=path==1 ? top : bottom
        let y=w.center+(path==1 ? -w.rise : w.rise)
        return Group {
            w.cable(path).stroke(color.opacity(percent==0 ? 0.25 : 0.9),lineWidth:2)
            Text("\(percent)%").font(.caption.bold().monospacedDigit())
                .foregroundColor(color).frame(width:42,height:22)
                .background(Color(white:0.085)).cornerRadius(5)
                .position(x:w.join-53,y:y)
            if w.count[path]==0 {
                Text("Direct").font(.caption).padding(5).background(Color(white:0.085))
                    .position(x:(w.fork+w.join)/2-22,y:y)
            }
        }
    }
    var body:some View {
        GeometryReader { proxy in
            let w=Wiring(route,width:proxy.size.width)
            ZStack(alignment:.topLeading) {
                w.cable(0).stroke(Color(white:0.48),lineWidth:2)
                if route.split {
                    branch(1,w)
                    branch(2,w)
                    junction("Split").position(x:w.fork,y:w.center)
                        .help("Both rows receive the same signal at this point.")
                    junction("Mix").position(x:w.join,y:w.center)
                        .help("The percentages set how much of each row goes to the remaining pedals.")
                }
                port("Guitar","guitars").position(x:w.port,y:w.center)
                port("Amp","hifispeaker").position(x:w.width-w.port,y:w.center)
                ForEach(Array(route.blocks.enumerated()),id:\.offset){ i,block in
                    Button {index=i} label:{
                        PedalTile(block:block,active:i==index,width:w.boxWidth)
                    }.buttonStyle(.plain).position(w.point(i))
                        .help(block.effect.title + " · " + block.effect.sound)
                        .accessibilityLabel(block.effect.title)
                        .accessibilityValue(block.enabled ? "On" : "Off")
                }
                if route.blocks.isEmpty {
                    Text("Add a pedal to get started").padding(8).background(Color(white:0.085))
                        .position(x:w.width/2,y:w.center)
                }
            }.opacity(bypass ? 0.36 : 1)
        }.frame(height:198)
    }
}

struct ChainEditor:View {
    @Binding var route:Routing
    @Binding var index:Int
    let bypass:Bool
    let accent:Color
    private let paths=["Before split","Top row","Bottom row","After mix"]
    var selected:Int { min(max(index,0),max(0,route.blocks.count-1)) }
    func knob(_ name:String,_ field:WritableKeyPath<Block,Double>,_ number:Int) -> some View {
        let value=Binding<Double>(get:{
            guard route.blocks.indices.contains(selected) else{return 0}
            return route.blocks[selected][keyPath:field]
        },set:{ v in
            if route.blocks.indices.contains(selected){ route.blocks[selected][keyPath:field]=v }
        })
        let effect=route.blocks[selected].effect
        return VStack(spacing:3){
            HStack {
                Text(name)
                Spacer()
                Text(effect.display(value.wrappedValue,control:number)).monospacedDigit().foregroundColor(effect.paint)
            }
            Slider(value:value,in:0...100,step:1).accessibilityLabel(name)
        }
    }
    func relocate(_ i:Int,_ path:Int) {
        var copy=route
        var block=copy.blocks.remove(at:i)
        block.path=path
        let destination=copy.insert(block)
        if !copy.split {copy.flatten()}
        route=copy
        index=destination
    }
    func move(_ i:Int,_ by:Int) {
        guard route.blocks.indices.contains(i+by),route.blocks[i].path==route.blocks[i+by].path else{return}
        route.blocks.swapAt(i,i+by)
        index=i+by
    }
    @ViewBuilder func choices(path:Int,replace:Bool)->some View {
        ForEach(Effect.allCases,id:\.rawValue){ fx in
            Button(fx.title){
                if replace && route.blocks.indices.contains(selected) {
                    route.blocks[selected]=Block(fx,path)
                } else if route.blocks.count<16 {
                    index=route.insert(Block(fx,path))
                }
            }
        }
    }
    var splitHint:String {
        let source=route.blocks.last(where:{$0.path==0})?.effect.short ?? "Guitar"
        let destination=route.blocks.first(where:{$0.path==3})?.effect.short ?? "the amp"
        return "\(source) feeds both rows at Split. Mix combines them before \(destination)."
    }
    var toolbar:some View {
        HStack(spacing:12){
            Text("Signal path").font(.headline)
            if bypass {
                Text("Guitar straight to amp").foregroundColor(.orange)
            } else if route.split {
                Text(splitHint)
                    .font(.callout).foregroundColor(.secondary)
            } else {
                Text("Each pedal feeds the next, left to right.").font(.callout).foregroundColor(.secondary)
            }
            Spacer()
            Menu {
                if route.split {
                    ForEach(0..<4,id:\.self){ path in
                        Menu(paths[path]){choices(path:path,replace:false)}
                    }
                } else { choices(path:0,replace:false) }
            } label:{Label("Add pedal",systemImage:"plus")}
            .fixedSize().disabled(route.blocks.count>=16)
        }
    }
    func editMenu(_ i:Int,_ item:Block)->some View {
        Menu("Edit pedal"){
            Menu("Replace with"){choices(path:item.path,replace:true)}
            Button("Move earlier"){move(i,-1)}.disabled(route.blocks.prefix(i).last?.path != item.path)
            Button("Move later"){move(i,1)}.disabled(route.blocks.dropFirst(i+1).first?.path != item.path)
            if route.split {
                Menu("Move to"){
                    ForEach(0..<4,id:\.self){ path in
                        Button(paths[path]){relocate(i,path)}.disabled(path==item.path)
                    }
                }
                Button("Make one chain, top row first"){route.flatten()}
            } else {
                Button("Split before this pedal"){route.splitFrom(i)}
            }
            Divider()
            Button("Remove pedal"){route.remove(i);index=max(0,i-1)}
        }.fixedSize()
    }
    var blend:some View {
        HStack(spacing:12){
            Text("Top · " + route.label(1)).foregroundColor(Color(red:0.47,green:0.85,blue:0.83))
            Slider(value:$route.blend,in:0...100,step:1).frame(width:230)
                .accessibilityLabel("Bottom row percentage")
                .help("Left plays only the top row. Right plays only the bottom row.")
            Text("Bottom · " + route.label(2)).foregroundColor(Color(red:1,green:0.62,blue:0.5))
        }.font(.callout.weight(.semibold))
    }
    @ViewBuilder var inspector:some View {
        if !route.blocks.isEmpty {
            let i=selected
            let item=route.blocks[i]
            VStack(alignment:.leading,spacing:10){
                HStack(spacing:12){
                    Text(item.effect.title).font(.headline).foregroundColor(item.effect.paint)
                    Toggle("Enabled",isOn:Binding(get:{
                        route.blocks.indices.contains(i) && route.blocks[i].enabled
                    },set:{ value in
                        if route.blocks.indices.contains(i){route.blocks[i].enabled=value}
                    })).toggleStyle(LampSwitch(color:item.effect.paint)).controlSize(.small)
                    Text(item.effect.sound).font(.callout).foregroundColor(.secondary).lineLimit(2)
                    Spacer()
                    editMenu(i,item)
                }
                HStack(spacing:28){
                    knob(item.effect.info.1,\.a,0)
                    knob(item.effect.info.2,\.b,1)
                    knob("Pedal level",\.level,2)
                }
            }.tint(item.effect.paint)
        } else {
            Text("Pick an effect from Add pedal to see its controls here.").foregroundColor(.secondary)
        }
    }
    var body:some View {
        VStack(spacing:10){
            toolbar
            VStack(spacing:0){
                SignalDiagram(route:route,index:$index,bypass:bypass)
                Group {
                    if bypass {
                        Text("Bypass is on. You hear the guitar without effects.").font(.callout).foregroundColor(.orange)
                    } else if route.split {blend}
                    else {Text("Select a pedal, then switch it off to hear what it adds.").font(.callout).foregroundColor(.secondary)}
                }.frame(height:27).padding(.bottom,9)
            }.padding(.horizontal,8).background(Color(white:0.085)).cornerRadius(12)
            inspector.frame(maxWidth:.infinity,minHeight:87,alignment:.leading)
                .padding(.horizontal,16).padding(.vertical,10)
                .background(Color.white.opacity(0.05)).cornerRadius(12)
        }.tint(accent)
    }
}
