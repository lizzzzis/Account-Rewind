import SwiftUI

@available(iOS 17, *)
struct RBRoot: View {
    @StateObject private var s = RBStore()
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.colorScheme) var colors
    var movie = false
    var cancelLabel = "Cancel"
    var initial = RBIncident.normal
    var ink:Color {colors == .dark ? .white : .black}
    var accent: Color { colors == .dark ? Color(red:0.23,green:0.69,blue:1) : Color(red:0,green:0.48,blue:1) }
    var body: some View {
        ZStack {
            Color(uiColor:.systemGroupedBackground).ignoresSafeArea()
            // Keep the native tab controller mounted for the entire review. Recreating it
            // during a transition initially renders a blank view on iOS 27.
            inbox
                .allowsHitTesting(s.page == .inbox && (!s.showingIncident || s.showsReview))
                .accessibilityHidden(s.page != .inbox)
                .overlay {
                    Color.black.opacity(s.page == .inbox ? 0 : 0.22).ignoresSafeArea().allowsHitTesting(false)
                }
            if s.page != .inbox {
                ZStack {
                    Color(uiColor:.systemGroupedBackground).ignoresSafeArea()
                    if s.page == .timeline || s.reviewSource != nil {
                        timeline.allowsHitTesting(s.page == .timeline)
                            .accessibilityHidden(s.page != .timeline)
                            .transition(.opacity)
                    }
                    if s.page == .done {
                        resultPage.allowsHitTesting(s.reviewSource == nil)
                            .accessibilityHidden(s.reviewSource != nil)
                            .transition(.opacity).zIndex(2)
                    }
                }
                .transition(reduced ? .opacity : .move(edge:.trailing))
                .zIndex(1)
            }
        }
        .tint(accent)
        .allowsHitTesting(!movie)
        .onChange(of:reduced,initial:true){_,v in s.reduced = v || ProcessInfo.processInfo.arguments.contains("-rbReduceMotion")}
        .sheet(item:$s.sheet,onDismiss:{ s.sheetDidDismiss() }) { sheet in
            Group {
                switch sheet {
                case .login: login
                case .confirm: confirm
                case .scenarios: scenarios
                case .info: info
                case .sent: sentActivity
                case .profileDetails: profileReport
                }
            }.tint(accent)
            .presentationDragIndicator(sheet == .confirm ? .hidden : .visible)
            .interactiveDismissDisabled(sheet == .confirm)
            .presentationBackground(colors == .dark ? Color(white:0.15) : Color(uiColor:(sheet == .confirm || sheet == .profileDetails) ? .systemBackground : .systemGroupedBackground))
        }
        .alert("Account Rewind",isPresented:Binding(get:{s.failure != nil},set:{ if !$0 { s.failure = nil } })) {
            Button("OK") { s.failure = nil }
        } message:{Text(s.failure?.rawValue ?? "")}
        .task {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-chats") { return }
            let inspection = ["-profile-details","-preview","-notice","-ended","-chosen","-info","-sent","-review","-confirmation"]
            if !args.contains(where:inspection.contains) {
                await s.begin(movie,mode:initial)
                return
            }
            if args.contains("-notice") || args.contains("-ended") {
                s.reset(.normal,staged:true)
                s.showLogin()
                for step in RBInboxEvent.opening {s.stageEvent(step.event)}
                if args.contains("-ended") {
                    try? await Task.sleep(for:.milliseconds(500))
                    s.answer(false)
                }
                return
            }
            s.reset(.normal)
            s.answer(false)
            s.inspect()
            if args.contains("-review") || args.contains("-chosen") {
                s.toggle(.chats)
                s.toggleMessages()
            }
            try? await Task.sleep(for:.milliseconds(420))
            if args.contains("-info") { s.sheet = .info }
            if args.contains("-sent") { s.sheet = .sent }
            if args.contains("-profile-details") { s.sheet = .profileDetails }
            if args.contains("-review") || args.contains("-confirmation") { s.propose() }
        }
        .task {
            if #available(iOS 18, *), !reduced, let library = RBWaveFX.library {
                do {
                    try await RBWaveFX.prepare(library)
                } catch {
                    if !Task.isCancelled { s.canShowWave = false }
                }
            }
        }
    }
    func control(_ glyph:String,_ name:String,_ task:@escaping ()->Void)->some View {
        Button(action:task) {Image(systemName:glyph).font(.system(size:18,weight:.medium)).frame(width:44,height:44).rbGlass(Circle(),interactive:true)}
            .buttonStyle(RBPlainPress()).foregroundStyle(ink).accessibilityLabel(name)
    }
    func main(_ title:String,_ id:String,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            RBChangingLabel(value:title).lineLimit(1).minimumScaleFactor(0.82)
                .font(.body.weight(.semibold)).foregroundStyle(.white).frame(maxWidth:.infinity,minHeight:38)
        }.rbPrimary().tint(Color.rbBlue).accessibilityLabel(title).rbTouch(s.marked == id,x:0.84)
            .accessibilityIdentifier(id)
    }
    func titleBar(_ heading:String,_ back:Bool)->some View {
        ZStack {
            Text(heading).font(.headline)
            HStack {
                if back {
                    control("chevron.left","Back"){withAnimation(s.motion){s.page = .inbox}}
                } else {
                    control("ellipsis","Demo scenarios"){s.sheet = .scenarios}
                }
                Spacer()
                if back {
                    control("info","About Account Rewind"){s.openInfo()}
                        .accessibilityIdentifier("about")
                }
                else {Button {s.sheet = .scenarios} label:{ RBFace(name:s.account.profile.photo,diameter:41) }.accessibilityLabel("Demo scenarios")}
            }
        }.padding(.horizontal,16).padding(.bottom,5).padding(.top,2)
    }
    var inbox: some View { RBInbox(s:s) }
    // Use the system sheet's safe area once. Only the body scrolls.
    // A secondary action has 14 pt underneath its ink inside the 44 pt
    // target. Reserve that same whitespace under a single filled button.
    func actionSheet<Content: View, Footer: View>(
        height:CGFloat, secondary:Bool = false, @ViewBuilder content:()->Content, @ViewBuilder footer:()->Footer
    ) -> some View {
        VStack(spacing:0) {
            ScrollView {
                content().frame(maxWidth:.infinity).padding(.top,24).padding(.bottom,4)
            }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            VStack(spacing:4) { footer() }
                .padding(.top,12).padding(.bottom,secondary ? 0 : 14)
        }.padding(.horizontal,18)
            .presentationDetents([.height(height),.large])
    }
    var login:some View {
        actionSheet(height:444,secondary:true) {
            VStack(spacing:12) {
                RBOrbit(glyph:s.checked ? "checkmark.shield.fill" : "desktopcomputer",color:s.checked ? .green : .rbBlue,size:120)
                RBChangingLabel(value:s.checked ? "Session Ended" : "New Login").font(.title2.bold())
                Text(s.checked ? "This device was signed out\nYou can now review what changed" : "A new device signed in to your Telegram account\nWas this you?")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false, vertical:true)
                    .frame(maxWidth:.infinity).padding(.horizontal,6)
                    .contentTransition(.opacity)
                HStack(spacing:12){
                    RWAsset.square("pc",30)
                    VStack(alignment:.leading,spacing:3){
                        Text("Windows").font(.body.weight(.semibold))
                        Text("Telegram Desktop · Berlin").foregroundStyle(.secondary).font(.subheadline)
                    }
                    Spacer()
                    Text("9:41 AM").font(.caption).foregroundStyle(.secondary)
                }.padding(14).background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:20))
            }
        } footer:{
            main(s.checked ? "Review Account Changes" : "No, It Wasn’t Me",s.checked ? "inspect" : "end") {
                if s.checked { s.inspect() } else { s.answer(false) }
            }
            Button {
                if s.checked { s.sheet = nil } else { s.answer(true) }
            } label:{
                RBChangingLabel(value:s.checked ? "Later" : "Yes, It Was Me")
                    .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
            }.accessibilityIdentifier(s.checked ? "later" : "yes")
        }
    }
    private var pc: Color { accent }
    private var mint: Color { colors == .dark ? Color(red:0.32,green:0.9,blue:0.63) : Color(red:0.015,green:0.55,blue:0.32) }
    private var rose: Color { colors == .dark ? Color(red:1,green:0.42,blue:0.45) : Color(red:0.88,green:0.19,blue:0.22) }
    private var secondaryInk: Color { Color(uiColor:.secondaryLabel) }
    private var old: RBProfile {s.comparison.profile}
    private var restored: RBProfile {s.visible}
    private var profileFields: Set<RBItem> { Set(s.changes).intersection([.identity,.bio,.number]) }
    private func visibility(_ state: RBProfile, compact:Bool=true)->some View {
        let on=state.numberVisible
        let color: Color = compact ? (on ? rose : mint) : .white
        return HStack(spacing:4) {
            Image(systemName:on ? "eye.fill" : "eye.slash.fill")
                .font(.system(size:12.0,weight:.medium))
                .symbolRenderingMode(.monochrome).frame(width:17,height:17)
                .foregroundStyle(color).accessibilityHidden(true)
            Text(on ? "Public number" : "Hidden number")
                .font(.system(size:12.5,weight:.medium))
        }.foregroundStyle(color)
        .padding(.leading,8).padding(.trailing,10).frame(height:27)
        .background(color.opacity(compact ? 0.095 : 0.19),in:Capsule()).fixedSize()
    }
    private func check(_ active:Bool, color:Color) -> some View {
        ZStack {
            if active {
                Circle().fill(color)
                Path { p in
                    p.move(to:CGPoint(x:5.7,y:11.2))
                    p.addLine(to:CGPoint(x:9.6,y:15.0))
                    p.addLine(to:CGPoint(x:16.5,y:7.3))
                }.stroke(.white,style:StrokeStyle(lineWidth:2,lineCap:.round,lineJoin:.round))
            } else {
                Circle().strokeBorder(Color(uiColor:.tertiaryLabel),lineWidth:1.55)
            }
        }.frame(width:22,height:22)
    }
    private var profileOn:Bool {profileFields.isSubset(of:s.selected)}
    private func flipProfile() {
        if profileOn {s.selected.subtract(profileFields)}
        else {s.selected.formUnion(profileFields)}
    }
    private func primaryButton(_ title:String) -> some View {
        main(title,"choose"){ s.propose() }.disabled(s.selected.isEmpty && !s.removeSent)
            .padding(.horizontal,16).padding(.top,13).padding(.bottom,8)
    }
    // The light archive icon has a solid lid and an open handle, with no arrow.
    private struct RewindArchive: View {
        var body: some View {
            ZStack {
                LinearGradient(colors: [Color(red:0.51,green:0.50,blue:0.995),Color(red:0.37,green:0.36,blue:0.91)],startPoint:.top,endPoint:.bottom)
                Image(uiImage:RWAsset.get("texture")).resizable().blendMode(.overlay)
                Path { p in
                    p.addRoundedRect(in:CGRect(x:6.95,y:7.55,width:16.1,height:3.75),cornerSize:CGSize(width:1.55,height:1.55))
                    p.move(to:CGPoint(x:7.65,y:12.15))
                    p.addLine(to:CGPoint(x:22.35,y:12.15))
                    p.addLine(to:CGPoint(x:22.35,y:20.10))
                    p.addQuadCurve(to:CGPoint(x:19.2,y:23.15),control:CGPoint(x:22.35,y:23.15))
                    p.addLine(to:CGPoint(x:10.8,y:23.15))
                    p.addQuadCurve(to:CGPoint(x:7.65,y:20.1),control:CGPoint(x:7.65,y:23.15))
                    p.closeSubpath()
                    p.addRoundedRect(in:CGRect(x:11.05,y:13.9,width:7.9,height:1.4),cornerSize:CGSize(width:0.7,height:0.7))
                }.fill(.white,style:FillStyle(eoFill:true))
            }.frame(width:30,height:30).compositingGroup()
                .clipShape(RoundedRectangle(cornerRadius:8,style:.circular))
                .overlay(RoundedRectangle(cornerRadius:8,style:.circular).strokeBorder(.white.opacity(0.17),lineWidth:0.55))
                .accessibilityHidden(true)
        }
    }

    private var removedFolders: [String] {
        restored.folders.filter { !old.folders.contains($0) }
    }
    private var archivedPeers: [RBDialog] {
        RBDialog.samples.filter { old.archived.subtracting(restored.archived).contains($0.id) }
    }
    private var newGroups: [RBNewGroup] {
        RBNewGroup.allCases.filter { old.joined.subtracting(restored.joined).contains($0) }
    }
    private func faces(_ avatars: [String]) -> some View {
        HStack(spacing:-7) {
            ForEach(Array(avatars.enumerated()),id:\.offset) { i,name in
                RBPeerArt(key:name,side:27).clipShape(Circle())
                    .overlay(Circle().strokeBorder(.black.opacity(0.10),lineWidth:1.9))
                    .overlay(Circle().strokeBorder(Color(uiColor:.secondarySystemGroupedBackground),lineWidth:1.35))
                    .zIndex(Double(6-i))
            }
        }.accessibilityHidden(true)
    }
    private func toggleUndo(_ field:RBItem?) {
        if field == .identity {flipProfile()}
        else if let field {s.toggle(field)}
        else {s.toggleMessages()}
    }
    private func option(_ field:RBItem?,_ title:String,_ symbol:String,_ color:Color,
                        hint:String = "", avatars:[String] = [], height:CGFloat = 60) -> some View {
        let active = field.map{s.selected.contains($0)} ?? s.removeSent
        let key = field == .chats ? "groups" : (field == nil ? "remove-sent" : "selection-" + String(field!.rawValue))
        return HStack(spacing:0) {
            Button {
                if field == nil {s.sheet = .sent} else {withAnimation(s.motion){toggleUndo(field)}}
            } label:{
                HStack(spacing:13) {
                    if field == .archive { RewindArchive() } else { RWAsset.square(symbol,30,color) }
                    VStack(alignment:.leading,spacing:2) {
                        HStack(spacing:4) {
                            Text(title).font(.body).lineLimit(1).minimumScaleFactor(0.90)
                            if field == nil { RWAsset.draw("forward",17,ink.opacity(0.32)).frame(width:9) }
                        }
                        if !hint.isEmpty {
                            Text(hint).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength:0)
                    if !avatars.isEmpty { faces(avatars) }
                }.frame(height:height).contentShape(Rectangle())
            }.buttonStyle(RBPlainPress()).foregroundStyle(ink)
                .accessibilityIdentifier(field == nil ? "sent" : "row-" + key)
                .rbTouch(field == nil && s.marked == "sent", x:0.53, compact:true)
            Button { withAnimation(s.motion) {toggleUndo(field)} } label:{
                check(active,color:accent).rbTouch(s.marked == key,x:0.5,compact:true).frame(width:44,height:height,alignment:.trailing).contentShape(Rectangle())
            }.buttonStyle(RBPlainPress()).accessibilityLabel(title).accessibilityIdentifier(key).accessibilityValue(active ? "Selected" : "Not selected")
        }.padding(.horizontal,16)
    }
    private var profileChange: some View {
        HStack(spacing:0) {
            RWAsset.square("identity",30,Color(red:1.0,green:0.27,blue:0.23)).padding(.trailing,13)
            VStack(alignment:.leading,spacing:2) {
                HStack(spacing:4) {
                    Text("Restore Profile").font(.body).lineLimit(1)
                    // Give the disclosure its own 44 pt hit area. It only inspects the change.
                    RWAsset.draw("forward",17,ink.opacity(0.32))
                        .frame(width:9)
                        .rbTouch(s.marked == "profile-details",x:0.5,compact:true)
                        .overlay {
                            Button {s.sheet = .profileDetails} label:{
                                Color.clear.frame(width:44,height:44).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                             .accessibilityLabel("View profile changes")
                             .accessibilityIdentifier("profile-details")
                        }
                }
                Text("Name, photo, bio, privacy").font(.subheadline)
                    .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength:4)
            faces([old.photo,restored.photo])
            Button {withAnimation(s.motion){flipProfile()}} label:{
                check(profileOn,color:accent)
                    .frame(width:44,height:67,alignment:.trailing).contentShape(Rectangle())
            }.buttonStyle(RBPlainPress())
                .accessibilityLabel("Restore Profile").accessibilityIdentifier("selection-0")
                .accessibilityValue(profileOn ? "Selected" : "Not selected")
        }.padding(.horizontal,16).rbCard()
    }

    private var profileSky: some View {
        let dark = colors == .dark
        let shades = dark ? [0.255,0.205,0.168] : [0.981,0.946,0.915]
        return ZStack {
            LinearGradient(colors:shades.map {Color(white:$0)},startPoint:.topLeading,endPoint:.bottomTrailing)
            RadialGradient(colors:[.white.opacity(dark ? 0.05 : 0.50),.clear],center:.init(x:0.68,y:0.24),startRadius:1,endRadius:150)
            GeometryReader { proxy in
                let marks: [(CGFloat,CGFloat,CGFloat)] = [
                    (0.05,0.12,19),(0.135,0.245,14),(0.45,0.09,15),(0.53,0.21,21),
                    (0.934,0.16,19),(0.035,0.366,24),(0.412,0.32,16),(0.606,0.40,13),
                    (0.95,0.45,17),(0.112,0.55,14),(0.412,0.539,19),(0.561,0.59,14),
                    (0.88,0.55,14),(0.02,0.74,16),(0.498,0.8,24),(0.98,0.70,13),
                    (0.065,0.942,22),(0.376,0.985,16),(0.612,0.95,14),(0.948,0.92,23)
                ]
                ForEach(marks.indices,id:\.self) { i in
                    let p = marks[i]
                    RWAsset.draw("plane",p.2,Color(white:dark ? 0.94 : 0.15).opacity(dark ? 0.10 : 0.108))
                        .position(x:proxy.size.width*p.0,y:proxy.size.height*p.1)
                }
            }
        }.clipped().accessibilityHidden(true)
    }
    private func profileColumn(_ value:RBProfile, current:Bool) -> some View {
        let dark = colors == .dark
        let gray=Color(white:dark ? 0.80 : 0.335)
        return VStack(spacing:0) {
            Text(current ? "Now" : "Before Login")
                .font(.system(size:14,weight:.medium)).foregroundStyle(gray)
            RBFace(name:value.photo,diameter:88)
                .overlay(Circle().strokeBorder(.black.opacity(0.055),lineWidth:0.66))
                .padding(.top,11)
            Text(value.name).font(.system(size:19,weight:.semibold))
                .foregroundStyle(Color(white:dark ? 1 : 0.08)).padding(.top,11)
            Text(value.bio).font(.system(size:13.5)).foregroundStyle(gray)
                .padding(.top,4)
            HStack(spacing:5) {
                Image(systemName:value.numberVisible ? "eye.fill":"eye.slash.fill")
                    .font(.system(size:12.5,weight:.semibold))
                    .frame(width:16,height:16)
                Text(value.numberVisible ? "Public number" : "Hidden number")
                    .font(.system(size:12.5,weight:.medium))
            }.foregroundStyle(Color(white:dark ? 0.97 : 0.245)).padding(.horizontal,11)
                .frame(height:28).background(.white.opacity(dark ? 0.12 : 0.72),in:Capsule())
                .padding(.top,12)
        }.lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth:.infinity)
            .accessibilityElement(children:.combine)
    }
    private var profileReport:some View {
        VStack(spacing:0) {
            ScrollView {
                VStack(spacing:0) {
                    HStack(alignment:.top,spacing:10) {
                        profileColumn(old,current:true)
                        profileColumn(restored,current:false)
                    }
                    .overlay(alignment:.top) {
                        Image(systemName:"chevron.right")
                            .font(.system(size:23,weight:.semibold))
                            .foregroundStyle(Color(white:colors == .dark ? 0.72 : 0.52))
                            .frame(width:30,height:88).padding(.top,28)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal,9).padding(.top,32).padding(.bottom,24)
                    .background(profileSky)
                    Text("Restore Profile").font(.title2.bold()).padding(.top,23)
                        .accessibilityAddTraits(.isHeader)
                    Text("Your name, photo and bio will be restored. Your number will be hidden again")
                        .font(.body).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).lineSpacing(1.5)
                        .padding(.horizontal,22).padding(.top,8).padding(.bottom,6)
                        .fixedSize(horizontal:false,vertical:true)
                }
            }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            main("Done","close-profile"){s.sheet=nil}
                .padding(.horizontal,18).padding(.top,12).padding(.bottom,14)
        }.presentationDetents([.height(466),.large])
    }
    private var chatActions:some View {
        VStack(spacing:0) {
            if !removedFolders.isEmpty {
                option(.folders,"Restore \(removedFolders.count) Folders","folder",Color(red:0.19,green:0.68,blue:0.90),
                       hint:removedFolders.joined(separator:", "),height:65)
            }
            if !archivedPeers.isEmpty {
                if !removedFolders.isEmpty {Divider().padding(.leading,59)}
                option(.archive,"Unarchive \(archivedPeers.count) Chats","archive",Color(red:0.37,green:0.36,blue:0.9),
                       avatars:archivedPeers.map(\.avatar),height:58)
            }
        }.rbCard()
    }
    private var otherActions:some View {
        VStack(spacing:0) {
            if !newGroups.isEmpty {
                option(.chats,"Leave \(newGroups.count) Groups","chat",Color(red:0.0,green:0.78,blue:0.75),
                       hint:newGroups.map(\.name).joined(separator:", "),avatars:newGroups.map(\.artKey),height:67)
            }
            if !s.comparison.outgoing.isEmpty {
                if !newGroups.isEmpty {Divider().padding(.leading,59)}
                option(nil,"Delete \(s.comparison.outgoing.count) Messages","plane",Color(red:0.04,green:0.52,blue:1),
                       hint:"For both sides",avatars:s.comparison.outgoing.compactMap { item in RBDialog.samples.first(where: {$0.id == item.id})?.avatar },height:67)
            }
        }.rbCard()
    }
    var timeline:some View {
        VStack(spacing:0) {
            titleBar("Account Rewind",true)
            ScrollView {
                VStack(spacing:0) {
                    VStack(spacing:3) {
                        Text("Choose what to undo from the")
                        HStack(spacing:5) {
                            HStack(spacing:3) {
                                RWAsset.draw("pc",19,accent)
                                Text("Windows session").font(.system(size:14,weight:.medium))
                            }
                            .foregroundStyle(accent).padding(.leading,7).padding(.trailing,10)
                            .frame(height:26).background(accent.opacity(0.10),in:Capsule())
                            Text("you just ended")
                        }
                    }.font(.subheadline).foregroundStyle(.secondary)
                        .accessibilityElement(children:.combine)
                        .padding(.top,16).padding(.bottom,26)
                    if !profileFields.isEmpty {profileChange}
                    if !removedFolders.isEmpty || !archivedPeers.isEmpty { chatActions.padding(.top,22) }
                    if !newGroups.isEmpty || !s.comparison.outgoing.isEmpty { otherActions.padding(.top,22) }
                }.padding(.horizontal,16)
            }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            primaryButton("Review Changes")
        }
    }

    // The full selection stays on Account Rewind. This sheet only asks for consent.
    private var confirmationCopy: some View {
        VStack(spacing:0) {
            RBFace(name:profileOn ? restored.photo : old.photo,diameter:56)
                .overlay(alignment:.bottomTrailing) {
                    Image(systemName:"clock.arrow.circlepath")
                        .font(.system(size:13,weight:.bold))
                        .foregroundStyle(.white).frame(width:23,height:23)
                        .background(Color.rbBlue,in:Circle())
                        .padding(2).background(colors == .dark ? Color(white:0.15) : Color.white,in:Circle())
                        .offset(x:3,y:3)
                }.accessibilityHidden(true)
            Text("Apply Selected Changes?")
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                .padding(.top,16)
            Text("This action can’t be undone")
                .font(.callout).foregroundStyle(.secondary)
                .padding(.top,7)
        }.multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            .frame(maxWidth:.infinity).padding(.top,20)
    }

    private var confirmationButtons: some View {
        VStack(spacing:4) {
            main("Apply Changes","apply") { s.apply() }
                .accessibilityHint("This action can’t be undone")
            Button(role:.cancel) {
                s.sheet = nil
            } label:{
                Text(cancelLabel).font(.body.weight(.medium))
                    .foregroundStyle(accent).frame(maxWidth:.infinity,minHeight:44)
                    .contentShape(Rectangle())
            }.buttonStyle(RBPlainPress()).accessibilityIdentifier("cancel")
        }
    }

    var confirm: some View {
        ScrollView {
            VStack(spacing:22) {
                confirmationCopy
                confirmationButtons
            }.padding(.horizontal,16)
        }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
         .presentationDetents([.height(265)])
    }

    private var resultPage: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let size = CGSize(width:geo.size.width + insets.leading + insets.trailing,
                              height:geo.size.height + insets.top + insets.bottom)
            let y = insets.top + 40 + 12 + RBWaveFX.localY
            success(size:size,originY:y)
                .frame(width:geo.size.width,height:geo.size.height)
                .padding(insets)
                .background(RadialGradient(colors:[Color.teal.opacity(colors == .dark ? 0.26 : 0.16),.clear],
                                           center:.top,startRadius:22,endRadius:380))
                .background(Color(uiColor:.systemGroupedBackground))
                .modifier(RBWaveCurtain(phase:s.waveProgress,y:y))
                .offset(x:-insets.leading,y:-insets.top)
        }
    }
    private var profileRestored:Bool {
        s.applied.contains { [.identity,.bio,.number].contains($0) }
    }
    private var unselectedActions: String? {
        let groups = s.departed == 0 && !s.account.profile.joined.isEmpty
        let sent = s.removedCount == 0 && !s.account.outgoing.isEmpty
        if groups && sent {return "Your groups and sent messages are unchanged"}
        if groups {return "Your groups are unchanged"}
        if sent {return "Your sent messages are unchanged"}
        return nil
    }
    private func completed(_ title:String, _ symbol:String, _ tint:Color,
                           details:String = "", avatars:[String] = [], height:CGFloat = 60) -> some View {
        HStack(spacing:0) {
            Group {
                if symbol == "archive" { RewindArchive() } else { RWAsset.square(symbol,30,tint) }
            }.padding(.trailing,13)
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(.body).lineLimit(1).minimumScaleFactor(0.91)
                if !details.isEmpty {
                    Text(details).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength:6)
            if !avatars.isEmpty { faces(avatars).padding(.trailing,20) }
            check(true,color:.green).accessibilityHidden(true)
        }.padding(.horizontal,16).frame(minHeight:height)
            .accessibilityElement(children:.combine)
    }
    private var profileResult:some View {
        let p = s.account.profile
        return VStack(spacing:0) {
            completed("Profile Restored","identity",Color(red:1.0,green:0.27,blue:0.23),height:53)
            Divider().padding(.leading,59)
            VStack(alignment:.leading,spacing:3) {
                HStack(spacing:6) {
                    Text(p.name).font(.system(size:17,weight:.semibold))
                    Spacer(minLength:0)
                    visibility(p)
                }
                Text(p.bio).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.leading,59).padding(.trailing,16).padding(.top,10).padding(.bottom,15)
        }.rbCard()
    }
    private var otherResults: some View {
        let folders = s.recoveredFolders
        let people = RBDialog.samples.filter { s.unarchivedIDs.contains($0.id) }
        return VStack(spacing:0) {
            if !folders.isEmpty {
                completed("\(folders.count) " + (folders.count == 1 ? "Folder Restored" : "Folders Restored"),
                    "folder",Color(red:0.19,green:0.68,blue:0.90),
                    details:folders.joined(separator:", "),height:65)
            }
            if !people.isEmpty {
                if !folders.isEmpty {Divider().padding(.leading,59)}
                completed("\(people.count) " + (people.count == 1 ? "Chat Unarchived" : "Chats Unarchived"),
                          "archive",.indigo,avatars:people.map(\.avatar),height:58)
            }
            if s.departed > 0 {
                if !folders.isEmpty || !people.isEmpty {Divider().padding(.leading,59)}
                completed("Left \(s.departed) " + (s.departed == 1 ? "Group" : "Groups"),
                    "chat",Color(red:0.0,green:0.78,blue:0.75),height:54)
            }
            if s.removedCount > 0 {
                if s.departed > 0 || !folders.isEmpty || !people.isEmpty {Divider().padding(.leading,59)}
                completed("\(s.removedCount) " + (s.removedCount == 1 ? "Message Deleted" : "Messages Deleted"),
                    "plane",Color(red:0.04,green:0.52,blue:1),details:"For both sides",height:65)
            }
        }.rbCard()
    }
    private func success(size:CGSize,originY:CGFloat) -> some View {
        VStack(spacing:12) {
            Text("Account Rewind").font(.headline).frame(height:40)
            ScrollView {
                VStack(spacing:0) {
                    ZStack {
                        RBOrbit(glyph:"checkmark",color:.green,size:143)
                        RBFace(name:s.account.profile.photo,diameter:84)
                            .overlay(alignment:.bottomTrailing) {
                                Image(systemName:"checkmark").font(.system(size:16,weight:.bold))
                                    .foregroundStyle(.white).frame(width:29,height:29)
                                    .background(Color.green,in:Circle())
                                    .padding(2).background(colors == .dark ? Color(red:0.02,green:0.175,blue:0.14) : Color.white,in:Circle())
                                    .offset(x:2,y:2)
                            }
                    }.modifier(RBWaveAvatar(phase:s.waveProgress))
                    Text("Changes Applied").font(.title2.bold()).padding(.top,12)
                    Label("Windows session ended",systemImage:"checkmark.shield.fill")
                        .font(.subheadline).foregroundStyle(.secondary).padding(.top,6)
                    if profileRestored { profileResult.padding(.top,23) }
                    if !s.recoveredFolders.isEmpty || !s.unarchivedIDs.isEmpty || s.departed > 0 || s.removedCount > 0 {
                        otherResults.padding(.top,profileRestored ? 20 : 23)
                    }
                    if let note = unselectedActions {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).padding(.horizontal,4).padding(.top,13)
                    }
                }.padding(.horizontal,16).padding(.top,RBWaveFX.haloInset)
                    .modifier(RBWaveLens(phase:s.waveProgress,size:size,y:originY))
            }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
            main(s.returnSection == 2 ? "Back to Profile" : "Back to Chats","done"){withAnimation(s.motion){s.page = .inbox}}
                .padding(.horizontal,16).padding(.bottom,8)
        }
    }
    var scenarios:some View {
        NavigationStack {
            List {
                ForEach(RBIncident.allCases) { mode in
                    Button(mode.rawValue) {s.sheet = nil; s.reset(mode)}
                }
            }.navigationTitle("Demo scenarios").navigationBarTitleDisplayMode(.inline)
        }.presentationDetents([.medium,.large])
    }
    var sentActivity: some View {
        actionSheet(height:422) {
            VStack(spacing:16) {
                Text("Sent Messages").font(.title2.bold())
                Text("Select Delete Messages in Account Rewind to remove these messages for both sides").foregroundStyle(.secondary).multilineTextAlignment(.center)
                VStack(spacing:0) {
                    ForEach(s.account.outgoing) { message in
                        HStack(spacing:12) {
                            RBFace(name:RBDialog.samples.first(where: { $0.id == message.id })?.avatar ?? "",diameter:40)
                            VStack(alignment:.leading,spacing:3) {
                                HStack { Text(message.recipient).font(.body.weight(.medium)); Spacer(); Text(message.time).font(.caption).foregroundStyle(.secondary) }
                                Text(message.text).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.padding(.horizontal,14).padding(.vertical,11)
                        if message.id != s.account.outgoing.last?.id { Divider().padding(.leading,66) }
                    }
                }.background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:23))
            }
        } footer:{
            main("Done","close-sent"){s.sheet = nil}
        }
    }
    func explainerRow(_ glyph:String, _ tint:Color, _ title:String, _ text:String) -> some View {
        HStack(spacing:12) {
            RBBadge(glyph:glyph,tint:tint,size:34)
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(.body.weight(.medium))
                Text(text).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,14).padding(.vertical,12)
    }
    var info:some View {
        actionSheet(height:446) {
            VStack(spacing:0) {
                Text("How Account Rewind Works").font(.title2.bold()).padding(.top,9)
                Text("Only changes made by the session you ended are shown")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    .padding(.top,7).padding(.horizontal,6)
                VStack(spacing:0) {
                    explainerRow("slider.horizontal.3",.blue,"Restore settings","Undo changes to your profile, chat folders or archive")
                    Divider().padding(.leading,60)
                    explainerRow("person.2.fill",.green,"Leave new groups","Review the list and choose whether to leave")
                }.background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:21,style:.continuous))
                    .padding(.top,17)
                HStack(alignment:.top,spacing:8) {
                    Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Deleted chats and files can’t be restored\nDeleting sent messages for both sides is optional and can’t be undone")
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.font(.footnote).padding(.top,12).padding(.horizontal,9)
            }
        } footer:{
            main("Got It","close-info"){s.sheet = nil}
        }
    }
}

@available(iOS 17, *)
enum RBWaveFX {
    // Prepare the pipelines before the first confirmation tap.
    @available(iOS 18, *)
    static func prepare(_ library: ShaderLibrary) async throws {
        try await library.rbReveal(.boundingRect,.float(0),.float(0)).compile(as:.colorEffect)
        try await library.rbVeil(.boundingRect,.float(0),.float(0)).compile(as:.colorEffect)
        try await library.rbLight(.boundingRect,.float(0),.float(0)).compile(as:.colorEffect)
        try await library.rbLens(.boundingRect,.float2(1,1),.float(0),.float(0),.float(0)).compile(as:.layerEffect)
    }
    static let haloInset: CGFloat = 27
    static let localY: CGFloat = haloInset + 143 / 2.0
    // Start at the comparison avatar, then ease into the larger result avatar.
    static func initialWeight(_ phase: Double) -> CGFloat {
        let t = min(1,max(0,(phase - 0.05)/0.17))
        return CGFloat(1-t*t*(3-2*t))
    }
    static func lift(_ phase: Double) -> CGFloat {
        let startCenter: CGFloat = 42 + 5 + 4 + 19 + 33
        let resultCenter: CGFloat = 40 + 12 + localY
        return (startCenter-resultCenter) * initialWeight(phase)
    }
    static let library: ShaderLibrary? = {
        let bundle = Bundle.main
        guard let url = bundle.url(forResource:"default",withExtension:"metallib") else { return nil }
        return ShaderLibrary(url:url)
    }()
}

@available(iOS 17, *)
private struct RBWaveAvatar: ViewModifier, Animatable {
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }
    func body(content: Content) -> some View {
        let dy = RBWaveFX.lift(phase)
        content.scaleEffect(1 - RBWaveFX.initialWeight(phase) * (1 - 66.0/84.0)).offset(y:dy)
    }
}

// Only the SwiftUI content inside the scroll view is sampled by the lens.
// A separate display-sized mask keeps the safe areas and the footer in sync.
@available(iOS 17, *)
private struct RBWaveLens: ViewModifier, Animatable {
    var phase: Double
    let size: CGSize
    let y: CGFloat
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }
    func body(content: Content) -> some View {
        if let library = RBWaveFX.library {
            let shift = RBWaveFX.lift(phase)
            content.layerEffect(library.rbLens(.boundingRect,
                .float2(Float(size.width),Float(size.height)),.float(Float(RBWaveFX.localY+shift)),
                .float(Float(y+shift)),.float(Float(phase))),
                maxSampleOffset:CGSize(width:31,height:31),isEnabled:phase > 0 && phase < 0.63)
        } else {
            content
        }
    }
}

@available(iOS 17, *)
private struct RBWaveCurtain: ViewModifier, Animatable {
    var phase: Double
    let y: CGFloat
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }
    func body(content: Content) -> some View {
        if let library = RBWaveFX.library {
            let center = Float(y + RBWaveFX.lift(phase))
            content.mask {
                Color.white.colorEffect(library.rbReveal(.boundingRect,.float(center),.float(Float(phase))),
                                        isEnabled:phase < 0.62)
            }.background {
                if phase > 0 && phase < 0.62 {
                    Color(uiColor:.systemGroupedBackground)
                        .colorEffect(library.rbVeil(.boundingRect,.float(center),.float(Float(phase))))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }.overlay {
                if phase > 0 && phase < 1 {
                    Color.white.colorEffect(library.rbLight(.boundingRect,.float(center),.float(Float(phase))))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        } else {
            content
        }
    }
}

private extension RBItem {
    var tint:Color {
        switch self {
        case .identity: return .blue
        case .bio: return .purple
        case .number: return .green
        case .folders: return .orange
        case .archive: return .indigo
        case .chats: return .teal
        }
    }
}

private extension RBNewGroup {
    var artKey:String { self == .scam ? "bolt" : "tokens" }
    var tint:Color { self == .scam ? .pink : .purple }
}

@available(iOS 17, *)
private extension Color {
    func readable(on scheme:ColorScheme) -> Color {
        if #available(iOS 18, *) {
            return scheme == .dark ? mix(with:.white,by:0.31) : mix(with:.black,by:0.38)
        }
        return self
    }
}

private struct RBDialog: Identifiable {
    let id: Int
    let name: String
    let avatar: String
    let message: String
    let time: String
    var folder: String = "Work"
    var pinned = false
    var muted = false
    var badge = 0
    var author = ""
    var topic = ""
    var news = false
    var sent = false
    var thumbnail = ""
    // A changed preview slides in from the top. Do not animate an offscreen
    // cell through all the intervening rows as its content changes.
    var displayID: Int { author == "You" ? id + 200 : id }
    static func dialogs(_ profile:RBProfile,previews:[RBOutgoing]) -> [RBDialog] {
        let activity = RBInboxEvent.opening.reversed().compactMap { step -> RBDialog? in
            switch step.event {
            case let .joined(group):
                guard profile.joined.contains(group) else { return nil }
                return RBDialog(id:group.id,name:group.name,avatar:group.artKey,
                                message:"You were added to the group",time:"9:41",folder:"",badge:1)
            case let .sent(sample):
                guard let item = previews.first(where: { $0.id == sample.id }),
                      let peer = samples.first(where: { $0.id == item.id }) else { return nil }
                return RBDialog(id:peer.id,name:peer.name,avatar:peer.avatar,message:item.text,
                                time:item.time,folder:peer.folder,author:"You",sent:true)
            }
        }
        let moved = Set(activity.map(\.id))
        return samples.filter(\.pinned) + activity + samples.filter { !$0.pinned && !moved.contains($0.id) }
    }
    static let samples: [RBDialog] = [
        .init(id: 0, name: "Orbit Studio", avatar: "orbit", message: "Our December prints are ready. See the full collection", time: "Fri", pinned: true, muted: true, news: true),
        .init(id: 6, name: "Saved Messages", avatar: "saved", message: "Video", time: "Sun", folder: "", pinned: true, thumbnail: "mountain"),
        .init(id: 1, name: "Frame by Frame", avatar: "frame", message: "A guide to shooting the city after dark on a single roll of film", time: "9:40", news: true, thumbnail: "camera"),
        .init(id: 2, name: "Alice 🫧", avatar: "red", message: "See you at the station", time: "9:40", folder: "Friends", sent: true),
        .init(id: 3, name: "Theo", avatar: "andrew", message: "Can you bring the little camera we used last summer?", time: "9:40", folder: "Friends"),
        .init(id: 7, name: "Weekend Trips 🌎", avatar: "world", message: "The last train leaves at 8", time: "9:40", folder: "Trips", muted: true, badge: 10, author: "Nina", topic: "TRAVEL"),
        .init(id: 8, name: "The Design Room", avatar: "room", message: "A new cover for issue 12", time: "9:38", muted: true, badge: 5, author: "Max", topic: "Print club", thumbnail: "flower"),
        .init(id: 9, name: "Lab 35", avatar: "lab", message: "Your negatives are ready to pick up today", time: "9:35", muted: true, badge: 1, news: true, thumbnail: "coast"),
        .init(id: 10, name: "Mia", avatar: "iris", message: "I got the tickets!! 😍", time: "9:31", folder: "Friends", badge: 2),
        .init(id: 11, name: "Alex Chen", avatar: "drew", message: "Voice Message, 0:12", time: "9:25", folder: "Friends", badge: 1),
        .init(id: 12, name: "Lake Como", avatar: "lake", message: "📍 Meet at the ferry", time: "9:02", folder: "Trips", badge: 3, author: "Luca"),
        .init(id: 13, name: "Sunday Walks", avatar: "dog", message: "Photo walk at sunrise?", time: "8:58", folder: "Trips", badge: 1),
        .init(id: 14, name: "Flat 12 🪴", avatar: "cat", message: "Look who’s awake", time: "8:45", folder: "Friends", author: "Bea"),
        .init(id: 15, name: "Mount Atlas", avatar: "mountain", message: "The winter trail is open", time: "8:01", folder: "Trips", news: true),
        .init(id: 16, name: "First Light", avatar: "camera", message: "Sunday’s shoot moved to 7", time: "7:41", badge: 1),
        .init(id: 4, name: "Studio Kitchen", avatar: "coffee", message: "I’ll bring the coffee", time: "Thu"),
        .init(id: 5, name: "On the Coast", avatar: "coast", message: "Photo", time: "Wed", folder: "Trips")
    ]
}

@available(iOS 17, *)
private struct RBPeerArt: View {
    let key: String
    var side: CGFloat = 60
    var body: some View {
        Group {
            switch key {
            case "bolt","tokens","crown":
                let hue:Color = key == "tokens" ? .purple : key == "bolt" ? .pink : .orange
                Circle().fill(LinearGradient(colors:[hue.mixLight,hue],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(Image(systemName:key == "tokens" ? "bitcoinsign.circle.fill" : key == "bolt" ? "bolt.fill" : "crown.fill")
                        .foregroundStyle(.white).font(.system(size:side*0.52,weight:.bold)))
            case "orbit":
                Circle().fill(LinearGradient(colors: [.cyan,.blue,.indigo], startPoint: .bottomLeading, endPoint: .topTrailing))
                    .overlay {
                        ForEach([0.0, 60, 120], id: \.self) { angle in
                            Ellipse().stroke(.white, lineWidth: side * 0.038)
                                .frame(width: side * 0.81, height: side * 0.34).rotationEffect(.degrees(angle))
                        }
                    }.overlay(Circle().fill(.white).frame(width: side*0.1))
                    .overlay(Circle().strokeBorder(.white.opacity(0.65), lineWidth: 0.8))
            case "saved":
                Circle().fill(LinearGradient(colors: [Color(red:0.43,green:0.83,blue:1), Color(red:0.1,green:0.62,blue:0.97)], startPoint: .top, endPoint: .bottom))
                    .overlay(Image(systemName:"bookmark.fill").font(.system(size:side*0.446)).foregroundStyle(.white))
            case "frame":
                Circle().fill(Color(white:0.975)).overlay {
                    HStack(spacing: 0) {
                        Text("//").foregroundStyle(Color(white:0.78))
                        Text("frame").foregroundStyle(.black)
                    }.font(.system(size: side*0.21,weight:.black)).tracking(-0.45)
                }
            case "world":
                RoundedRectangle(cornerRadius:side*0.26, style:.continuous).fill(.white)
                    .overlay(Image(systemName:"globe.europe.africa.fill").font(.system(size:side*0.90)).foregroundStyle(.purple.gradient))
            case "room":
                RoundedRectangle(cornerRadius:side*0.26, style:.continuous)
                    .fill(LinearGradient(colors:[Color(white:0.22),Color(white:0.055)], startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(Image(systemName:"triangle").font(.system(size:side*0.62,weight:.heavy)).foregroundStyle(.white))
                    .overlay(Circle().stroke(AngularGradient(colors:[.indigo,.green,.orange,.pink,.indigo],center:.center),lineWidth:side*0.07).padding(side*0.22))
            case "lab":
                Circle().fill(.white).overlay(Text("L35").italic().font(.system(size:side*0.38,weight:.black)).tracking(-2).foregroundStyle(.black))
            default: RBFace(name:key,diameter:side)
            }
        }.frame(width:side,height:side).accessibilityHidden(true)
    }
}

@available(iOS 17, *)
private struct RBDoubleCheck: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to:CGPoint(x:0,y:r.height*0.59))
        p.addLine(to:CGPoint(x:r.width*0.21,y:r.height*0.94))
        p.addLine(to:CGPoint(x:r.width*0.74,y:r.height*0.08))
        p.move(to:CGPoint(x:r.width*0.46,y:r.height*0.94))
        p.addLine(to:CGPoint(x:r.width*0.99,y:r.height*0.08))
        return p
    }
}

@available(iOS 17, *)
private struct RBInboxRow: View {
    let row: RBDialog
    let pinned: Bool
    let unread: Int
    let accent: Color
    @Environment(\.colorScheme) var colors
    private var gray: Color { colors == .dark ? Color(white:0.565) : Color(white:0.53) }
    var body: some View {
        HStack(spacing:10) {
            RBPeerArt(key:row.avatar)
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:4) {
                    Text(row.name).font(.system(size:16.0,weight:.semibold)).lineLimit(1)
                    if row.id == 0 {
                        Image(systemName:"checkmark.seal.fill").symbolRenderingMode(.palette)
                            .foregroundStyle(.white,accent).font(.system(size:14,weight:.semibold))
                    }
                    if row.muted {
                        Image(uiImage:RBListGlyph.muted.glyph).resizable().scaledToFit().frame(width:20,height:20).foregroundStyle(gray).padding(.horizontal,-4)
                    }
                    Spacer(minLength:2)
                    if row.sent {
                        RBDoubleCheck().stroke(accent,style:StrokeStyle(lineWidth:1.15,lineCap:.round,lineJoin:.round)).frame(width:16,height:10)
                    }
                    Text(row.time).font(.system(size:14)).foregroundStyle(gray).fixedSize()
                }.frame(height:20)
                HStack(alignment:.center,spacing:7) {
                    VStack(alignment:.leading,spacing:2) {
                        HStack(alignment:.top,spacing:5) {
                            if !row.thumbnail.isEmpty {
                                RBThumbnail(name:row.thumbnail)
                                    .overlay { if row.avatar == "saved" {Image(systemName:"play.fill").font(.system(size:8)).foregroundStyle(.white)} }
                                    .clipShape(RoundedRectangle(cornerRadius:3))
                            }
                            let who = row.author.isEmpty ? "" : row.author + ": "
                            Text("\(Text(who).foregroundStyle(.primary))\(Text(row.message).foregroundStyle(gray))")
                                .font(.system(size:15.0)).lineLimit(row.topic.isEmpty ? 2 : 1)
                                .multilineTextAlignment(.leading)
                        }
                        if !row.topic.isEmpty {
                            if row.id == 7 {
                                Text(row.topic).font(.system(size:11.5,weight:.semibold))
                                    .foregroundStyle(accent).padding(.horizontal,4).frame(height:17)
                                    .background(accent.opacity(0.13),in:RoundedRectangle(cornerRadius:4))
                            } else {
                                HStack(spacing:3) {
                                    Text(row.topic).font(.system(size:13.5))
                                    Image(systemName:"chevron.right").font(.system(size:9,weight:.semibold)).foregroundStyle(.secondary)
                                }.padding(.horizontal,6).frame(height:18).background(.primary.opacity(0.115),in:Capsule())
                            }
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                    if row.id == 0 {
                        Text("OPEN").font(.system(size:15,weight:.semibold)).foregroundStyle(.white)
                            .padding(.horizontal,12).frame(height:28).background(accent,in:Capsule())
                    }
                    if unread > 0 {
                        Text("\(unread)").font(.system(size:13,weight:.medium))
                            .foregroundStyle(row.muted && colors == .dark ? .black : .white)
                            .padding(.horizontal,6).frame(minWidth:20,minHeight:20)
                            .background(row.muted ? Color(white:0.69) : accent,in:Capsule())
                    } else if pinned {
                        Image(systemName:"pin.fill").font(.system(size:14)).rotationEffect(.degrees(42))
                            .foregroundStyle(.primary.opacity(0.4)).frame(width:20)
                    }
                }.frame(height:39)
            }.frame(maxWidth:.infinity,alignment:.leading)
                .frame(height:76)
                .overlay(alignment:.bottom) {
                    Rectangle().fill(.primary.opacity(pinned ? (colors == .dark ? 0.105 : 0.12) : (colors == .dark ? 0.25 : 0.135)))
                        .frame(height:0.5)
                }
        }.padding(.horizontal,16).frame(height:76).contentShape(Rectangle())
    }
}

@available(iOS 17, *)
private struct RBInbox: View {
    @ObservedObject var s: RBStore
    @Environment(\.colorScheme) var colors
    @AppStorage("appearance") private var theme = "system"
    private var section: Int {
        get {s.section}
        nonmutating set {s.section = newValue}
    }
    @State private var search = ""
    @FocusState private var focused: Bool
    @State private var read: Set<Int> = []
    @State private var panel: Panel?
    @Namespace private var folders
    private enum Panel: Identifiable {
        case chat(RBDialog), compose, proxy, story
        var id: String {
            switch self {
            case let .chat(row): return "chat-\(row.id)"
            case .compose: return "compose"
            case .proxy: return "proxy"
            case .story: return "story"
            }
        }
    }
    private var dark: Bool { colors == .dark }
    private var accent: Color { Color(red:0.015,green:0.5,blue:1.0) }
    private var graphite: Color { dark ? Color(red:0.112,green:0.112,blue:0.119) : Color(white:0.965) }
    private var base: Color { dark ? .black : .white }
    private var warning: Bool { s.inbox.warning }
    private var peers: [RBDialog] {
        RBDialog.dialogs(s.inbox.profile,previews:s.inbox.previews).filter { row in
            if !search.isEmpty {
                return [row.name,row.message,row.author].contains { $0.localizedCaseInsensitiveContains(search) }
            }
            if s.showingArchive { return s.inbox.profile.archived.contains(row.id) }
            return !s.inbox.profile.archived.contains(row.id) && (s.filter == "All" || s.filter == row.folder)
        }
    }
    private var barTint: LinearGradient {
        LinearGradient(stops:[
            .init(color:graphite,location:0),
            .init(color:dark ? Color(white:0.122) : .white,location:0.53),
            .init(color:graphite,location:1)
        ],startPoint:.top,endPoint:.bottom)
    }
    var body: some View {
        TabView(selection:$s.section) {
            news.tabItem { Label { Text("News") } icon: { Image(uiImage:RBListGlyph.news.glyph) } }.tag(0)
            chats.tabItem { Label { Text("Chats") } icon: { Image(uiImage:RBListGlyph.chats.glyph) } }.tag(1)
            settings.tabItem { Label { Text("Settings") } icon: { Image(uiImage:RBListGlyph.settings.glyph) } }.tag(2)
        }.tint(accent)
        .onChange(of:s.inbox.owner) { _,_ in
            section = s.returnSection
            focused = false
            search = ""
            read = []
            panel = nil
        }
        .onChange(of:s.showingIncident) { _,active in
            if active { panel = nil; search = ""; focused = false }
        }
        .onChange(of:s.page) { _,page in
            if page != .inbox {
                search = ""
                focused = false
                s.filter = "All"
                s.showingArchive = false
            }
        }
        .sheet(item:$panel) { item in
            panelView(item).presentationDragIndicator(.visible)
                .presentationDetents([.medium,.large])
                .presentationBackground(dark ? Color(white:0.155) : Color(uiColor:.systemGroupedBackground))
        }
    }
    private var chats: some View {
        VStack(spacing:0) {
            VStack(spacing:10) {
                navigation.allowsHitTesting(!s.showingIncident)
                if !s.showingArchive {
                    if s.showsReview {
                        loginNotice
                            .transition(s.reduced ? .identity : .offset(y:-10).combined(with:.opacity)
                                .animation(.easeOut(duration:0.22).delay(0.095)))
                    } else {
                        searchField.transition(s.reduced ? .identity : .opacity.animation(.easeOut(duration:0.085)))
                        if warning { caution }
                    }
                    folderBar.allowsHitTesting(!s.showingIncident)
                }
            }.padding(.horizontal,16).padding(.top,2).padding(.bottom,3)
                .background(barTint.ignoresSafeArea(edges:.top))
            ScrollView {
                let rows = peers
                let pins = s.showingArchive || !search.isEmpty ? 0 : rows.prefix(while:\.pinned).count
                VStack(spacing:0) {
                    ForEach(rows.prefix(pins)) { row in cell(row,pin:true) }
                    // Slide the newly joined groups out from below the pinned
                    // section. Existing rows retain their identity and move down.
                    VStack(spacing:0) {
                        ForEach(rows.dropFirst(pins),id:\.displayID) { row in
                            cell(row,pin:false)
                                .clipped()
                                .transition(s.reduced ? .opacity : .move(edge:.top).combined(with:.opacity))
                        }
                    }.clipped()
                    if rows.isEmpty {
                        ContentUnavailableView.search(text:search).padding(.top,32)
                    }
                }
            }.allowsHitTesting(!s.showingIncident).scrollDismissesKeyboard(.immediately)
                .id("\(s.showingArchive)-\(s.filter)-\(search)")
        }.background(base.ignoresSafeArea())
    }
    private func cell(_ row: RBDialog, pin: Bool) -> some View {
        Button {
            focused = false
            read.insert(row.id)
            panel = .chat(row)
        } label:{
            RBInboxRow(row: row,pinned:pin,unread:read.contains(row.id) ? 0 : row.badge,accent:accent)
                .background(pin ? graphite : base)
        }.buttonStyle(.plain)
            .accessibilityIdentifier("dialog-\(row.id)")
    }
    private var navigation: some View {
        HStack(spacing:0) {
            if s.showingArchive {
                Button {
                    withAnimation(s.motion) { s.showingArchive = false }
                } label: {
                    Image(systemName:"chevron.left").font(.headline).frame(width:44,height:44).rbGlass(Circle(),interactive:true)
                }.accessibilityLabel("Back to Chats")
            } else {
                Menu {
                    Button("Archived Chats (\(s.inbox.profile.archived.count))",systemImage:"archivebox") {
                        withAnimation(s.motion) {
                            focused = false
                            search = ""
                            s.filter = "All"
                            s.showingArchive = true
                        }
                    }
                    Button("Mark All as Read",systemImage:"checkmark.circle") { read = Set(peers.map(\.id)) }
                    Picker("Appearance", selection:$theme) {
                        Label("System",systemImage:"circle.lefthalf.filled").tag("system")
                        Label("Light",systemImage:"sun.max").tag("light")
                        Label("Dark",systemImage:"moon").tag("dark")
                    }.pickerStyle(.menu)
                    Button("Replay Demo",systemImage:"arrow.counterclockwise") {
                        Task { await s.replay() }
                    }.disabled(s.showingIncident)
                    Button("Demo Scenarios",systemImage:"ellipsis.circle") { s.sheet = .scenarios }
                } label: {
                    Text("Edit").font(.system(size:17)).frame(width:55,height:44).rbGlass(Capsule(),interactive:true)
                }.buttonStyle(.plain).accessibilityIdentifier("edit")
            }
            HStack(spacing:5) {
                Text(s.showingArchive ? "Archived Chats" : "Chats").font(.system(size:17,weight:.semibold))
                if !s.showingArchive { Text("🪼").font(.system(size:17)) }
            }.lineLimit(1).frame(maxWidth:.infinity)
            if s.showingArchive {
                Color.clear.frame(width:44,height:44)
            } else {
                HStack(spacing:0) {
                    Button {panel = .proxy} label:{
                        Image(uiImage:RBListGlyph.proxy.glyph).resizable().scaledToFit().frame(width:30,height:30)
                            .overlay(Image(uiImage:RBListGlyph.power.glyph).resizable().scaledToFit().frame(width:30,height:30))
                            .frame(width:43,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Connection")
                    Button {panel = .story} label:{
                        Image(uiImage:RBListGlyph.story.glyph).resizable().scaledToFit().frame(width:30,height:30)
                            .frame(width:43,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Story")
                }.padding(.horizontal,1).rbGlass(Capsule(),interactive:true)
                Button {panel = .compose} label:{
                    Image(uiImage:RBListGlyph.compose.glyph).resizable().scaledToFit().frame(width:30,height:30)
                        .foregroundStyle(.white).frame(width:44,height:44)
                        .background(LinearGradient(colors:[accent,Color(red:0.025,green:0.555,blue:1)],startPoint:.top,endPoint:.bottom),in:Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.16),lineWidth:1))
                }.padding(.leading,12).accessibilityLabel("New Message")
            }
        }.buttonStyle(.plain).foregroundStyle(.primary).frame(height:44)
    }
    private var searchField: some View {
        HStack(spacing:8) {
            ZStack {
                if !focused && search.isEmpty {
                    HStack(spacing:6) {
                        Image(systemName:"magnifyingglass").font(.system(size:16))
                        Text("Search").font(.system(size:17))
                    }.foregroundStyle(.secondary).allowsHitTesting(false)
                }
                HStack {
                    if focused || !search.isEmpty { Image(systemName:"magnifyingglass").foregroundStyle(.secondary) }
                    TextField("", text:$search).focused($focused)
                        .autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search)
                        .accessibilityLabel("Search chats").accessibilityIdentifier("search")
                    if !search.isEmpty {
                        Button {search = ""} label:{ Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary) }
                            .accessibilityLabel("Clear")
                    }
                }.padding(.horizontal,14)
            }.frame(height:44).background(.primary.opacity(dark ? 0.095 : 0.065),in:Capsule())
            if focused || !search.isEmpty {
                Button("Cancel") { search = ""; focused = false }
            }
        }.animation(s.motion,value:focused)
    }
    private var folderBar: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:2) {
                ForEach(["All"] + s.inbox.profile.folders,id:\.self) { name in
                    let count = RBDialog.samples.filter {
                        row in row.folder == name && row.badge > 0 && !read.contains(row.id)
                            && !s.inbox.profile.archived.contains(row.id)
                            && !s.inbox.previews.contains { $0.id == row.id }
                    }.count
                    Button {
                        withAnimation(s.motion) {
                            focused = false
                            search = ""
                            s.filter = name
                        }
                    } label: {
                        HStack(spacing:6) {
                            Text(name).font(.system(size:15.5,weight:.medium))
                            if count > 0 {
                                Text("\(count)").font(.system(size:12.5,weight:.medium)).frame(width:18,height:18)
                                    .foregroundStyle(Color.white)
                                    .background(dark ? Color(white:0.31) : Color(white:0.70),in:Circle())
                                    .compositingGroup()
                            }
                        }.padding(.horizontal,15).frame(height:34).background {
                            if s.filter == name {
                                Capsule().fill(dark ? Color.black.opacity(0.40) : Color.black.opacity(0.075))
                                    .matchedGeometryEffect(id:"selection",in:folders)
                            }
                        }.contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityLabel(name)
                        .accessibilityAddTraits(s.filter == name ? .isSelected : [])
                }
            }.padding(.horizontal,3)
        }.frame(height:40).clipShape(Capsule())
            .background { Capsule().fill(.clear).rbGlass(Capsule()) }
    }
    // SwiftUI counterpart of ChatListNoticeItemNode.reviewLogin, including
    // the two side-by-side 15 pt choices and the destructive rejection color.
    private var loginNotice: some View {
        VStack(spacing:2) {
            Text("Someone just got access to your messages!")
                .font(.system(size:15,weight:.semibold))
            Text("We detected a new login to your account from Windows, Berlin, Germany. Is it you?")
                .font(.system(size:15)).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            HStack(spacing:0) {
                Button { s.answer(true) } label: {
                    Text("Yes, it’s me").foregroundStyle(accent)
                        .frame(maxWidth:.infinity,minHeight:40).contentShape(Rectangle())
                }.accessibilityIdentifier("yes")
                Button { s.answer(false) } label: {
                    Text("No, it’s not me!").foregroundStyle(Color.red)
                        .frame(maxWidth:.infinity,minHeight:40).contentShape(Rectangle())
                }.accessibilityIdentifier("end")
                    .rbTouch(s.marked == "end",x:0.54,compact:true)
            }
            .font(.system(size:15,weight:.semibold))
            .buttonStyle(RBPlainPress())
            .frame(maxWidth:300)
        }.multilineTextAlignment(.center)
            .frame(maxWidth:.infinity)
            .padding(.top,5)
            .overlay(alignment:.top) { Divider() }
            .overlay(alignment:.bottom) { Divider() }
            .allowsHitTesting(s.showingIncident)
            .accessibilityElement(children:.contain)
            .accessibilityIdentifier("login-review")
    }
    private var caution: some View {
        Button {
            if s.account.status == .ended {s.inspect()} else {s.sheet = .login}
        } label: {
            HStack(spacing:10) {
                RBBadge(glyph:"lock.shield.fill",tint:accent,size:31)
                VStack(alignment:.leading,spacing:1) {
                    RBChangingLabel(value:s.inbox.checked ? "Review Account Changes" : "New Login").font(.subheadline.bold()).foregroundStyle(accent)
                    RBChangingLabel(value:s.inbox.checked ? "Windows session ended" : "Windows • 9:41 AM").font(.footnote)
                }
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(.secondary)
            }.padding(.horizontal,14).frame(minHeight:56).rbGlass(RoundedRectangle(cornerRadius:20),interactive:true)
        }.buttonStyle(.plain)
    }

    private var news: some View {
        VStack(spacing:0) {
            Text("News").font(.headline).frame(height:48)
            ScrollView {
                VStack(spacing:0) {
                    ForEach(RBDialog.samples.filter { $0.news && !s.inbox.profile.archived.contains($0.id) }) {
                        cell($0,pin:false)
                    }
                }
            }
        }.background(base.ignoresSafeArea())
    }
    private var person: RBProfile { s.inbox.profile }
    private var personalChannel: some View {
        VStack(spacing:0) {
            HStack {
                Text("CHANNEL")
                Spacer()
                Text("185 subscribers")
                    .contentTransition(.numericText())
            }.font(.system(size:13)).foregroundStyle(.secondary)
                .padding(.horizontal,16).padding(.vertical,7)
            Button {
                panel = .chat(RBDialog(id:99,name:person.channel,avatar:"mountain",message:"One roll of film in the Alps. A few frames from last week.",time:"Mon"))
            } label:{
                HStack(spacing:12) {
                    RBPeerArt(key:"mountain",side:54)
                        .id(person.channel).transition(.opacity)
                    VStack(alignment:.leading,spacing:3) {
                        HStack(spacing:5) {
                            Text(person.channel).font(.body.weight(.semibold))
                            Spacer()
                            Text("Mon").font(.footnote).foregroundStyle(.secondary)
                        }
                        HStack(alignment:.top,spacing:4) {
                            RBThumbnail(name:"coast").clipShape(RoundedRectangle(cornerRadius:4))
                            Text("One roll of film in the Alps. A few frames from last week.")
                                .font(.subheadline).lineLimit(2).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                    }.contentTransition(.opacity)
                }.padding(.horizontal,12).padding(.vertical,10).frame(minHeight:84)
                    .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:26,style:.continuous))
            }.buttonStyle(.plain).accessibilityIdentifier("profile-channel")
        }
    }
    private var profileHeader: some View {
        VStack(spacing:4) {
            RBOrbitPortrait(name:person.photo, paused:s.sheet != nil || section != 2 || s.page != .inbox)
                .frame(height:146)
            HStack(spacing:5) {
                RBChangingLabel(value:person.name,keepWords:true).font(.system(size:26,weight:.bold))
                    .accessibilityIdentifier("owner-name")
                Image(systemName:"star.fill").font(.body).foregroundStyle(.white.opacity(0.86))
            }
            Label("online",systemImage:"heart.fill").labelStyle(.titleAndIcon).font(.subheadline).foregroundStyle(.white.opacity(0.78))
            HStack(spacing:7) {
                Image(systemName:"waveform")
                Text("First Snow  ·  Iris Reed").font(.footnote.weight(.medium))
            }.padding(.horizontal,11).frame(height:28).background(.white.opacity(0.16),in:Capsule()).padding(.top,9)
        }.foregroundStyle(.white)
        .overlay(alignment:.top) {
            HStack {
                Button { section = 1 } label:{
                    Image(systemName:"chevron.left").font(.body.weight(.medium)).frame(width:44,height:44).rbGlass(Circle(),interactive:true)
                }.accessibilityLabel("Back to Chats")
                Spacer()
                Button {s.sheet = .scenarios} label:{
                    Image(systemName:"ellipsis").font(.body.weight(.medium)).frame(width:44,height:44).rbGlass(Circle(),interactive:true)
                }.accessibilityLabel("Demo scenarios")
            }.foregroundStyle(.white).padding(.top,4)
        }
    }
    private var details: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                VStack(alignment:.leading,spacing:3) {
                    Text("Username").font(.footnote)
                    Text("@irisreed").font(.body).foregroundStyle(accent)
                }
                Spacer()
                Image(systemName:"qrcode").font(.title3).foregroundStyle(accent)
            }
            Divider()
            VStack(alignment:.leading,spacing:3) {
                Text("Bio").font(.footnote)
                RBChangingLabel(value:person.bio)
            }
        }.padding(.horizontal,16).padding(.vertical,13).rbCard()
    }
    private var settings: some View {
        ScrollView {
            VStack(spacing:14) {
                profileHeader
                if warning { caution }
                personalChannel
                details
                VStack(spacing:0) {
                    LabeledContent("Phone Number",value:person.label(.number)).frame(minHeight:48)
                    Divider()
                    LabeledContent("Chat Folders",value:person.label(.folders)).frame(minHeight:48)
                    Divider()
                    Button {s.showingArchive = true; section = 1} label:{
                        LabeledContent("Archived Chats",value:person.label(.archive)).frame(minHeight:48)
                    }.buttonStyle(.plain)
                }.padding(.horizontal,16).rbCard()
                Button("About Recovery Points"){s.openInfo()}.padding(.bottom,12)
            }.padding(.horizontal,16)
        }
        .background(alignment:.top) {
            ZStack {
                Color(uiColor:.systemGroupedBackground)
                LinearGradient(colors:[Color(red:0.22,green:0.2,blue:0.44),Color(red:0.16,green:0.13,blue:0.32),.clear],startPoint:.top,endPoint:UnitPoint(x:0.5,y:0.57))
                RadialGradient(colors:[Color.cyan.opacity(0.46),Color.blue.opacity(0.18),.clear],center:UnitPoint(x:0.31,y:0.12),startRadius:0,endRadius:227)
                RadialGradient(colors:[Color.pink.opacity(0.44),.clear],center:UnitPoint(x:0.8,y:0.2),startRadius:0,endRadius:200)
                RBStarDust().frame(height:316).frame(maxHeight:.infinity,alignment:.top)
            }.ignoresSafeArea()
        }.allowsHitTesting(!s.showingIncident)
    }
    @ViewBuilder private func panelView(_ sheet: Panel) -> some View {
        switch sheet {
        case .chat(let row):
            NavigationStack {
                VStack(spacing:18) {
                    RBPeerArt(key:row.avatar,side:80)
                    VStack(alignment:.leading, spacing:6) {
                        if !row.author.isEmpty { Text(row.author).font(.subheadline.bold()).foregroundStyle(accent) }
                        if !row.thumbnail.isEmpty {
                            RBFace(name:row.thumbnail,diameter:64)
                        }
                        Text(row.message)
                        Text(row.time).font(.caption).foregroundStyle(.secondary)
                    }.padding(16).rbCard()
                }.padding().navigationTitle(row.name).navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Done") {panel = nil} }
            }
        case .compose:
            NavigationStack {
                List(RBDialog.samples.filter { $0.folder == "Friends" }) { row in
                    Button {panel = .chat(row)} label: {
                        HStack {RBPeerArt(key:row.avatar,side:44); Text(row.name).foregroundStyle(.primary)}
                    }
                }.navigationTitle("New Message").navigationBarTitleDisplayMode(.inline)
                    .toolbar {Button("Cancel"){panel = nil}}
            }
        case .story:
            VStack(spacing:16) {
                RBFace(name:s.inbox.profile.photo,diameter:86)
                Text("My Stories").font(.title2.bold())
                Text("No stories in this demo").foregroundStyle(.secondary)
                Button("Done"){panel = nil}
            }
        case .proxy:
            VStack(spacing:16) {
                Image(uiImage:RBListGlyph.proxy.glyph).resizable().scaledToFit().frame(width:44,height:44).foregroundStyle(accent)
                Text("Connection").font(.title2.bold())
                Text("This demo works offline").foregroundStyle(.secondary)
                Button("Done"){panel = nil}
            }
        }
    }
}


@available(iOS 17, *)
private struct RBStarDust: View {
    var body: some View {
        Canvas { context,size in
            for i in 0..<90 {
                let x = CGFloat((i * 137 + 79) % 211) / 211 * size.width
                let y = CGFloat((i*i * 13 + 19*i + 41) % 277) / 277 * size.height
                let r = CGFloat(i % 5 == 0 ? 1.1 : 0.6)
                context.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2)),with:.color(.white.opacity(i%3 == 0 ? 0.43 : 0.2)))
            }
        }.allowsHitTesting(false)
    }
}

// Foreground and rear drops share a continuous phase. The demo paints its
// own collectibles, with no account, sticker or Metal dependencies.
@available(iOS 17, *)
private struct RBOrbitPortrait: View {
    let name: String
    let paused: Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var origin = Date()
    private static let gems = ["gift.fill","star.fill","heart.fill","moon.stars.fill","gift.fill","diamond.fill"]
    private static let tones:[Color] = [.pink,.orange,.red,.indigo,.mint,.purple]
    var body: some View {
        TimelineView(.animation(minimumInterval:1.0/60,paused:paused || reduced)) { tick in
            let time = reduced ? 0 : tick.date.timeIntervalSince(origin)
            ZStack {
                RBFace(name:name,diameter:114)
                    .overlay(Circle().strokeBorder(.white.opacity(0.28),lineWidth:1))
                    .shadow(color:.white.opacity(0.22),radius:19)
                    .id(name).transition(.opacity)
                ForEach(0..<6,id:\.self) { i in
                    let a = Double(i)*Double.pi/3 + 0.19 + time*Double.pi/6
                    let z = sin(a)
                    let scale = 0.79+0.21*z
                    jewel(i)
                        .scaleEffect(scale)
                        .rotationEffect(.degrees(cos(a*2)*9))
                        .opacity(0.73+0.26*z)
                        .offset(x:cos(a)*136,y:sin(a)*43 + cos(a)*13 + sin(3*a + time*Double.pi*5/12)*6)
                        .zIndex(z < 0 ? -1 : 1)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.accessibilityHidden(true)
    }
    private func jewel(_ i:Int)->some View {
        let c = Self.tones[i]
        return ZStack {
            Circle().fill(RadialGradient(colors:[.white.opacity(0.10),c.opacity(0.21),.white.opacity(0.34)],center:.center,startRadius:5,endRadius:22))
            Circle().strokeBorder(LinearGradient(colors:[.white.opacity(0.8),.clear,.white.opacity(0.56)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.7)
            Image(systemName:Self.gems[i]).font(.system(size:24,weight:.bold))
                .symbolRenderingMode(.palette).foregroundStyle(LinearGradient(colors:[.white,c.mixLight,c],startPoint:.top,endPoint:.bottomTrailing),Color.yellow)
                .shadow(color:c.opacity(0.78),radius:4,y:2)
            Capsule().fill(.white.opacity(0.87)).frame(width:9,height:2.7).rotationEffect(.degrees(-32)).offset(x:-9,y:-15)
            Circle().fill(.white.opacity(0.72)).frame(width:3,height:3).offset(x:10,y:13)
        }.frame(width:44,height:44)
    }
}


@MainActor private enum RWAsset {
    private static let encoded:[String:String] = [
        "identity": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KHByb2ZpbGUpPC9yZGY6bGk+CiAgICAgICAgPC9yZGY6QWx0PgogICAgICA8L2RjOnRpdGxlPgogICAgICA8ZGM6bGFuZ3VhZ2U+CiAgICAgICAgPHJkZjpCYWc+CiAgICAgICAgICA8cmRmOmxpPihlbik8L3JkZjpsaT4KICAgICAgICA8L3JkZjpCYWc+CiAgICAgIDwvZGM6bGFuZ3VhZ2U+CiAgICA8L3JkZjpEZXNjcmlwdGlvbj4KICAgIDxyZGY6RGVzY3JpcHRpb24geG1sbnM6cGRmdWFpZD0iaHR0cDovL3d3dy5haWltLm9yZy9wZGZ1YS9ucy9pZC8iPgogICAgICA8cGRmdWFpZDpwYXJ0PjE8L3BkZnVhaWQ6cGFydD4KICAgIDwvcmRmOkRlc2NyaXB0aW9uPgogIDwvcmRmOlJERj4KPC94OnhtcG1ldGE+Cjw/eHBhY2tldCBlbmQ9InciPz4KZW5kc3RyZWFtCmVuZG9iagoKMiAwIG9iagogIDcyNwplbmRvYmoKCjMgMCBvYmoKICA8PCAvTnVtcyBbIDAKICAgICAgICAgICAgIFtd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ICAgL1MgL0RvY3VtZW50CiAgICAgL1R5cGUgL1N0cnVjdEVsZW0KICA+PgplbmRvYmoKCjE0IDAgb2JqCiAgPDwgL1BhcmVudFRyZWVOZXh0S2V5IDEKICAgICAvUGFyZW50VHJlZSAzIDAgUgogICAgIC9LIFsgMTMgMCBSIF0KICAgICAvVHlwZSAvU3RydWN0VHJlZVJvb3QKICA+PgplbmRvYmoKCjE1IDAgb2JqCiAgPDwgL01hcmtJbmZvIDw8IC9NYXJrZWQgdHJ1ZSA+PgogICAgIC9NZXRhZGF0YSAxIDAgUgogICAgIC9WaWV3ZXJQcmVmZXJlbmNlcyA8PCAvRGlzcGxheURvY1RpdGxlIHRydWUgPj4KICAgICAvSW5mbyA8PCAvUHJvZHVjZXIgKEZpZ21hKQogICAgICAgICAgICAgIC9UaXRsZSAocHJvZmlsZSkKICAgICAgICAgICA+PgogICAgIC9TdHJ1Y3RUcmVlUm9vdCAxNCAwIFIKICAgICAvTGFuZyAoZW4pCiAgICAgL1BhZ2VzIDEwIDAgUgogICAgIC9UeXBlIC9DYXRhbG9nCiAgPj4KZW5kb2JqCgp4cmVmCjAgMTYKMDAwMDAwMDAwMCA2NTUzNSBmDQowMDAwMDAwMDE1IDAwMDAwIG4NCjAwMDAwMDA4NDAgMDAwMDAgbg0KMDAwMDAwMDg2MiAwMDAwMCBuDQowMDAwMDAwOTUwIDAwMDAwIG4NCjAwMDAwMDM2MzcgMDAwMDAgbg0KMDAwMDAwMzY2MCAwMDAwMCBuDQowMDAwMDAzNjk4IDAwMDAwIG4NCjAwMDAwMDM3NTAgMDAwMDAgbg0KMDAwMDAwNDk1NSAwMDAwMCBuDQowMDAwMDA0OTc4IDAwMDAwIG4NCjAwMDAwMDUwNTQgMDAwMDAgbg0KMDAwMDAwNTI2NSAwMDAwMCBuDQowMDAwMDA1MzU1IDAwMDAwIG4NCjAwMDAwMDU0NTIgMDAwMDAgbg0KMDAwMDAwNTU2OSAwMDAwMCBuDQp0cmFpbGVyCjw8IC9JRCBbICgyMTFcMDcyMjg1KSAoMjExXDA3MjI4NSkgXQogICAvUm9vdCAxNSAwIFIKICAgL1NpemUgMTYKPj4Kc3RhcnR4cmVmCjU4NTgKJSVFT0Y=",
        "plane": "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lfmvT8MFz6nPK0a0RupHrUfPjPmM3Xqx9MXwy4yX0+OFvyn+tveV0auffnf7vWdiycTwa9HrmT9K3qi+OfrW9m3nZOjk03dp76anit6rvj/2gf2h+2P0x5Hp7E/4T5WfjT93fAn88ngmbWbm3/eE8/sKZW5kc3RyZWFtCmVuZG9iago1IDAgb2JqClsgL0lDQ0Jhc2VkIDYgMCBSIF0KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9NZWRpYUJveCBbMCAwIDcyIDcyXSAvQ291bnQgMSAvS2lkcyBbIDEgMCBSIF0gPj4KZW5kb2JqCjcgMCBvYmoKPDwgL1R5cGUgL0NhdGFsb2cgL1BhZ2VzIDIgMCBSID4+CmVuZG9iago4IDAgb2JqCjw8IC9Qcm9kdWNlciAobWFjT1MgVmVyc2lvbiAxMi4xIFwoQnVpbGQgMjFDNTJcKSBRdWFydHogUERGQ29udGV4dCkgL0NyZWF0aW9uRGF0ZQooRDoyMDIxMTIyMzA4MzUyMFowMCcwMCcpIC9Nb2REYXRlIChEOjIwMjExMjIzMDgzNTIwWjAwJzAwJykgPj4KZW5kb2JqCnhyZWYKMCA5CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDg3MSAwMDAwMCBuIAowMDAwMDAzNzY2IDAwMDAwIG4gCjAwMDAwMDAwMjIgMDAwMDAgbiAKMDAwMDAwMDk1MSAwMDAwMCBuIAowMDAwMDAzNzMxIDAwMDAwIG4gCjAwMDAwMDEwMTkgMDAwMDAgbiAKMDAwMDAwMzg0NyAwMDAwMCBuIAowMDAwMDAzODk2IDAwMDAwIG4gCnRyYWlsZXIKPDwgL1NpemUgOSAvUm9vdCA3IDAgUiAvSW5mbyA4IDAgUiAvSUQgWyA8NmNjZjFiYWNhM2ZhOWQ2MzM5MjE1ZWI2MTgwODdjOTU+Cjw2Y2NmMWJhY2EzZmE5ZDYzMzkyMTVlYjYxODA4N2M5NT4gXSA+PgpzdGFydHhyZWYKNDA1NwolJUVPRgo=",
        "send": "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OCAwIG9iagogIDU5MgplbmRvYmoKCjkgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAzMC4wMDAwMDAgMzAuMDAwMDAwIF0KICAgICAvUmVzb3VyY2VzIDYgMCBSCiAgICAgL0NvbnRlbnRzIDcgMCBSCiAgICAgL1BhcmVudCAxMCAwIFIKICA+PgplbmRvYmoKCjEwIDAgb2JqCiAgPDwgL0tpZHMgWyA5IDAgUiBdCiAgICAgL0NvdW50IDEKICAgICAvVHlwZSAvUGFnZXMKICA+PgplbmRvYmoKCjExIDAgb2JqCiAgPDwgL1ZpZXdlclByZWZlcmVuY2VzIDEgMCBSCiAgICAgL0luZm8gMiAwIFIKICAgICAvTGFuZyAoZW4pCiAgICAgL1BhZ2VzIDEwIDAgUgogICAgIC9UeXBlIC9DYXRhbG9nCiAgPj4KZW5kb2JqCgp4cmVmCjAgMTIKMDAwMDAwMDAwMCA2NTUzNSBmDQowMDAwMDAwMDE1IDAwMDAwIG4NCjAwMDAwMDAwNjEgMDAwMDAgbg0KMDAwMDAwMDEyNCAwMDAwMCBuDQowMDAwMDAyODExIDAwMDAwIG4NCjAwMDAwMDI4MzQgMDAwMDAgbg0KMDAwMDAwMjg3MiAwMDAwMCBuDQowMDAwMDAyOTI0IDAwMDAwIG4NCjAwMDAwMDM2MDAgMDAwMDAgbg0KMDAwMDAwMzYyMiAwMDAwMCBuDQowMDAwMDAzNzk2IDAwMDAwIG4NCjAwMDAwMDM4NzEgMDAwMDAgbg0KdHJhaWxlcgo8PCAvSUQgWyAoMjIxXDA3MjMzNzMwKSAoMjIxXDA3MjMzNzMwKSBdCiAgIC9Sb290IDExIDAgUgogICAvU2l6ZSAxMgo+PgpzdGFydHhyZWYKMzk5NQolJUVPRg==",
        "bin": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KHRyYXNoYmluKTwvcmRmOmxpPgogICAgICAgIDwvcmRmOkFsdD4KICAgICAgPC9kYzp0aXRsZT4KICAgICAgPGRjOmxhbmd1YWdlPgogICAgICAgIDxyZGY6QmFnPgogICAgICAgICAgPHJkZjpsaT4oZW4pPC9yZGY6bGk+CiAgICAgICAgPC9yZGY6QmFnPgogICAgICA8L2RjOmxhbmd1YWdlPgogICAgPC9yZGY6RGVzY3JpcHRpb24+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHhtbG5zOnBkZnVhaWQ9Imh0dHA6Ly93d3cuYWlpbS5vcmcvcGRmdWEvbnMvaWQvIj4KICAgICAgPHBkZnVhaWQ6cGFydD4xPC9wZGZ1YWlkOnBhcnQ+CiAgICA8L3JkZjpEZXNjcmlwdGlvbj4KICA8L3JkZjpSREY+CjwveDp4bXBtZXRhPgo8P3hwYWNrZXQgZW5kPSJ3Ij8+CmVuZHN0cmVhbQplbmRvYmoKCjIgMCBvYmoKICA3MjgKZW5kb2JqCgozIDAgb2JqCiAgPDwgL051bXMgWyAwCiAgICAgICAgICAgICBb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NTU0CmVuZG9iagoKMTAgMCBvYmoKICA8PCAvS2lkcyBbIDExIDAgUiBdCiAgICAgL0NvdW50IDEKICAgICAvVHlwZSAvUGFnZXMKICA+PgplbmRvYmoKCjExIDAgb2JqCiAgPDwgL0Fubm90cyBbXQogICAgIC9QYXJlbnQgMTAgMCBSCiAgICAgL1Jlc291cmNlcyA3IDAgUgogICAgIC9NZWRpYUJveCBbIDAuMDAwMDAwIDAuMDAwMDAwIDMwLjAwMDAwMCAzMC4wMDAwMDAgXQogICAgIC9UeXBlIC9QYWdlCiAgICAgL1RhYnMgL1MKICAgICAvU3RydWN0UGFyZW50cyAwCiAgICAgL0NvbnRlbnRzIDggMCBSCiAgPj4KZW5kb2JqCgoxMiAwIG9iagogIDw8IC9QIDEzIDAgUgogICAgIC9TIC9QYXJ0CiAgICAgL1BnIDExIDAgUgogICAgIC9UeXBlIC9TdHJ1Y3RFbGVtCiAgPj4KZW5kb2JqCgoxMyAwIG9iagogIDw8IC9LIFsgMTIgMCBSIF0KICAgICAvUCAxNCAwIFIKICAgICAvUyAvRG9jdW1lbnQKICAgICAvVHlwZSAvU3RydWN0RWxlbQogID4+CmVuZG9iagoKMTQgMCBvYmoKICA8PCAvUGFyZW50VHJlZU5leHRLZXkgMQogICAgIC9QYXJlbnRUcmVlIDMgMCBSCiAgICAgL0sgWyAxMyAwIFIgXQogICAgIC9UeXBlIC9TdHJ1Y3RUcmVlUm9vdAogID4+CmVuZG9iagoKMTUgMCBvYmoKICA8PCAvTWFya0luZm8gPDwgL01hcmtlZCB0cnVlID4+CiAgICAgL01ldGFkYXRhIDEgMCBSCiAgICAgL1ZpZXdlclByZWZlcmVuY2VzIDw8IC9EaXNwbGF5RG9jVGl0bGUgdHJ1ZSA+PgogICAgIC9JbmZvIDw8IC9Qcm9kdWNlciAoRmlnbWEpCiAgICAgICAgICAgICAgL1RpdGxlICh0cmFzaGJpbikKICAgICAgICAgICA+PgogICAgIC9TdHJ1Y3RUcmVlUm9vdCAxNCAwIFIKICAgICAvTGFuZyAoZW4pCiAgICAgL1BhZ2VzIDEwIDAgUgogICAgIC9UeXBlIC9DYXRhbG9nCiAgPj4KZW5kb2JqCgp4cmVmCjAgMTYKMDAwMDAwMDAwMCA2NTUzNSBmDQowMDAwMDAwMDE1IDAwMDAwIG4NCjAwMDAwMDA4NDEgMDAwMDAgbg0KMDAwMDAwMDg2MyAwMDAwMCBuDQowMDAwMDAwOTUxIDAwMDAwIG4NCjAwMDAwMDM2MzggMDAwMDAgbg0KMDAwMDAwMzY2MSAwMDAwMCBuDQowMDAwMDAzNjk5IDAwMDAwIG4NCjAwMDAwMDM3NTEgMDAwMDAgbg0KMDAwMDAwNTM4OSAwMDAwMCBuDQowMDAwMDA1NDEyIDAwMDAwIG4NCjAwMDAwMDU0ODggMDAwMDAgbg0KMDAwMDAwNTY5OSAwMDAwMCBuDQowMDAwMDA1Nzg5IDAwMDAwIG4NCjAwMDAwMDU4ODYgMDAwMDAgbg0KMDAwMDAwNjAwMyAwMDAwMCBuDQp0cmFpbGVyCjw8IC9JRCBbICgyMzhcMDcyNTgpICgyMzhcMDcyNTgpIF0KICAgL1Jvb3QgMTUgMCBSCiAgIC9TaXplIDE2Cj4+CnN0YXJ0eHJlZgo2MjkzCiUlRU9G",
        "archiveDown": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvTGVuZ3RoIDMgMCBSID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgNC4zMzQ5NjEgNC44Mzk3MjIgY20KMS4wMDAwMDAgMS4wMDAwMDAgMS4wMDAwMDAgc2NuCjMuMTY1MDM2IDIwLjMzMDIyNSBtCjMuMDk2MzU4IDIwLjMzMDI0NCBsCjIuNjk4NzExIDIwLjMzMDQwNCAyLjQwNDA2MSAyMC4zMzA1MjQgMi4xNDUxMjEgMjAuMjc5MDE4IGMKMS4wODc5NDAgMjAuMDY4NzMxIDAuMjYxNTMwIDE5LjI0MjMyMSAwLjA1MTI0MyAxOC4xODUxNDEgYwotMC4wMDAyNjMgMTcuOTI2MjAxIC0wLjAwMDE0NCAxNy42MzE1NTAgMC4wMDAwMTggMTcuMjMzOTA0IGMKMC4wMDAwMzYgMTcuMTY1MjI2IGwKMC4wMDAwMTggMTcuMDk2NTQ2IGwKLTAuMDAwMTQ0IDE2LjY5ODkwMCAtMC4wMDAyNjMgMTYuNDA0MjQ5IDAuMDUxMjQzIDE2LjE0NTMwOSBjCjAuMTc2Mzg0IDE1LjUxNjE4NSAwLjUxOTcxOSAxNC45Njg3ODQgMS4wMDAwMzYgMTQuNTg0MzIyIGMKMS4wMDAwMzYgNy4wNjUyMjUgbAoxLjAwMDAzNiA3LjAzNTY4NSBsCjEuMDAwMDMxIDUuOTQwNTk4IDEuMDAwMDI4IDUuMDc4MDIxIDEuMDU2NzQxIDQuMzgzODgxIGMKMS4xMTQ1OTggMy42NzU3NDcgMS4yMzQ3NzYgMy4wODQ1NTMgMS41MDg0OTEgMi41NDczNTkgYwoxLjk1NTc0MCAxLjY2OTU4MiAyLjY2OTM5NCAwLjk1NTkyOSAzLjU0NzE3MCAwLjUwODY3OCBjCjQuMDg0MzY1IDAuMjM0OTY2IDQuNjc1NTU5IDAuMTE0Nzg4IDUuMzgzNjkyIDAuMDU2OTMxIGMKNi4wNzc4MDUgMC4wMDAyMTcgNi45NDAzNDIgMC4wMDAyMjEgOC4wMzUzNzYgMC4wMDAyMjUgYwo4LjAzNTQyMSAwLjAwMDIyNSBsCjguMDM1NDY3IDAuMDAwMjI1IGwKOC4wMzU1MTMgMC4wMDAyMjUgbAo4LjA2NTAzNSAwLjAwMDIyNSBsCjEzLjI2NTAzOCAwLjAwMDIyNSBsCjEzLjI5NDU2MCAwLjAwMDIyNSBsCjEzLjI5NDYwNiAwLjAwMDIyNSBsCjEzLjI5NDY1MiAwLjAwMDIyNSBsCjEzLjI5NDY5OCAwLjAwMDIyNSBsCjE0LjM4OTczMyAwLjAwMDIyMSAxNS4yNTIyNzAgMC4wMDAyMTcgMTUuOTQ2Mzg2IDAuMDU2OTMxIGMKMTYuNjU0NTIwIDAuMTE0Nzg4IDE3LjI0NTcxNiAwLjIzNDk2NiAxNy43ODI5MDkgMC41MDg2ODAgYwoxOC42NjA2ODYgMC45NTU5MjkgMTkuMzc0MzQwIDEuNjY5NTg0IDE5LjgyMTU5MCAyLjU0NzM2MSBjCjIwLjA5NTMwMyAzLjA4NDU1NyAyMC4yMTU0ODEgMy42NzU3NTEgMjAuMjczMzM4IDQuMzgzODgzIGMKMjAuMzMwMDUxIDUuMDc4MDQ1IDIwLjMzMDA0OCA1Ljk0MDY1NiAyMC4zMzAwNDAgNy4wMzU3OTIgYwoyMC4zMzAwNDAgNy4wNjUyMzAgbAoyMC4zMzAwMzYgMTQuNTg0MzIyIGwKMjAuODEwMzUyIDE0Ljk2ODc4NCAyMS4xNTM2ODggMTUuNTE2MTg0IDIxLjI3ODgyOCAxNi4xNDUzMDkgYwoyMS4zMzAzMzggMTYuNDA0MjU1IDIxLjMzMDIxOSAxNi42OTg5MTQgMjEuMzMwMDU1IDE3LjA5NjU3MyBjCjIxLjMzMDAzNiAxNy4xNjUyMjYgbAoyMS4zMzAwNTUgMTcuMjMzODc3IGwKMjEuMzMwMjE5IDE3LjYzMTUzOCAyMS4zMzAzMzggMTcuOTI2MTk1IDIxLjI3ODgyOCAxOC4xODUxNDEgYwoyMS4wNjg1NDIgMTkuMjQyMzIxIDIwLjI0MjEzNCAyMC4wNjg3MzEgMTkuMTg0OTUyIDIwLjI3OTAxOCBjCjE4LjkyNjAxMCAyMC4zMzA1MjQgMTguNjMxMzYzIDIwLjMzMDQwNCAxOC4yMzM3MTUgMjAuMzMwMjQ0IGMKMTguMTY1MDM1IDIwLjMzMDIyNSBsCjMuMTY1MDM2IDIwLjMzMDIyNSBsCmgKMTkuMDAwMDM2IDE0LjAyMzQ4NCBtCjE4Ljc4NTIwNiAxMy45OTk5ODMgMTguNTQwMDE4IDE0LjAwMDA4MiAxOC4yMzM3MTkgMTQuMDAwMjA3IGMKMTguMTY1MDM1IDE0LjAwMDIyNSBsCjMuMTY1MDM2IDE0LjAwMDIyNSBsCjMuMDk2MzU2IDE0LjAwMDIwNyBsCjIuNzkwMDU1IDE0LjAwMDA4MiAyLjU0NDg2NiAxMy45OTk5ODMgMi4zMzAwMzYgMTQuMDIzNDg0IGMKMi4zMzAwMzYgNy4wNjUyMjUgbAoyLjMzMDAzNiA1LjkzNDE0NyAyLjMzMDU1NCA1LjEyNTgzMyAyLjM4MjMyNCA0LjQ5MjE4NSBjCjIuNDMzNDYxIDMuODY2MzAxIDIuNTMxMjcwIDMuNDY5NjIwIDIuNjkzNTMwIDMuMTUxMTY3IGMKMy4wMTMyNjcgMi41MjM2NDcgMy41MjM0NTcgMi4wMTM0NTYgNC4xNTA5NzggMS42OTM3MTggYwo0LjQ2OTQzMCAxLjUzMTQ2MCA0Ljg2NjExMiAxLjQzMzY1MSA1LjQ5MTk5NiAxLjM4MjUxMyBjCjYuMTI1NjQzIDEuMzMwNzQyIDYuOTMzOTU4IDEuMzMwMjI1IDguMDY1MDM1IDEuMzMwMjI1IGMKMTMuMjY1MDM4IDEuMzMwMjI1IGwKMTQuMzk2MTE3IDEuMzMwMjI1IDE1LjIwNDQzMyAxLjMzMDc0MiAxNS44MzgwODIgMS4zODI1MTMgYwoxNi40NjM5NjYgMS40MzM2NTEgMTYuODYwNjQ5IDEuNTMxNDYwIDE3LjE3OTEwMiAxLjY5MzcxOCBjCjE3LjgwNjYyMiAyLjAxMzQ1NiAxOC4zMTY4MTQgMi41MjM2NDcgMTguNjM2NTUxIDMuMTUxMTY5IGMKMTguNzk4ODA5IDMuNDY5NjIwIDE4Ljg5NjYxOCAzLjg2NjMwMiAxOC45NDc3NTQgNC40OTIxODggYwoxOC45OTk1MjcgNS4xMjU4MzUgMTkuMDAwMDQyIDUuOTM0MTUxIDE5LjAwMDA0MiA3LjA2NTIyOSBjCjE5LjAwMDAzNiAxNC4wMjM0ODQgbApoCjIuNDA0NTkxIDE4Ljk3NDU3MyBtCjIuNTE3MzU3IDE4Ljk5NzAwNCAyLjY2ODUwNyAxOS4wMDAyMjUgMy4xNjUwMzYgMTkuMDAwMjI1IGMKMTguMTY1MDM1IDE5LjAwMDIyNSBsCjE4LjY2MTU2NCAxOS4wMDAyMjUgMTguODEyNzE0IDE4Ljk5NzAwNCAxOC45MjU0ODAgMTguOTc0NTczIGMKMTkuNDU1MDYzIDE4Ljg2OTIzMiAxOS44NjkwNDUgMTguNDU1MjUyIDE5Ljk3NDM4NCAxNy45MjU2NzEgYwoxOS45OTY4MTUgMTcuODEyOTA0IDIwLjAwMDAzNCAxNy42NjE3NTUgMjAuMDAwMDM0IDE3LjE2NTIyNiBjCjIwLjAwMDAzNCAxNi42Njg2OTUgMTkuOTk2ODE1IDE2LjUxNzU0NiAxOS45NzQzODQgMTYuNDA0Nzc5IGMKMTkuODY5MDQ1IDE1Ljg3NTE5NyAxOS40NTUwNjMgMTUuNDYxMjE3IDE4LjkyNTQ4MCAxNS4zNTU4NzcgYwoxOC44MTI3MTQgMTUuMzMzNDQ3IDE4LjY2MTU2NCAxNS4zMzAyMjUgMTguMTY1MDM1IDE1LjMzMDIyNSBjCjMuMTY1MDM2IDE1LjMzMDIyNSBsCjIuNjY4NTA3IDE1LjMzMDIyNSAyLjUxNzM1NyAxNS4zMzM0NDcgMi40MDQ1OTEgMTUuMzU1ODc3IGMKMS44NzUwMDkgMTUuNDYxMjE3IDEuNDYxMDI4IDE1Ljg3NTE5NyAxLjM1NTY4OCAxNi40MDQ3NzkgYwoxLjMzMzI1NyAxNi41MTc1NDYgMS4zMzAwMzYgMTYuNjY4Njk1IDEuMzMwMDM2IDE3LjE2NTIyNiBjCjEuMzMwMDM2IDE3LjY2MTc1NSAxLjMzMzI1NyAxNy44MTI5MDQgMS4zNTU2ODggMTcuOTI1NjcxIGMKMS40NjEwMjggMTguNDU1MjUyIDEuODc1MDA5IDE4Ljg2OTIzMiAyLjQwNDU5MSAxOC45NzQ1NzMgYwpoCjEwLjY2NTAzNiAxMS44MjUyODEgbQoxMS4wMzIzMDYgMTEuODI1MjgxIDExLjMzMDAzNiAxMS41Mjc1NTEgMTEuMzMwMDM2IDExLjE2MDI4MSBjCjExLjMzMDAzNiA1Ljc2NTczNCBsCjE0LjE5NDgxMCA4LjYzMDUwOCBsCjE0LjQ1NDUwOSA4Ljg5MDIwNyAxNC44NzU1NjQgOC44OTAyMDcgMTUuMTM1MjYyIDguNjMwNTA4IGMKMTUuMzk0OTYwIDguMzcwODEwIDE1LjM5NDk2MCA3Ljk0OTc1NSAxNS4xMzUyNjIgNy42OTAwNTYgYwoxMS4xMzUyNjIgMy42OTAwNTYgbAoxMC44NzU1NjQgMy40MzAzNTcgMTAuNDU0NTA5IDMuNDMwMzU3IDEwLjE5NDgxMSAzLjY5MDA1NiBjCjYuMTk0ODEwIDcuNjkwMDU2IGwKNS45MzUxMTEgNy45NDk3NTUgNS45MzUxMTEgOC4zNzA4MTAgNi4xOTQ4MTAgOC42MzA1MDggYwo2LjQ1NDUwOSA4Ljg5MDIwNyA2Ljg3NTU2NCA4Ljg5MDIwNyA3LjEzNTI2MiA4LjYzMDUwOCBjCjEwLjAwMDAzNiA1Ljc2NTczNCBsCjEwLjAwMDAzNiAxMS4xNjAyODEgbAoxMC4wMDAwMzYgMTEuNTI3NTUxIDEwLjI5Nzc2NyAxMS44MjUyODEgMTAuNjY1MDM2IDExLjgyNTI4MSBjCmgKZioKbgpRCgplbmRzdHJlYW0KZW5kb2JqCgozIDAgb2JqCiAgMzk1MwplbmRvYmoKCjQgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAzMC4wMDAwMDAgMzAuMDAwMDAwIF0KICAgICAvUmVzb3VyY2VzIDEgMCBSCiAgICAgL0NvbnRlbnRzIDIgMCBSCiAgICAgL1BhcmVudCA1IDAgUgogID4+CmVuZG9iagoKNSAwIG9iagogIDw8IC9LaWRzIFsgNCAwIFIgXQogICAgIC9Db3VudCAxCiAgICAgL1R5cGUgL1BhZ2VzCiAgPj4KZW5kb2JqCgo2IDAgb2JqCiAgPDwgL1BhZ2VzIDUgMCBSCiAgICAgL1R5cGUgL0NhdGFsb2cKICA+PgplbmRvYmoKCnhyZWYKMCA3CjAwMDAwMDAwMDAgNjU1MzUgZgowMDAwMDAwMDEwIDAwMDAwIG4KMDAwMDAwMDAzNCAwMDAwMCBuCjAwMDAwMDQwNDMgMDAwMDAgbgowMDAwMDA0MDY2IDAwMDAwIG4KMDAwMDAwNDIzOSAwMDAwMCBuCjAwMDAwMDQzMTMgMDAwMDAgbgp0cmFpbGVyCjw8IC9JRCBbIChzb21lKSAoaWQpIF0KICAgL1Jvb3QgNiAwIFIKICAgL1NpemUgNwo+PgpzdGFydHhyZWYKNDM3MgolJUVPRg==",
        "mac": "JVBERi0xLjQKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAzMCAzMF0gL1Jlc291cmNlcyA8PCAvRXh0R1N0YXRlIDw8IC9HMCA8PCAvVHlwZSAvRXh0R1N0YXRlIC9jYSAxID4+IC9HMSA8PCAvVHlwZSAvRXh0R1N0YXRlIC9jYSAwLjMgPj4gPj4gPj4gL0dyb3VwIDw8IC9UeXBlIC9Hcm91cCAvUyAvVHJhbnNwYXJlbmN5IC9DUyAvRGV2aWNlUkdCIC9JIHRydWUgPj4gL0NvbnRlbnRzIDQgMCBSID4+CmVuZG9iago0IDAgb2JqCjw8IC9MZW5ndGggMTE5NCA+PgpzdHJlYW0KMSAwIDAgLTEgMCAzMCBjbQoxIDEgMSByZwovRzAgZ3MKMjEuMjc2IDggbQoyMy44NTYgOCAyNC4zMzMgOC40NzcgMjQuMzMzIDExLjA1NyBjCjI0LjMzMyAxOS40OSBsCjI0LjMzMyAxOS45MiAyNC4yNTQgMjAgMjMuODI0IDIwIGMKNi4xNzYgMjAgbAo1Ljc0NiAyMCA1LjY2NyAxOS45MiA1LjY2NyAxOS40OSBjCjUuNjY3IDExLjA1NyBsCjUuNjY3IDguNDc3IDYuMTQ0IDggOC43MjQgOCBjCmgKMjEuOTgxIDkuMzMzIG0KMjIuODQxIDkuMzMzIDIzIDkuNDkyIDIzIDEwLjM1MiBjCjIzIDE4LjY2NyBsCjIzIDE4LjY2NyBsCjcgMTguNjY3IGwKNyAxOC42NjcgbAo3IDEwLjM1MiBsCjcgOS40OTIgNy4xNTkgOS4zMzMgOC4wMTkgOS4zMzMgYwpoCmYqCi9HMSBncwoyMS45ODEgOS4zMzMgbQoyMi44NDEgOS4zMzMgMjMgOS40OTIgMjMgMTAuMzUyIGMKMjMgMTguNjY3IGwKMjMgMTguNjY3IGwKNyAxOC42NjcgbAo3IDE4LjY2NyBsCjcgMTAuMzUyIGwKNyA5LjQ5MiA3LjE1OSA5LjMzMyA4LjAxOSA5LjMzMyBjCmgKZioKL0cwIGdzCjE1LjgzMyAxMCBtCjE2LjEwOSAxMCAxNi4zMzMgMTAuMjI0IDE2LjMzMyAxMC41IGMKMTYuMzMzIDEwLjUgbAoxNi4zMzMgMTAuNzc2IDE2LjEwOSAxMSAxNS44MzMgMTEgYwoxNC4xNjcgMTEgbAoxMy44OTEgMTEgMTMuNjY3IDEwLjc3NiAxMy42NjcgMTAuNSBjCjEzLjY2NyAxMC41IGwKMTMuNjY3IDEwLjIyNCAxMy44OTEgMTAgMTQuMTY3IDEwIGMKaApmCi9HMCBncwozLjY2NyAyMC41IG0KMy42NjcgMjAuNDA4IDMuNzQxIDIwLjMzMyAzLjgzMyAyMC4zMzMgYwoxMy4yMjYgMjAuMzMzIGwKMTMuMjkzIDIwLjMzMyAxMy4zNTYgMjAuMzY3IDEzLjM5MyAyMC40MjIgYwoxMy42MDEgMjAuNzM1IGwKMTMuNjQyIDIwLjc5NyAxMy43MTEgMjAuODMzIDEzLjc4NCAyMC44MzMgYwoxNi4yMTYgMjAuODMzIGwKMTYuMjg5IDIwLjgzMyAxNi4zNTggMjAuNzk3IDE2LjM5OSAyMC43MzUgYwoxNi42MDcgMjAuNDIyIGwKMTYuNjQ0IDIwLjM2NyAxNi43MDcgMjAuMzMzIDE2Ljc3NCAyMC4zMzMgYwoyNi4xNjcgMjAuMzMzIGwKMjYuMjU5IDIwLjMzMyAyNi4zMzMgMjAuNDA4IDI2LjMzMyAyMC41IGMKMjYuMzMzIDIxLjI1IGwKMjYuMzMzIDIxLjY2NCAyNS45OTggMjIgMjUuNTgzIDIyIGMKNC40MTcgMjIgbAo0LjAwMiAyMiAzLjY2NyAyMS42NjQgMy42NjcgMjEuMjUgYwpoCmYqCmVuZHN0cmVhbQplbmRvYmoKeHJlZgowIDUKMDAwMDAwMDAwMCA2NTUzNSBmIAowMDAwMDAwMDA5IDAwMDAwIG4gCjAwMDAwMDAwNTggMDAwMDAgbiAKMDAwMDAwMDExNSAwMDAwMCBuIAowMDAwMDAwMzY4IDAwMDAwIG4gCnRyYWlsZXIKPDwgL1NpemUgNSAvUm9vdCAxIDAgUiA+PgpzdGFydHhyZWYKMTYxNAolJUVPRgo=",
        "ipad": "JVBERi0xLjQKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAzMCAzMF0gL1Jlc291cmNlcyA8PCAvRXh0R1N0YXRlIDw8IC9HMCA8PCAvVHlwZSAvRXh0R1N0YXRlIC9jYSAxID4+IC9HMSA8PCAvVHlwZSAvRXh0R1N0YXRlIC9jYSAwLjMgPj4gPj4gPj4gL0dyb3VwIDw8IC9UeXBlIC9Hcm91cCAvUyAvVHJhbnNwYXJlbmN5IC9DUyAvRGV2aWNlUkdCIC9JIHRydWUgPj4gL0NvbnRlbnRzIDQgMCBSID4+CmVuZG9iago0IDAgb2JqCjw8IC9MZW5ndGggOTQyID4+CnN0cmVhbQoxIDAgMCAtMSAwIDMwIGNtCjEgMSAxIHJnCi9HMCBncwoyMS42MDkgOC42NjcgbQoyNC4xODkgOC42NjcgMjQuNjY3IDkuMTQ0IDI0LjY2NyAxMS43MjQgYwoyNC42NjcgMTkuNjA5IGwKMjQuNjY3IDIyLjE4OSAyNC4xODkgMjIuNjY3IDIxLjYwOSAyMi42NjcgYwo4LjM5MSAyMi42NjcgbAo1LjgxMSAyMi42NjcgNS4zMzMgMjIuMTg5IDUuMzMzIDE5LjYwOSBjCjUuMzMzIDExLjcyNCBsCjUuMzMzIDkuMTQ0IDUuODExIDguNjY3IDguMzkxIDguNjY3IGMKaAoyMi4zMTQgMTAgbQoyMy4xNzQgMTAgMjMuMzMzIDEwLjE1OSAyMy4zMzMgMTEuMDE5IGMKMjMuMzMzIDIwLjMxNCBsCjIzLjMzMyAyMS4xNzQgMjMuMTc0IDIxLjMzMyAyMi4zMTQgMjEuMzMzIGMKNy42ODYgMjEuMzMzIGwKNi44MjYgMjEuMzMzIDYuNjY3IDIxLjE3NCA2LjY2NyAyMC4zMTQgYwo2LjY2NyAxMS4wMTkgbAo2LjY2NyAxMC4xNTkgNi44MjYgMTAgNy42ODYgMTAgYwpoCmYqCi9HMSBncwoyMi4zMTQgMTAgbQoyMy4xNzQgMTAgMjMuMzMzIDEwLjE1OSAyMy4zMzMgMTEuMDE5IGMKMjMuMzMzIDIwLjMxNCBsCjIzLjMzMyAyMS4xNzQgMjMuMTc0IDIxLjMzMyAyMi4zMTQgMjEuMzMzIGMKNy42ODYgMjEuMzMzIGwKNi44MjYgMjEuMzMzIDYuNjY3IDIxLjE3NCA2LjY2NyAyMC4zMTQgYwo2LjY2NyAxMS4wMTkgbAo2LjY2NyAxMC4xNTkgNi44MjYgMTAgNy42ODYgMTAgYwpoCmYqCi9HMCBncwo5LjQ3OSA3LjY0NCBtCjkuMzM2IDcuNjAxIDkuMzM2IDcuMzk5IDkuNDc5IDcuMzU2IGMKMTAuNjQ2IDcuMDA2IGwKMTAuNjYgNy4wMDIgMTAuNjc0IDcgMTAuNjg5IDcgYwoyMC41MSA3IGwKMjAuNzgxIDcgMjEgNy4yMTkgMjEgNy40OSBjCjIxIDcuNTEgbAoyMSA3Ljc4MSAyMC43ODEgOCAyMC41MSA4IGMKMTAuNjg5IDggbAoxMC42NzQgOCAxMC42NiA3Ljk5OCAxMC42NDYgNy45OTQgYwpoCmYKZW5kc3RyZWFtCmVuZG9iagp4cmVmCjAgNQowMDAwMDAwMDAwIDY1NTM1IGYgCjAwMDAwMDAwMDkgMDAwMDAgbiAKMDAwMDAwMDA1OCAwMDAwMCBuIAowMDAwMDAwMTE1IDAwMDAwIG4gCjAwMDAwMDAzNjggMDAwMDAgbiAKdHJhaWxlcgo8PCAvU2l6ZSA1IC9Sb290IDEgMCBSID4+CnN0YXJ0eHJlZgoxMzYxCiUlRU9GCg==",
        "iphone": "JVBERi0xLjQKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyAvUGFnZXMgMiAwIFIgPj4KZW5kb2JqCjIgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9LaWRzIFszIDAgUl0gL0NvdW50IDEgPj4KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2UgL1BhcmVudCAyIDAgUiAvTWVkaWFCb3ggWzAgMCAzMCAzMF0gL1Jlc291cmNlcyA8PCAvRXh0R1N0YXRlIDw8IC9HMCA8PCAvVHlwZSAvRXh0R1N0YXRlIC9jYSAxID4+IC9HMSA8PCAvVHlwZSAvRXh0R1N0YXRlIC9jYSAwLjMgPj4gPj4gPj4gL0dyb3VwIDw8IC9UeXBlIC9Hcm91cCAvUyAvVHJhbnNwYXJlbmN5IC9DUyAvRGV2aWNlUkdCIC9JIHRydWUgPj4gL0NvbnRlbnRzIDQgMCBSID4+CmVuZG9iago0IDAgb2JqCjw8IC9MZW5ndGggMTE5NSA+PgpzdHJlYW0KMSAwIDAgLTEgMCAzMCBjbQoxIDEgMSByZwovRzAgZ3MKMTUuNzQ3IDQuNjY3IG0KMTkuNjE3IDQuNjY3IDIwLjMzMyA1LjM4MyAyMC4zMzMgOS4yNTMgYwoyMC4zMzMgMjAuNzQ3IGwKMjAuMzMzIDI0LjYxNyAxOS42MTcgMjUuMzMzIDE1Ljc0NyAyNS4zMzMgYwoxNC4yNTMgMjUuMzMzIGwKMTAuMzgzIDI1LjMzMyA5LjY2NyAyNC42MTcgOS42NjcgMjAuNzQ3IGMKOS42NjcgOS4yNTMgbAo5LjY2NyA1LjM4MyAxMC4zODMgNC42NjcgMTQuMjUzIDQuNjY3IGMKaAoxNi40NTIgMTEuNSBtCjE4LjYwMiAxMS41IDE5IDExLjg5OCAxOSAxNC4wNDggYwoxOSAyMS40NTIgbAoxOSAyMy42MDIgMTguNjAyIDI0IDE2LjQ1MiAyNCBjCjEzLjU0OCAyNCBsCjExLjM5OCAyNCAxMSAyMy42MDIgMTEgMjEuNDUyIGMKMTEgMTQuMDQ4IGwKMTEgMTEuODk4IDExLjM5OCAxMS41IDEzLjU0OCAxMS41IGMKaAoxMi4zMzMgNi4xMzMgbQoxMi44ODYgNi4xMzMgMTMuMzMzIDYuNTgxIDEzLjMzMyA3LjEzMyBjCjEzLjMzMyA3LjY4NiAxMi44ODYgOC4xMzMgMTIuMzMzIDguMTMzIGMKMTEuNzgxIDguMTMzIDExLjMzMyA3LjY4NiAxMS4zMzMgNy4xMzMgYwoxMS4zMzMgNi41ODEgMTEuNzgxIDYuMTMzIDEyLjMzMyA2LjEzMyBjCmgKMTIuMzMzIDguNTMzIG0KMTIuODg2IDguNTMzIDEzLjMzMyA4Ljk4MSAxMy4zMzMgOS41MzMgYwoxMy4zMzMgMTAuMDg2IDEyLjg4NiAxMC41MzMgMTIuMzMzIDEwLjUzMyBjCjExLjc4MSAxMC41MzMgMTEuMzMzIDEwLjA4NiAxMS4zMzMgOS41MzMgYwoxMS4zMzMgOC45ODEgMTEuNzgxIDguNTMzIDEyLjMzMyA4LjUzMyBjCmgKMTQuNzMzIDcuMzMzIG0KMTUuMjg2IDcuMzMzIDE1LjczMyA3Ljc4MSAxNS43MzMgOC4zMzMgYwoxNS43MzMgOC44ODYgMTUuMjg2IDkuMzMzIDE0LjczMyA5LjMzMyBjCjE0LjE4MSA5LjMzMyAxMy43MzMgOC44ODYgMTMuNzMzIDguMzMzIGMKMTMuNzMzIDcuNzgxIDE0LjE4MSA3LjMzMyAxNC43MzMgNy4zMzMgYwpoCmYqCi9HMSBncwoxNi40NTIgMTEuNSBtCjE4LjYwMiAxMS41IDE5IDExLjg5OCAxOSAxNC4wNDggYwoxOSAyMS40NTIgbAoxOSAyMy42MDIgMTguNjAyIDI0IDE2LjQ1MiAyNCBjCjEzLjU0OCAyNCBsCjExLjM5OCAyNCAxMSAyMy42MDIgMTEgMjEuNDUyIGMKMTEgMTQuMDQ4IGwKMTEgMTEuODk4IDExLjM5OCAxMS41IDEzLjU0OCAxMS41IGMKaApmKgplbmRzdHJlYW0KZW5kb2JqCnhyZWYKMCA1CjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMDAwOSAwMDAwMCBuIAowMDAwMDAwMDU4IDAwMDAwIG4gCjAwMDAwMDAxMTUgMDAwMDAgbiAKMDAwMDAwMDM2OCAwMDAwMCBuIAp0cmFpbGVyCjw8IC9TaXplIDUgL1Jvb3QgMSAwIFIgPj4Kc3RhcnR4cmVmCjE2MTUKJSVFT0YK",
        "pc": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KHdpbmRvd3MpPC9yZGY6bGk+CiAgICAgICAgPC9yZGY6QWx0PgogICAgICA8L2RjOnRpdGxlPgogICAgICA8ZGM6bGFuZ3VhZ2U+CiAgICAgICAgPHJkZjpCYWc+CiAgICAgICAgICA8cmRmOmxpPihlbik8L3JkZjpsaT4KICAgICAgICA8L3JkZjpCYWc+CiAgICAgIDwvZGM6bGFuZ3VhZ2U+CiAgICA8L3JkZjpEZXNjcmlwdGlvbj4KICAgIDxyZGY6RGVzY3JpcHRpb24geG1sbnM6cGRmdWFpZD0iaHR0cDovL3d3dy5haWltLm9yZy9wZGZ1YS9ucy9pZC8iPgogICAgICA8cGRmdWFpZDpwYXJ0PjE8L3BkZnVhaWQ6cGFydD4KICAgIDwvcmRmOkRlc2NyaXB0aW9uPgogIDwvcmRmOlJERj4KPC94OnhtcG1ldGE+Cjw/eHBhY2tldCBlbmQ9InciPz4KZW5kc3RyZWFtCmVuZG9iagoKMiAwIG9iagogIDcyNwplbmRvYmoKCjMgMCBvYmoKICA8PCAvTnVtcyBbIDAKICAgICAgICAgICAgIFtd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dWUgPj4KICAgICAvTWV0YWRhdGEgMSAwIFIKICAgICAvVmlld2VyUHJlZmVyZW5jZXMgPDwgL0Rpc3BsYXlEb2NUaXRsZSB0cnVlID4+CiAgICAgL0luZm8gPDwgL1Byb2R1Y2VyIChGaWdtYSkKICAgICAgICAgICAgICAvVGl0bGUgKHdpbmRvd3MpCiAgICAgICAgICAgPj4KICAgICAvU3RydWN0VHJlZVJvb3QgMTQgMCBSCiAgICAgL0xhbmcgKGVuKQogICAgIC9QYWdlcyAxMCAwIFIKICAgICAvVHlwZSAvQ2F0YWxvZwogID4+CmVuZG9iagoKeHJlZgowIDE2CjAwMDAwMDAwMDAgNjU1MzUgZg0KMDAwMDAwMDAxNSAwMDAwMCBuDQowMDAwMDAwODQwIDAwMDAwIG4NCjAwMDAwMDA4NjIgMDAwMDAgbg0KMDAwMDAwMDk1MCAwMDAwMCBuDQowMDAwMDAzNjM3IDAwMDAwIG4NCjAwMDAwMDM2NjAgMDAwMDAgbg0KMDAwMDAwMzY5OCAwMDAwMCBuDQowMDAwMDAzNzUwIDAwMDAwIG4NCjAwMDAwMDQ3NTAgMDAwMDAgbg0KMDAwMDAwNDc3MiAwMDAwMCBuDQowMDAwMDA0ODQ4IDAwMDAwIG4NCjAwMDAwMDUwNTkgMDAwMDAgbg0KMDAwMDAwNTE0OSAwMDAwMCBuDQowMDAwMDA1MjQ2IDAwMDAwIG4NCjAwMDAwMDUzNjMgMDAwMDAgbg0KdHJhaWxlcgo8PCAvSUQgWyAoMjQyXDA3MjE0MSkgKDI0MlwwNzIxNDEpIF0KICAgL1Jvb3QgMTUgMCBSCiAgIC9TaXplIDE2Cj4+CnN0YXJ0eHJlZgo1NjUyCiUlRU9G",
        "eye": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvRmlsdGVyIC9GbGF0ZURlY29kZQogICAgIC9MZW5ndGggMyAwIFIKICA+PgpzdHJlYW0KeAFlk81qHTEMhfd+ilkX6lj/1rYtdN32EYaUFJpACfT5czyZsQdyV77fyNLRkfzw7fH/n/3x5/cv29df5WH921/Lv0K1Hb+tXYfP8zS/SfXGJrlFFbHWZdufywz7eHjdXwpRlQwPpLEqnGm+PRcce9MmN0g1WFV5w42mns2RSKklUFYK74x6BbKIukVsvSpzsg+lJNazQxcypApuijl337x6kDbCTapO7mmbVmTXsM0qS1rOXlVH8VPuYrga1czC7pQJorpD3czHXFWymdzLAqYQi17qeMQlSVK/ekA2hiO43K9eeVyFE9FGY5B1eGIbpChpCtiybopebC9P6FgzpekoAwVd4TzXUGPNjeBah0cGsc2gDLmlJn64fcs4GWxwXIYefJ+UYYi1lhjlmRDNUOX0hpbPwmNwgF0bkwNGKjZp+zvgETngEXlCGwNtgNTYDc4CMVQHTIQjY02AhDxxFdvYTeJwDBoa3BPMVrsopg3RXZpQYMNOb27dXWjHSqYb9C3G1Xs3Gnty5aoao4mr5OgLHQSaFrBD2UjAncLyko+CHwZxjAeVMoZwOd4TJD4XOBu9h9uCGGrwEYeFDXGsy0JRHbIRBSUTYhTNHI9nDOpMh2roakTidNbF6WR7SSy2JUxfMGrz97iZb6Jb3cmmvJlr9TBrTnRYoBee+WDBhNjM1smxWwIBeCo+Htt73Mo40WgCC2p4WJP1K2rmmmSW3MtkieFTD8LhzITez7BVcTG4PqUtujqY+Ra6lX0qvz+Vl/KjvAFyAhnpCmVuZHN0cmVhbQplbmRvYmoKCjMgMCBvYmoKICA1ODUKZW5kb2JqCgo0IDAgb2JqCiAgPDwgL0Fubm90cyBbXQogICAgIC9UeXBlIC9QYWdlCiAgICAgL01lZGlhQm94IFsgMC4wMDAwMDAgMC4wMDAwMDAgMzAuMDAwMDAwIDMwLjAwMDAwMCBdCiAgICAgL1Jlc291cmNlcyAxIDAgUgogICAgIC9Db250ZW50cyAyIDAgUgogICAgIC9QYXJlbnQgNSAwIFIKICA+PgplbmRvYmoKCjUgMCBvYmoKICA8PCAvS2lkcyBbIDQgMCBSIF0KICAgICAvQ291bnQgMQogICAgIC9UeXBlIC9QYWdlcwogID4+CmVuZG9iagoKNiAwIG9iagogIDw8IC9QYWdlcyA1IDAgUgogICAgIC9UeXBlIC9DYXRhbG9nCiAgPj4KZW5kb2JqCgp4cmVmCjAgNwowMDAwMDAwMDAwIDY1NTM1IGYKMDAwMDAwMDAxMCAwMDAwMCBuCjAwMDAwMDAwMzQgMDAwMDAgbgowMDAwMDAwNzAzIDAwMDAwIG4KMDAwMDAwMDcyNSAwMDAwMCBuCjAwMDAwMDA4OTggMDAwMDAgbgowMDAwMDAwOTcyIDAwMDAwIG4KdHJhaWxlcgo8PCAvSUQgWyAoc29tZSkgKGlkKSBdCiAgIC9Sb290IDYgMCBSCiAgIC9TaXplIDcKPj4Kc3RhcnR4cmVmCjEwMzEKJSVFT0Y=",
        "hide": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvRmlsdGVyIC9GbGF0ZURlY29kZQogICAgIC9MZW5ndGggMyAwIFIKICA+PgpzdHJlYW0KeAFtlc2u20YMhfd6Cq0LVJkhOfzZtgW6bvsIRooWuAlQBOjz56OuIwtIvLH8acjhnMOhP/z28f9/Hx///P2X/de/tg+vX48v23/bPMb52ce3h5+vp+udH+6+hvGQmi66Pz5t17LvH748PpNYxMJln36MJb5s/wQcIz1OKJ5hRpCvVGG3GzIT0RM9Qx9sJ+LTgIsifHmveyGjrKmgb6HrkBizS930WGo5cp9yzIhla39rKC4Ue0JRiR00w8c6kcccs9GoQZYTzfRFvnX4GGv5PjlxDFUlX0MXY2XDtFU7aM4ipBGhK08UIQgAKnOd5ItjWmnFnsdyKRK/nWxlVLMlK8feRKysiQnPTbR6S4hONydXHhTEEbGqOIIauWAsX7MZb9MJCDHPOolGjCa6BrU2CckkFzWKeyAw+tpy9H074UpwQ62k2hON9UTWmzaiWpuNJM2i8wlnFkd+ZI3sysmHsIPjWMOU9rXRnK5yIsp8d07mxENQTSEH+cj97ja7vZtNPiR+bygUXoY7Zxuhf3R7vNCzPa9Q8jn5RiIUbdT9hE039Ow60DOUbqaH0JpQxR0slN0wRY3jnKWois22HfnwsYO5Su6Jeep0VNxQdovpu1QXLAqgAebOFjJqJhFoEDlmt4Kqm97RY8PBNUZxyAuiSXBMrCKJRkcYfbVokZY2Wv8i9AeX9m37h4w2hvADWzMCa7jLcZTOkqJCtWV0THfaWFG8hmXK7E6bpUMMYnMq1XfNauUv8tjq4I4l+lyscP5clQfq91S4kZaJNR13sdHirF7lQ2Whb+bKdZIZnBTCV9IYnBPrrAS72szkqlE80DQnI8GPCNVEhtk2JB0W2DC4Czd0q+MFUQipFIF56rq5lbzl3iIyIc+zv1Bff5/CdbhBLETSwnQc8VU8/cCDB9b0dv0hdVdD89wmM9oxZLhmhBSNwr4UhWJr7HJoVbGILZBemQE92ZDFeDzHQfK2B9uYMZhdTBlKoq8gY3QBHGcFF/pOuopTk4v5wW1EWR7QnE6h91JyrF7+1OMiPcGWlGLNxSiG2T5OQp/SqXnUiGIaQLDKW0aOFozb1XN8YN85rYopWJjKcRnAxXWrdoV+h+COnxP2eYku0n8ZlgyWerFLVP4DA9Z/P/zkQ4I+NNK3IX//tH3e/ti+AqTgdWIKZW5kc3RyZWFtCmVuZG9iagoKMyAwIG9iagogIDg3NQplbmRvYmoKCjQgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAzMC4wMDAwMDAgMzAuMDAwMDAwIF0KICAgICAvUmVzb3VyY2VzIDEgMCBSCiAgICAgL0NvbnRlbnRzIDIgMCBSCiAgICAgL1BhcmVudCA1IDAgUgogID4+CmVuZG9iagoKNSAwIG9iagogIDw8IC9LaWRzIFsgNCAwIFIgXQogICAgIC9Db3VudCAxCiAgICAgL1R5cGUgL1BhZ2VzCiAgPj4KZW5kb2JqCgo2IDAgb2JqCiAgPDwgL1BhZ2VzIDUgMCBSCiAgICAgL1R5cGUgL0NhdGFsb2cKICA+PgplbmRvYmoKCnhyZWYKMCA3CjAwMDAwMDAwMDAgNjU1MzUgZgowMDAwMDAwMDEwIDAwMDAwIG4KMDAwMDAwMDAzNCAwMDAwMCBuCjAwMDAwMDA5OTMgMDAwMDAgbgowMDAwMDAxMDE1IDAwMDAwIG4KMDAwMDAwMTE4OCAwMDAwMCBuCjAwMDAwMDEyNjIgMDAwMDAgbgp0cmFpbGVyCjw8IC9JRCBbIChzb21lKSAoaWQpIF0KICAgL1Jvb3QgNiAwIFIKICAgL1NpemUgNwo+PgpzdGFydHhyZWYKMTMyMQolJUVPRg==",
        "conceal": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvTGVuZ3RoIDMgMCBSID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgMy42MDI1MzkgNC4yMDUyMDAgY20KMS4wMDAwMDAgMS4wMDAwMDAgMS4wMDAwMDAgc2NuCjEuODY3Njg3IDIxLjI2NTA2NCBtCjEuNjA3OTg4IDIxLjUyNDc2MyAxLjE4NjkzNCAyMS41MjQ3NjMgMC45MjcyMzUgMjEuMjY1MDY0IGMKMC42Njc1MzYgMjEuMDA1MzY1IDAuNjY3NTM2IDIwLjU4NDMxMiAwLjkyNzIzNSAyMC4zMjQ2MTQgYwoyMC45MjcyMzUgMC4zMjQ2MTIgbAoyMS4xODY5MzQgMC4wNjQ5MTUgMjEuNjA3OTg4IDAuMDY0OTE1IDIxLjg2NzY4NyAwLjMyNDYxMiBjCjIyLjEyNzM4NiAwLjU4NDMxMiAyMi4xMjczODYgMS4wMDUzNjcgMjEuODY3Njg3IDEuMjY1MDY0IGMKMTcuOTczMjY5IDUuMTU5NDgzIGwKMjAuMjQ1MTEzIDYuNjc2OTIwIDIxLjcyMzE1OCA4LjY3NjE4OCAyMi40MzkwNTMgOS44MDEzMjMgYwoyMi45MzEyMzYgMTAuNTc0ODY0IDIyLjkxMzkxOCAxMS41NTI4NDYgMjIuMzg0Mzk4IDEyLjMwNjc0NCBjCjIxLjA3MDkwMCAxNC4xNzY4MjYgMTcuNDE0OTM4IDE4LjQ1OTg3NyAxMS4zOTc2NzAgMTguNDU5ODc3IGMKOS4yOTU3MDAgMTguNDU5ODc3IDcuNDgxODcyIDE3LjkzNzIzMyA1Ljk1NTM4MiAxNy4xNzczNjggYwoxLjg2NzY4NyAyMS4yNjUwNjQgbApoCjYuOTU1MDE4IDE2LjE3NzczNCBtCjguODQxOTQ5IDE0LjI5MDgwMyBsCjkuNTU4MjAyIDE0LjgxNTI2MiAxMC40NDE2MjkgMTUuMTI0OTE3IDExLjM5NzM4MyAxNS4xMjQ5MTcgYwoxMy43ODg3NzYgMTUuMTI0OTE3IDE1LjcyNzM4MyAxMy4xODYzMTAgMTUuNzI3MzgzIDEwLjc5NDkxNyBjCjE1LjcyNzM4MyA5LjgzOTE2NCAxNS40MTc3MjcgOC45NTU3MzQgMTQuODkzMjY5IDguMjM5NDgzIGMKMTcuMDExNTM5IDYuMTIxMjEyIGwKMTkuMTc1MzU2IDcuNDk0ODA5IDIwLjYwNDM4MCA5LjM5NTQwNSAyMS4zMTY5MzYgMTAuNTE1Mjk0IGMKMjEuNTIyNDk3IDEwLjgzODM2NCAyMS41MTM1ODAgMTEuMjMyNTc3IDIxLjI5NjAzNiAxMS41NDIzMDQgYwoyMC4wNTAwOTMgMTMuMzE2MjA2IDE2Ljc0MDg5NiAxNy4xMjk4NzkgMTEuMzk3NjcwIDE3LjEyOTg3OSBjCjkuNzE0Njg2IDE3LjEyOTg3OSA4LjIzMzQ5OSAxNi43NTE1MjYgNi45NTUwMTggMTYuMTc3NzM0IGMKaAoxMy45MzY0NDAgOS4xOTYzMTIgbQoxNC4yMjg0MjYgOS42NTkxMDAgMTQuMzk3MzgzIDEwLjIwNzI3NyAxNC4zOTczODMgMTAuNzk0OTE3IGMKMTQuMzk3MzgzIDEyLjQ1MTc3MSAxMy4wNTQyMzcgMTMuNzk0OTE3IDExLjM5NzM4MyAxMy43OTQ5MTcgYwoxMC44MDk3NDMgMTMuNzk0OTE3IDEwLjI2MTU2NiAxMy42MjU5NTkgOS43OTg3NzkgMTMuMzMzOTc0IGMKMTMuOTM2NDQwIDkuMTk2MzEyIGwKaAozLjg2NzAwNyAxNS44ODQ4MzYgbQoyLjE4NTgwMyAxNC42MjU5MDggMS4wMzQ0NTMgMTMuMTk0NDY0IDAuNDEwOTQyIDEyLjMwNjc0NiBjCi0wLjExODU3NyAxMS41NTI4NDggLTAuMTM1ODk4IDEwLjU3NDg2NSAwLjM1NjI4NiA5LjgwMTMyMyBjCjEuNjE2Njk1IDcuODIwMzk2IDUuMjM5NTg5IDMuMTI5ODc5IDExLjM5NzY3MCAzLjEyOTg3OSBjCjEzLjAzMjI5NCAzLjEyOTg3OSAxNC40ODgyODkgMy40NjAzNzMgMTUuNzY4ODgzIDMuOTgyOTYwIGMKMTQuNzM1MTczIDUuMDE2NjcwIGwKMTMuNzMwOTI0IDQuNjY5NzIwIDEyLjYxODc2MiA0LjQ1OTg3NyAxMS4zOTc2NzAgNC40NTk4NzcgYwo1Ljk2NTAyMSA0LjQ1OTg3NyAyLjY4ODUxNSA4LjYxMzQxNyAxLjQ3ODQwMiAxMC41MTUyOTUgYwoxLjI3Mjg0MyAxMC44MzgzNjMgMS4yODE3NTkgMTEuMjMyNTc4IDEuNDk5MzA0IDExLjU0MjMwNSBjCjIuMTEwMzg5IDEyLjQxMjMzMSAzLjIxNzc4NyAxMy43NzMwMjIgNC44MTgwNTIgMTQuOTMzNzkxIGMKMy44NjcwMDcgMTUuODg0ODM2IGwKaAo3LjM2ODE1MSAxMi4zODM2OTcgbQo3LjE3NDAyOSAxMS44OTE3OTMgNy4wNjczODMgMTEuMzU1ODA5IDcuMDY3MzgzIDEwLjc5NDkxNyBjCjcuMDY3MzgzIDguNDAzNTI0IDkuMDA1OTkwIDYuNDY0OTE3IDExLjM5NzM4MyA2LjQ2NDkxNyBjCjExLjk1ODI3NSA2LjQ2NDkxNyAxMi40OTQyNTkgNi41NzE1NjQgMTIuOTg2MTYyIDYuNzY1Njg1IGMKMTEuOTEyODIwIDcuODM5MDI3IGwKMTEuNzQ1MzU3IDcuODEwMDMwIDExLjU3MzEzNCA3Ljc5NDkxNyAxMS4zOTczODMgNy43OTQ5MTcgYwo5Ljc0MDUyOCA3Ljc5NDkxNyA4LjM5NzM4MyA5LjEzODA2MyA4LjM5NzM4MyAxMC43OTQ5MTcgYwo4LjM5NzM4MyAxMC45NzA2NjkgOC40MTI0OTYgMTEuMTQyODkxIDguNDQxNDkzIDExLjMxMDM1NCBjCjcuMzY4MTUxIDEyLjM4MzY5NyBsCmgKZioKbgpRCgplbmRzdHJlYW0KZW5kb2JqCgozIDAgb2JqCiAgMjM1NwplbmRvYmoKCjQgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAzMC4wMDAwMDAgMzAuMDAwMDAwIF0KICAgICAvUmVzb3VyY2VzIDEgMCBSCiAgICAgL0NvbnRlbnRzIDIgMCBSCiAgICAgL1BhcmVudCA1IDAgUgogID4+CmVuZG9iagoKNSAwIG9iagogIDw8IC9LaWRzIFsgNCAwIFIgXQogICAgIC9Db3VudCAxCiAgICAgL1R5cGUgL1BhZ2VzCiAgPj4KZW5kb2JqCgo2IDAgb2JqCiAgPDwgL1BhZ2VzIDUgMCBSCiAgICAgL1R5cGUgL0NhdGFsb2cKICA+PgplbmRvYmoKCnhyZWYKMCA3CjAwMDAwMDAwMDAgNjU1MzUgZgowMDAwMDAwMDEwIDAwMDAwIG4KMDAwMDAwMDAzNCAwMDAwMCBuCjAwMDAwMDI0NDcgMDAwMDAgbgowMDAwMDAyNDcwIDAwMDAwIG4KMDAwMDAwMjY0MyAwMDAwMCBuCjAwMDAwMDI3MTcgMDAwMDAgbgp0cmFpbGVyCjw8IC9JRCBbIChzb21lKSAoaWQpIF0KICAgL1Jvb3QgNiAwIFIKICAgL1NpemUgNwo+PgpzdGFydHhyZWYKMjc3NgolJUVPRg==",
        "undo": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvTGVuZ3RoIDMgMCBSID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgNS4wMDAwMDAgNC4yNTg3ODkgY20KMC4wMDAwMDAgMC4wMDAwMDAgMC4wMDAwMDAgc2NuCjEuMDAwMDAwIDIuNTcxMjExIG0KMC41NDE2MDQgMi41NzEyMTEgMC4xNzAwMDAgMi4xOTk2MDcgMC4xNzAwMDAgMS43NDEyMTEgYwowLjE3MDAwMCAxLjI4MjgxNSAwLjU0MTYwNCAwLjkxMTIxMSAxLjAwMDAwMCAwLjkxMTIxMSBjCjEuMDAwMDAwIDIuNTcxMjExIGwKaAoxLjAwMDAwMCAxMy41NzEyMTEgbQowLjU0MTYwNCAxMy41NzEyMTEgMC4xNzAwMDAgMTMuMTk5NjA4IDAuMTcwMDAwIDEyLjc0MTIxMSBjCjAuMTcwMDAwIDEyLjI4MjgxNCAwLjU0MTYwNCAxMS45MTEyMTEgMS4wMDAwMDAgMTEuOTExMjExIGMKMS4wMDAwMDAgMTMuNTcxMjExIGwKaAozLjQxMzEwMSA4LjE1NDMxMiBtCjMuNzM3MjM2IDcuODMwMTc3IDQuMjYyNzY0IDcuODMwMTc3IDQuNTg2ODk5IDguMTU0MzEyIGMKNC45MTEwMzQgOC40Nzg0NDggNC45MTEwMzQgOS4wMDM5NzUgNC41ODY4OTkgOS4zMjgxMTAgYwozLjQxMzEwMSA4LjE1NDMxMiBsCmgKMC4wMDAwMDAgMTIuNzQxMjExIG0KLTAuNTg2ODk5IDEzLjMyODExMCBsCi0wLjkxMTAzNCAxMy4wMDM5NzUgLTAuOTExMDM0IDEyLjQ3ODQ0NyAtMC41ODY4OTkgMTIuMTU0MzEyIGMKMC4wMDAwMDAgMTIuNzQxMjExIGwKaAo0LjU4Njg5OSAxNi4xNTQzMTIgbQo0LjkxMTAzNCAxNi40Nzg0NDcgNC45MTEwMzQgMTcuMDAzOTc1IDQuNTg2ODk5IDE3LjMyODExMCBjCjQuMjYyNzY0IDE3LjY1MjI0NSAzLjczNzIzNiAxNy42NTIyNDUgMy40MTMxMDEgMTcuMzI4MTEwIGMKNC41ODY4OTkgMTYuMTU0MzEyIGwKaAoxLjAwMDAwMCAwLjkxMTIxMSBtCjguNTAwMDAwIDAuOTExMjExIGwKOC41MDAwMDAgMi41NzEyMTEgbAoxLjAwMDAwMCAyLjU3MTIxMSBsCjEuMDAwMDAwIDAuOTExMjExIGwKaAo4LjUwMDAwMCAxMy41NzEyMTEgbQoxLjAwMDAwMCAxMy41NzEyMTEgbAoxLjAwMDAwMCAxMS45MTEyMTEgbAo4LjUwMDAwMCAxMS45MTEyMTEgbAo4LjUwMDAwMCAxMy41NzEyMTEgbApoCjQuNTg2ODk5IDkuMzI4MTEwIG0KMC41ODY4OTkgMTMuMzI4MTEwIGwKLTAuNTg2ODk5IDEyLjE1NDMxMiBsCjMuNDEzMTAxIDguMTU0MzEyIGwKNC41ODY4OTkgOS4zMjgxMTAgbApoCjAuNTg2ODk5IDEyLjE1NDMxMiBtCjQuNTg2ODk5IDE2LjE1NDMxMiBsCjMuNDEzMTAxIDE3LjMyODExMCBsCi0wLjU4Njg5OSAxMy4zMjgxMTAgbAowLjU4Njg5OSAxMi4xNTQzMTIgbApoCjE0LjgzMDAwMCA3LjI0MTIxMSBtCjE0LjgzMDAwMCAxMC43MzcxNzMgMTEuOTk1OTYyIDEzLjU3MTIxMSA4LjUwMDAwMCAxMy41NzEyMTEgYwo4LjUwMDAwMCAxMS45MTEyMTEgbAoxMS4wNzkxNjkgMTEuOTExMjExIDEzLjE3MDAwMCA5LjgyMDM4MSAxMy4xNzAwMDAgNy4yNDEyMTEgYwoxNC44MzAwMDAgNy4yNDEyMTEgbApoCjguNTAwMDAwIDAuOTExMjExIG0KMTEuOTk1OTYyIDAuOTExMjExIDE0LjgzMDAwMCAzLjc0NTI0OSAxNC44MzAwMDAgNy4yNDEyMTEgYwoxMy4xNzAwMDAgNy4yNDEyMTEgbAoxMy4xNzAwMDAgNC42NjIwNDIgMTEuMDc5MTY5IDIuNTcxMjExIDguNTAwMDAwIDIuNTcxMjExIGMKOC41MDAwMDAgMC45MTEyMTEgbApoCmYKbgpRCgplbmRzdHJlYW0KZW5kb2JqCgozIDAgb2JqCiAgMTY3MwplbmRvYmoKCjQgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAyNC4wMDAwMDAgMjQuMDAwMDAwIF0KICAgICAvUmVzb3VyY2VzIDEgMCBSCiAgICAgL0NvbnRlbnRzIDIgMCBSCiAgICAgL1BhcmVudCA1IDAgUgogID4+CmVuZG9iagoKNSAwIG9iagogIDw8IC9LaWRzIFsgNCAwIFIgXQogICAgIC9Db3VudCAxCiAgICAgL1R5cGUgL1BhZ2VzCiAgPj4KZW5kb2JqCgo2IDAgb2JqCiAgPDwgL1BhZ2VzIDUgMCBSCiAgICAgL1R5cGUgL0NhdGFsb2cKICA+PgplbmRvYmoKCnhyZWYKMCA3CjAwMDAwMDAwMDAgNjU1MzUgZgowMDAwMDAwMDEwIDAwMDAwIG4KMDAwMDAwMDAzNCAwMDAwMCBuCjAwMDAwMDE3NjMgMDAwMDAgbgowMDAwMDAxNzg2IDAwMDAwIG4KMDAwMDAwMTk1OSAwMDAwMCBuCjAwMDAwMDIwMzMgMDAwMDAgbgp0cmFpbGVyCjw8IC9JRCBbIChzb21lKSAoaWQpIF0KICAgL1Jvb3QgNiAwIFIKICAgL1NpemUgNwo+PgpzdGFydHhyZWYKMjA5MgolJUVPRg==",
        "next": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCAvVHlwZSAvWE9iamVjdAogICAgIC9MZW5ndGggMiAwIFIKICAgICAvR3JvdXAgPDwgL1R5cGUgL0dyb3VwCiAgICAgICAgICAgICAgIC9TIC9UcmFuc3BhcmVuY3kKICAgICAgICAgICAgPj4KICAgICAvU3VidHlwZSAvRm9ybQogICAgIC9SZXNvdXJjZXMgPDwgPj4KICAgICAvQkJveCBbIDAuMDAwMDAwIDAuMDAwMDAwIDEwLjAwMDAwMCAxNi4wMDAwMDAgXQogID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgMS41MDAwMDAgLTEuMTk1MzEyIGNtCjAuMDAwMDAwIDAuMDAwMDAwIDAuMDAwMDAwIHNjbgowLjcwNzEwNyAxNi45MDI0MjAgbQowLjMxNjU4MyAxNy4yOTI5NDQgLTAuMzE2NTgzIDE3LjI5Mjk0NCAtMC43MDcxMDcgMTYuOTAyNDIwIGMKLTEuMDk3NjMxIDE2LjUxMTg5NCAtMS4wOTc2MzEgMTUuODc4NzMwIC0wLjcwNzEwNyAxNS40ODgyMDYgYwowLjcwNzEwNyAxNi45MDI0MjAgbApoCjcuMDAwMDAwIDkuMTk1MzEyIG0KNy43MDcxMDcgOC40ODgyMDYgbAo4LjA5NzYzMSA4Ljg3ODczMCA4LjA5NzYzMSA5LjUxMTg5NSA3LjcwNzEwNyA5LjkwMjQxOSBjCjcuMDAwMDAwIDkuMTk1MzEyIGwKaAotMC43MDcxMDcgMi45MDI0MTkgbQotMS4wOTc2MzEgMi41MTE4OTUgLTEuMDk3NjMxIDEuODc4NzMwIC0wLjcwNzEwNyAxLjQ4ODIwNiBjCi0wLjMxNjU4MyAxLjA5NzY4MSAwLjMxNjU4MyAxLjA5NzY4MSAwLjcwNzEwNyAxLjQ4ODIwNiBjCi0wLjcwNzEwNyAyLjkwMjQxOSBsCmgKLTAuNzA3MTA3IDE1LjQ4ODIwNiBtCjYuMjkyODkzIDguNDg4MjA2IGwKNy43MDcxMDcgOS45MDI0MTkgbAowLjcwNzEwNyAxNi45MDI0MjAgbAotMC43MDcxMDcgMTUuNDg4MjA2IGwKaAo2LjI5Mjg5MyA5LjkwMjQxOSBtCi0wLjcwNzEwNyAyLjkwMjQxOSBsCjAuNzA3MTA3IDEuNDg4MjA2IGwKNy43MDcxMDcgOC40ODgyMDYgbAo2LjI5Mjg5MyA5LjkwMjQxOSBsCmgKZgpuClEKCmVuZHN0cmVhbQplbmRvYmoKCjIgMCBvYmoKICA3ODEKZW5kb2JqCgozIDAgb2JqCiAgPDwgL1R5cGUgL1hPYmplY3QKICAgICAvTGVuZ3RoIDQgMCBSCiAgICAgL0dyb3VwIDw8IC9UeXBlIC9Hcm91cAogICAgICAgICAgICAgICAvUyAvVHJhbnNwYXJlbmN5CiAgICAgICAgICAgID4+CiAgICAgL1N1YnR5cGUgL0Zvcm0KICAgICAvUmVzb3VyY2VzIDw8ID4+CiAgICAgL0JCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAxMC4wMDAwMDAgMTYuMDAwMDAwIF0KICA+PgpzdHJlYW0KL0RldmljZVJHQiBDUwovRGV2aWNlUkdCIGNzCnEKMS4wMDAwMDAgMC4wMDAwMDAgLTAuMDAwMDAwIDEuMDAwMDAwIDAuMDAwMDAwIDAuMDAwMDAwIGNtCjAuMDAwMDAwIDAuMDAwMDAwIDAuMDAwMDAwIHNjbgowLjAwMDAwMCAxNi4wMDAwMDAgbQoxMC4wMDAwMDAgMTYuMDAwMDAwIGwKMTAuMDAwMDAwIDAuMDAwMDAwIGwKMC4wMDAwMDAgMC4wMDAwMDAgbAowLjAwMDAwMCAxNi4wMDAwMDAgbApoCmYKbgpRCgplbmRzdHJlYW0KZW5kb2JqCgo0IDAgb2JqCiAgMjMyCmVuZG9iagoKNSAwIG9iagogIDw8IC9YT2JqZWN0IDw8IC9YMSAxIDAgUiA+PgogICAgIC9FeHRHU3RhdGUgPDwgL0UxIDw8IC9TTWFzayA8PCAvVHlwZSAvTWFzawogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvRyAzIDAgUgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvUyAvQWxwaGEKICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgPj4KICAgICAgICAgICAgICAgICAgICAgICAgICAvVHlwZSAvRXh0R1N0YXRlCiAgICAgICAgICAgICAgICAgICAgICAgPj4gPj4KICA+PgplbmRvYmoKCjYgMCBvYmoKICA8PCAvTGVuZ3RoIDcgMCBSID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQovRTEgZ3MKL1gxIERvClEKCmVuZHN0cmVhbQplbmRvYmoKCjcgMCBvYmoKICA0NgplbmRvYmoKCjggMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCAxMC4wMDAwMDAgMTYuMDAwMDAwIF0KICAgICAvUmVzb3VyY2VzIDUgMCBSCiAgICAgL0NvbnRlbnRzIDYgMCBSCiAgICAgL1BhcmVudCA5IDAgUgogID4+CmVuZG9iagoKOSAwIG9iagogIDw8IC9LaWRzIFsgOCAwIFIgXQogICAgIC9Db3VudCAxCiAgICAgL1R5cGUgL1BhZ2VzCiAgPj4KZW5kb2JqCgoxMCAwIG9iagogIDw8IC9QYWdlcyA5IDAgUgogICAgIC9UeXBlIC9DYXRhbG9nCiAgPj4KZW5kb2JqCgp4cmVmCjAgMTEKMDAwMDAwMDAwMCA2NTUzNSBmCjAwMDAwMDAwMTAgMDAwMDAgbgowMDAwMDAxMDM5IDAwMDAwIG4KMDAwMDAwMTA2MSAwMDAwMCBuCjAwMDAwMDE1NDEgMDAwMDAgbgowMDAwMDAxNTYzIDAwMDAwIG4KMDAwMDAwMTg2MSAwMDAwMCBuCjAwMDAwMDE5NjMgMDAwMDAgbgowMDAwMDAxOTg0IDAwMDAwIG4KMDAwMDAwMjE1NyAwMDAwMCBuCjAwMDAwMDIyMzEgMDAwMDAgbgp0cmFpbGVyCjw8IC9JRCBbIChzb21lKSAoaWQpIF0KICAgL1Jvb3QgMTAgMCBSCiAgIC9TaXplIDExCj4+CnN0YXJ0eHJlZgoyMjkxCiUlRU9G",
        "small": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvTGVuZ3RoIDMgMCBSID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgMS41MDAwMDAgMS4zMzU3NTQgY20KMC4wMDAwMDAgMC4wMDAwMDAgMC4wMDAwMDAgc2NuCjUuMjUyOTMwIDQuNjYyMTA5IG0KNS4yNTI5MzAgNC41Mjc4MzIgNS4xOTkyMTkgNC40MDk2NjggNS4wOTcxNjggNC4zMDc2MTcgYwowLjg0MzI2MiAwLjE0NTAyMCBsCjAuNzQ2NTgyIDAuMDQ4MzQwIDAuNjI4NDE4IDAuMDAwMDAwIDAuNDg4NzcwIDAuMDAwMDAwIGMKMC4yMTQ4NDQgMC4wMDAwMDAgMC4wMDAwMDAgMC4yMDk0NzMgMC4wMDAwMDAgMC40ODg3NzAgYwowLjAwMDAwMCAwLjYyODQxOCAwLjA1MzcxMSAwLjc0NjU4MiAwLjEzOTY0OCAwLjgzNzg5MSBjCjQuMDQ5ODA1IDQuNjYyMTA5IGwKMC4xMzk2NDggOC40ODYzMjggbAowLjA1MzcxMSA4LjU3NzYzNyAwLjAwMDAwMCA4LjcwMTE3MiAwLjAwMDAwMCA4LjgzNTQ0OSBjCjAuMDAwMDAwIDkuMTE0NzQ2IDAuMjE0ODQ0IDkuMzI0MjE5IDAuNDg4NzcwIDkuMzI0MjE5IGMKMC42Mjg0MTggOS4zMjQyMTkgMC43NDY1ODIgOS4yNzU4NzkgMC44NDMyNjIgOS4xODQ1NzAgYwo1LjA5NzE2OCA1LjAxNjYwMiBsCjUuMTk5MjE5IDQuOTE5OTIyIDUuMjUyOTMwIDQuNzk2Mzg3IDUuMjUyOTMwIDQuNjYyMTA5IGMKaApmCm4KUQoKZW5kc3RyZWFtCmVuZG9iagoKMyAwIG9iagogIDY3NQplbmRvYmoKCjQgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1R5cGUgL1BhZ2UKICAgICAvTWVkaWFCb3ggWyAwLjAwMDAwMCAwLjAwMDAwMCA4LjAwMDAwMCAxMi4wMDAwMDAgXQogICAgIC9SZXNvdXJjZXMgMSAwIFIKICAgICAvQ29udGVudHMgMiAwIFIKICAgICAvUGFyZW50IDUgMCBSCiAgPj4KZW5kb2JqCgo1IDAgb2JqCiAgPDwgL0tpZHMgWyA0IDAgUiBdCiAgICAgL0NvdW50IDEKICAgICAvVHlwZSAvUGFnZXMKICA+PgplbmRvYmoKCjYgMCBvYmoKICA8PCAvUGFnZXMgNSAwIFIKICAgICAvVHlwZSAvQ2F0YWxvZwogID4+CmVuZG9iagoKeHJlZgowIDcKMDAwMDAwMDAwMCA2NTUzNSBmCjAwMDAwMDAwMTAgMDAwMDAgbgowMDAwMDAwMDM0IDAwMDAwIG4KMDAwMDAwMDc2NSAwMDAwMCBuCjAwMDAwMDA3ODcgMDAwMDAgbgowMDAwMDAwOTU5IDAwMDAwIG4KMDAwMDAwMTAzMyAwMDAwMCBuCnRyYWlsZXIKPDwgL0lEIFsgKHNvbWUpIChpZCkgXQogICAvUm9vdCA2IDAgUgogICAvU2l6ZSA3Cj4+CnN0YXJ0eHJlZgoxMDkyCiUlRU9G",
        "selector": "JVBERi0xLjcKCjEgMCBvYmoKICA8PCA+PgplbmRvYmoKCjIgMCBvYmoKICA8PCAvTGVuZ3RoIDMgMCBSID4+CnN0cmVhbQovRGV2aWNlUkdCIENTCi9EZXZpY2VSR0IgY3MKcQoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgMC44MzQ5OTEgMi43NzAwMjAgY20KMC4wMDAwMDAgMC4wMDAwMDAgMC4wMDAwMDAgc2NuCjQuMTM1MjE3IDEyLjIwMDI0NyBtCjQuMDEwNTA1IDEyLjMyNDk1OCAzLjg0MTM1OSAxMi4zOTUwMjAgMy42NjQ5OTAgMTIuMzk1MDIwIGMKMy40ODg2MjEgMTIuMzk1MDIwIDMuMzE5NDc2IDEyLjMyNDk1NiAzLjE5NDc2NSAxMi4yMDAyNDQgYwowLjE5NDc4MCA5LjIwMDI0NSBsCi0wLjA2NDkxOCA4Ljk0MDU0NSAtMC4wNjQ5MTcgOC41MTk0OTAgMC4xOTQ3ODIgOC4yNTk3OTIgYwowLjQ1NDQ4MiA4LjAwMDA5NCAwLjg3NTUzNiA4LjAwMDA5NSAxLjEzNTIzNCA4LjI1OTc5NCBjCjMuNjY0OTk0IDEwLjc4OTU2OCBsCjYuMTk0NzgyIDguMjU5NzkyIGwKNi40NTQ0ODIgOC4wMDAwOTQgNi44NzU1MzYgOC4wMDAwOTUgNy4xMzUyMzQgOC4yNTk3OTQgYwo3LjM5NDkzMiA4LjUxOTQ5NCA3LjM5NDkzMSA4Ljk0MDU0OSA3LjEzNTIzMiA5LjIwMDI0NyBjCjQuMTM1MjE3IDEyLjIwMDI0NyBsCmgKNy4xMzUyMjYgMy4yNTk3ODQgbQo0LjEzNTIyNiAwLjI1OTc4NCBsCjMuODc1NTI3IDAuMDAwMDg2IDMuNDU0NDczIDAuMDAwMDg2IDMuMTk0Nzc0IDAuMjU5Nzg0IGMKMC4xOTQ3NzQgMy4yNTk3ODQgbAotMC4wNjQ5MjUgMy41MTk0ODMgLTAuMDY0OTI1IDMuOTQwNTM3IDAuMTk0Nzc0IDQuMjAwMjM2IGMKMC40NTQ0NzMgNC40NTk5MzUgMC44NzU1MjcgNC40NTk5MzUgMS4xMzUyMjYgNC4yMDAyMzYgYwozLjY2NTAwMCAxLjY3MDQ2MiBsCjYuMTk0Nzc0IDQuMjAwMjM2IGwKNi40NTQ0NzMgNC40NTk5MzUgNi44NzU1MjcgNC40NTk5MzUgNy4xMzUyMjYgNC4yMDAyMzYgYwo3LjM5NDkyNSAzLjk0MDUzNyA3LjM5NDkyNSAzLjUxOTQ4MyA3LjEzNTIyNiAzLjI1OTc4NCBjCmgKZioKbgpRCgplbmRzdHJlYW0KZW5kb2JqCgozIDAgb2JqCiAgOTU5CmVuZG9iagoKNCAwIG9iagogIDw8IC9Bbm5vdHMgW10KICAgICAvVHlwZSAvUGFnZQogICAgIC9NZWRpYUJveCBbIDAuMDAwMDAwIDAuMDAwMDAwIDkuMDAwMDAwIDE4LjAwMDAwMCBdCiAgICAgL1Jlc291cmNlcyAxIDAgUgogICAgIC9Db250ZW50cyAyIDAgUgogICAgIC9QYXJlbnQgNSAwIFIKICA+PgplbmRvYmoKCjUgMCBvYmoKICA8PCAvS2lkcyBbIDQgMCBSIF0KICAgICAvQ291bnQgMQogICAgIC9UeXBlIC9QYWdlcwogID4+CmVuZG9iagoKNiAwIG9iagogIDw8IC9QYWdlcyA1IDAgUgogICAgIC9UeXBlIC9DYXRhbG9nCiAgPj4KZW5kb2JqCgp4cmVmCjAgNwowMDAwMDAwMDAwIDY1NTM1IGYKMDAwMDAwMDAxMCAwMDAwMCBuCjAwMDAwMDAwMzQgMDAwMDAgbgowMDAwMDAxMDQ5IDAwMDAwIG4KMDAwMDAwMTA3MSAwMDAwMCBuCjAwMDAwMDEyNDMgMDAwMDAgbgowMDAwMDAxMzE3IDAwMDAwIG4KdHJhaWxlcgo8PCAvSUQgWyAoc29tZSkgKGlkKSBdCiAgIC9Sb290IDYgMCBSCiAgIC9TaXplIDcKPj4Kc3RhcnR4cmVmCjEzNzYKJSVFT0Y=",
        "forward": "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YVtxYA9pj2SPtDKosr1Kr2pH1afqpOqBGo+a5r3qe7ftndrH29e/321/0wGNA8UHPh4UHLx/yPdQa61BbcVh3OGsw8/rouq6v2d/X39E7Ujxkc9HhUelx8KPddU71Nc3qDeUNsKNksax43HHb/3g9UN7E6vpUDOjufgEOCE58eLH+B/vngw82XmKfarpJ/2f9rbQWopaodbc1om2pDZpe0x73+mA050dzh0tP5v/fPSM9pmas8pnS8+RzhWcmzmfd37yQsaF8YuJF4c6V3Q+urTk0p2usK7ey4GXr17xuXKp2737/FWXq2euOV07fZ19ve2G/Y3WHruell/sfmnpte9tvelws/2W462OvgV95/pd+y/e9rp95Y7/nRsDiwb67i6+e/9e3D3pfd790QepD14/zHo4/Wj9Y+zjoicKTyqeqj+t/dX412apvfTsoNdgz7OIZ4+GuEMv/5X5r0/DBc+pzytGtEbqR61Hz4z5jN16sfTF8MuMl9Pjhb8p/rb3ldGrn353+71nYsnE8GvR65k/St6ovjn61vZt52To5NN3ae+mp4req74/9oH9oftj9MeR6exP+E+Vn40/d3wJ/PJ4Jm1m5t/3hPP7CmVuZHN0cmVhbQplbmRvYmoKOSAwIG9iagoyNjEyCmVuZG9iago3IDAgb2JqClsgL0lDQ0Jhc2VkIDggMCBSIF0KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9NZWRpYUJveCBbMCAwIDI0IDI0XSAvQ291bnQgMSAvS2lkcyBbIDIgMCBSIF0gPj4KZW5kb2JqCjEwIDAgb2JqCjw8IC9UeXBlIC9DYXRhbG9nIC9QYWdlcyAzIDAgUiA+PgplbmRvYmoKMTEgMCBvYmoKKG1hY09TIFZlcnNpb24gMTAuMTQuNSBcKEJ1aWxkIDE4RjIwM1wpIFF1YXJ0eiBQREZDb250ZXh0KQplbmRvYmoKMTIgMCBvYmoKKEQ6MjAxOTA4MjMxNDE4MzlaMDAnMDAnKQplbmRvYmoKMSAwIG9iago8PCAvUHJvZHVjZXIgMTEgMCBSIC9DcmVhdGlvbkRhdGUgMTIgMCBSIC9Nb2REYXRlIDEyIDAgUiA+PgplbmRvYmoKeHJlZgowIDEzCjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwMzQ4MCAwMDAwMCBuIAowMDAwMDAwMzE2IDAwMDAwIG4gCjAwMDAwMDMyMzIgMDAwMDAgbiAKMDAwMDAwMDAyMiAwMDAwMCBuIAowMDAwMDAwMjk3IDAwMDAwIG4gCjAwMDAwMDAzOTYgMDAwMDAgbiAKMDAwMDAwMzE5NyAwMDAwMCBuIAowMDAwMDAwNDY0IDAwMDAwIG4gCjAwMDAwMDMxNzcgMDAwMDAgbiAKMDAwMDAwMzMxMyAwMDAwMCBuIAowMDAwMDAzMzYzIDAwMDAwIG4gCjAwMDAwMDM0MzggMDAwMDAgbiAKdHJhaWxlcgo8PCAvU2l6ZSAxMyAvUm9vdCAxMCAwIFIgL0luZm8gMSAwIFIgL0lEIFsgPGZhY2FjOTkyZWE5YzE5MjNhMDliMTY0YTZjNmI2ZDkzPgo8ZmFjYWM5OTJlYTljMTkyM2EwOWIxNjRhNmM2YjZkOTM+IF0gPj4Kc3RhcnR4cmVmCjM1NTUKJSVFT0YK",
        "privacy": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KGxvY2spPC9yZGY6bGk+CiAgICAgICAgPC9yZGY6QWx0PgogICAgICA8L2RjOnRpdGxlPgogICAgICA8ZGM6bGFuZ3VhZ2U+CiAgICAgICAgPHJkZjpCYWc+CiAgICAgICAgICA8cmRmOmxpPihlbik8L3JkZjpsaT4KICAgICAgICA8L3JkZjpCYWc+CiAgICAgIDwvZGM6bGFuZ3VhZ2U+CiAgICA8L3JkZjpEZXNjcmlwdGlvbj4KICAgIDxyZGY6RGVzY3JpcHRpb24geG1sbnM6cGRmdWFpZD0iaHR0cDovL3d3dy5haWltLm9yZy9wZGZ1YS9ucy9pZC8iPgogICAgICA8cGRmdWFpZDpwYXJ0PjE8L3BkZnVhaWQ6cGFydD4KICAgIDwvcmRmOkRlc2NyaXB0aW9uPgogIDwvcmRmOlJERj4KPC94OnhtcG1ldGE+Cjw/eHBhY2tldCBlbmQ9InciPz4KZW5kc3RyZWFtCmVuZG9iagoKMiAwIG9iagogIDcyNAplbmRvYmoKCjMgMCBvYmoKICA8PCAvTnVtcyBbIDAKICAgICAgICAgICAgIFtdCiAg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IDAuMDAwMDAwIDMwLjAwMDAwMCAzMC4wMDAwMDAgXQogICAgIC9UeXBlIC9QYWdlCiAgICAgL1RhYnMgL1MKICAgICAvU3RydWN0UGFyZW50cyAwCiAgICAgL0NvbnRlbnRzIDggMCBSCiAgPj4KZW5kb2JqCgoxMiAwIG9iagogIDw8IC9QIDEzIDAgUgogICAgIC9TIC9QYXJ0CiAgICAgL1BnIDExIDAgUgogICAgIC9UeXBlIC9TdHJ1Y3RFbGVtCiAgPj4KZW5kb2JqCgoxMyAwIG9iagogIDw8IC9LIFsgMTIgMCBSIF0KICAgICAvUCAxNCAwIFIKICAgICAvUyAvRG9jdW1lbnQKICAgICAvVHlwZSAvU3RydWN0RWxlbQogID4+CmVuZG9iagoKMTQgMCBvYmoKICA8PCAvUGFyZW50VHJlZU5leHRLZXkgMQogICAgIC9QYXJlbnRUcmVlIDMgMCBSCiAgICAgL0sgWyAxMyAwIFIgXQogICAgIC9UeXBlIC9TdHJ1Y3RUcmVlUm9vdAogID4+CmVuZG9iagoKMTUgMCBvYmoKICA8PCAvTWFya0luZm8gPDwgL01hcmtlZCB0cnVlID4+CiAgICAgL01ldGFkYXRhIDEgMCBSCiAgICAgL1ZpZXdlclByZWZlcmVuY2VzIDw8IC9EaXNwbGF5RG9jVGl0bGUgdHJ1ZSA+PgogICAgIC9JbmZvIDw8IC9Qcm9kdWNlciAoRmlnbWEpCiAgICAgICAgICAgICAgL1RpdGxlIChsb2NrKQogICAgICAgICAgID4+CiAgICAgL1N0cnVjdFRyZWVSb290IDE0IDAgUgogICAgIC9MYW5nIChlbikKICAgICAvUGFnZXMgMTAgMCBSCiAgICAgL1R5cGUgL0NhdGFsb2cKICA+PgplbmRvYmoKCnhyZWYKMCAxNgowMDAwMDAwMDAwIDY1NTM1IGYNCjAwMDAwMDAwMTUgMDAwMDAgbg0KMDAwMDAwMDgzNyAwMDAwMCBuDQowMDAwMDAwODU5IDAwMDAwIG4NCjAwMDAwMDA5NDcgMDAwMDAgbg0KMDAwMDAwMzYzNCAwMDAwMCBuDQowMDAwMDAzNjU3IDAwMDAwIG4NCjAwMDAwMDM2OTUgMDAwMDAgbg0KMDAwMDAwMzc0NyAwMDAwMCBuDQowMDAwMDA0MzEwIDAwMDAwIG4NCjAwMDAwMDQzMzIgMDAwMDAgbg0KMDAwMDAwNDQwOCAwMDAwMCBuDQowMDAwMDA0NjE5IDAwMDAwIG4NCjAwMDAwMDQ3MDkgMDAwMDAgbg0KMDAwMDAwNDgwNiAwMDAwMCBuDQowMDAwMDA0OTIzIDAwMDAwIG4NCnRyYWlsZXIKPDwgL0lEIFsgKDIwMVwwNzIxMDYpICgyMDFcMDcyMTA2KSBdCiAgIC9Sb290IDE1IDAgUgogICAvU2l6ZSAxNgo+PgpzdGFydHhyZWYKNTIwOQolJUVPRg==",
        "folder": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KGZvbGRlcik8L3JkZjpsaT4KICAgICAgICA8L3JkZjpBbHQ+CiAgICAgIDwvZGM6dGl0bGU+CiAgICAgIDxkYzpsYW5ndWFnZT4KICAgICAgICA8cmRmOkJhZz4KICAgICAgICAgIDxyZGY6bGk+KGVuKTwvcmRmOmxpPgogICAgICAgIDwvcmRmOkJhZz4KICAgICAgPC9kYzpsYW5ndWFnZT4KICAgIDwvcmRmOkRlc2NyaXB0aW9uPgogICAgPHJkZjpEZXNjcmlwdGlvbiB4bWxuczpwZGZ1YWlkPSJodHRwOi8vd3d3LmFpaW0ub3JnL3BkZnVhL25zL2lkLyI+CiAgICAgIDxwZGZ1YWlkOnBhcnQ+MTwvcGRmdWFpZDpwYXJ0PgogICAgPC9yZGY6RGVzY3JpcHRpb24+CiAgPC9yZGY6UkRGPgo8L3g6eG1wbWV0YT4KPD94cGFja2V0IGVuZD0idyI/PgplbmRzdHJlYW0KZW5kb2JqCgoyIDAgb2JqCiAgNzI2CmVuZG9iagoKMyAwIG9iagogIDw8IC9OdW1zIFsgMAogICAgICAgICAgICAgW10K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CiAgICAgL1ZpZXdlclByZWZlcmVuY2VzIDw8IC9EaXNwbGF5RG9jVGl0bGUgdHJ1ZSA+PgogICAgIC9JbmZvIDw8IC9Qcm9kdWNlciAoRmlnbWEpCiAgICAgICAgICAgICAgL1RpdGxlIChmb2xkZXIpCiAgICAgICAgICAgPj4KICAgICAvU3RydWN0VHJlZVJvb3QgMTQgMCBSCiAgICAgL0xhbmcgKGVuKQogICAgIC9QYWdlcyAxMCAwIFIKICAgICAvVHlwZSAvQ2F0YWxvZwogID4+CmVuZG9iagoKeHJlZgowIDE2CjAwMDAwMDAwMDAgNjU1MzUgZg0KMDAwMDAwMDAxNSAwMDAwMCBuDQowMDAwMDAwODM5IDAwMDAwIG4NCjAwMDAwMDA4NjEgMDAwMDAgbg0KMDAwMDAwMDk0OSAwMDAwMCBuDQowMDAwMDAzNjM2IDAwMDAwIG4NCjAwMDAwMDM2NTkgMDAwMDAgbg0KMDAwMDAwMzY5NyAwMDAwMCBuDQowMDAwMDAzNzQ5IDAwMDAwIG4NCjAwMDAwMDQ3MjQgMDAwMDAgbg0KMDAwMDAwNDc0NiAwMDAwMCBuDQowMDAwMDA0ODIyIDAwMDAwIG4NCjAwMDAwMDUwMzMgMDAwMDAgbg0KMDAwMDAwNTEyMyAwMDAwMCBuDQowMDAwMDA1MjIwIDAwMDAwIG4NCjAwMDAwMDUzMzcgMDAwMDAgbg0KdHJhaWxlcgo8PCAvSUQgWyAoMjAxXDA3MjcwKSAoMjAxXDA3MjcwKSBdCiAgIC9Sb290IDE1IDAgUgogICAvU2l6ZSAxNgo+PgpzdGFydHhyZWYKNTYyNQolJUVPRg==",
        "chat": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KGJ1YmJsZXMpPC9yZGY6bGk+CiAgICAgICAgPC9yZGY6QWx0PgogICAgICA8L2RjOnRpdGxlPgogICAgICA8ZGM6bGFuZ3VhZ2U+CiAgICAgICAgPHJkZjpCYWc+CiAgICAgICAgICA8cmRmOmxpPihlbik8L3JkZjpsaT4KICAgICAgICA8L3JkZjpCYWc+CiAgICAgIDwvZGM6bGFuZ3VhZ2U+CiAgICA8L3JkZjpEZXNjcmlwdGlvbj4KICAgIDxyZGY6RGVzY3JpcHRpb24geG1sbnM6cGRmdWFpZD0iaHR0cDovL3d3dy5haWltLm9yZy9wZGZ1YS9ucy9pZC8iPgogICAgICA8cGRmdWFpZDpwYXJ0PjE8L3BkZnVhaWQ6cGFydD4KICAgIDwvcmRmOkRlc2NyaXB0aW9uPgogIDwvcmRmOlJERj4KPC94OnhtcG1ldGE+Cjw/eHBhY2tldCBlbmQ9InciPz4KZW5kc3RyZWFtCmVuZG9iagoKMiAwIG9iagogIDcyNwplbmRvYmoKCjMgMCBvYmoKICA8PCAvTnVtcyBbIDAKICAgICAgICAgICAgIFtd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cnVlID4+CiAgICAgL01ldGFkYXRhIDEgMCBSCiAgICAgL1ZpZXdlclByZWZlcmVuY2VzIDw8IC9EaXNwbGF5RG9jVGl0bGUgdHJ1ZSA+PgogICAgIC9JbmZvIDw8IC9Qcm9kdWNlciAoRmlnbWEpCiAgICAgICAgICAgICAgL1RpdGxlIChidWJibGVzKQogICAgICAgICAgID4+CiAgICAgL1N0cnVjdFRyZWVSb290IDE0IDAgUgogICAgIC9MYW5nIChlbikKICAgICAvUGFnZXMgMTAgMCBSCiAgICAgL1R5cGUgL0NhdGFsb2cKICA+PgplbmRvYmoKCnhyZWYKMCAxNgowMDAwMDAwMDAwIDY1NTM1IGYNCjAwMDAwMDAwMTUgMDAwMDAgbg0KMDAwMDAwMDg0MCAwMDAwMCBuDQowMDAwMDAwODYyIDAwMDAwIG4NCjAwMDAwMDA5NTAgMDAwMDAgbg0KMDAwMDAwMzYzNyAwMDAwMCBuDQowMDAwMDAzNjYwIDAwMDAwIG4NCjAwMDAwMDM2OTggMDAwMDAgbg0KMDAwMDAwMzc1MCAwMDAwMCBuDQowMDAwMDA0NzUxIDAwMDAwIG4NCjAwMDAwMDQ3NzMgMDAwMDAgbg0KMDAwMDAwNDg0OSAwMDAwMCBuDQowMDAwMDA1MDYwIDAwMDAwIG4NCjAwMDAwMDUxNTAgMDAwMDAgbg0KMDAwMDAwNTI0NyAwMDAwMCBuDQowMDAwMDA1MzY0IDAwMDAwIG4NCnRyYWlsZXIKPDwgL0lEIFsgKDIwNlwwNzIzNzYpICgyMDZcMDcyMzc2KSBdCiAgIC9Sb290IDE1IDAgUgogICAvU2l6ZSAxNgo+PgpzdGFydHhyZWYKNTY1MwolJUVPRg==",
        "trash": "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sfTF8MuMl9Pjhb8p/rb3ldGrn353+71nYsnE8GvR65k/St6ovjn61vZt52To5NN3ae+mp4req74/9oH9oftj9MeR6exP+E+Vn40/d3wJ/PJ4Jm1m5t/3hPP7CmVuZHN0cmVhbQplbmRvYmoKOSAwIG9iagoyNjEyCmVuZG9iago3IDAgb2JqClsgL0lDQ0Jhc2VkIDggMCBSIF0KZW5kb2JqCjMgMCBvYmoKPDwgL1R5cGUgL1BhZ2VzIC9NZWRpYUJveCBbMCAwIDI0IDI0XSAvQ291bnQgMSAvS2lkcyBbIDIgMCBSIF0gPj4KZW5kb2JqCjEwIDAgb2JqCjw8IC9UeXBlIC9DYXRhbG9nIC9QYWdlcyAzIDAgUiA+PgplbmRvYmoKMTEgMCBvYmoKKG1hY09TIFZlcnNpb24gMTAuMTQuNSBcKEJ1aWxkIDE4RjIwM1wpIFF1YXJ0eiBQREZDb250ZXh0KQplbmRvYmoKMTIgMCBvYmoKKEQ6MjAxOTA4MDcwNjM1NDVaMDAnMDAnKQplbmRvYmoKMSAwIG9iago8PCAvUHJvZHVjZXIgMTEgMCBSIC9DcmVhdGlvbkRhdGUgMTIgMCBSIC9Nb2REYXRlIDEyIDAgUiA+PgplbmRvYmoKeHJlZgowIDEzCjAwMDAwMDAwMDAgNjU1MzUgZiAKMDAwMDAwNDAxMSAwMDAwMCBuIAowMDAwMDAwODQ3IDAwMDAwIG4gCjAwMDAwMDM3NjMgMDAwMDAgbiAKMDAwMDAwMDAyMiAwMDAwMCBuIAowMDAwMDAwODI4IDAwMDAwIG4gCjAwMDAwMDA5MjcgMDAwMDAgbiAKMDAwMDAwMzcyOCAwMDAwMCBuIAowMDAwMDAwOTk1IDAwMDAwIG4gCjAwMDAwMDM3MDggMDAwMDAgbiAKMDAwMDAwMzg0NCAwMDAwMCBuIAowMDAwMDAzODk0IDAwMDAwIG4gCjAwMDAwMDM5NjkgMDAwMDAgbiAKdHJhaWxlcgo8PCAvU2l6ZSAxMyAvUm9vdCAxMCAwIFIgL0luZm8gMSAwIFIgL0lEIFsgPGQ3MWQ4ZTE0YTE3ODYxMjM1YmUzZDk2ZWVkNWUyZWRkPgo8ZDcxZDhlMTRhMTc4NjEyMzViZTNkOTZlZWQ1ZTJlZGQ+IF0gPj4Kc3RhcnR4cmVmCjQwODYKJSVFT0YK",
        "gradient": "JVBERi0xLjcKJYCAgIAKMSAwIG9iagogIDw8IC9MZW5ndGggMiAwIFIKICAgICAvU3VidHlwZSAvWE1MCiAgICAgL1R5cGUgL01ldGFkYXRhCiAgPj4Kc3RyZWFtCjw/eHBhY2tldCBiZWdpbj0iIiBpZD0iVzVNME1wQ2VoaUh6cmVTek5UY3prYzlkIj8+Cjx4OnhtcG1ldGEgeG1sbnM6eD0iYWRvYmU6bnM6bWV0YS8iPgogIDxyZGY6UkRGIHhtbG5zOnJkZj0iaHR0cDovL3d3dy53My5vcmcvMTk5OS8wMi8yMi1yZGYtc3ludGF4LW5zIyI+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIgogICAgICB4bWxuczpkYz0iaHR0cDovL3B1cmwub3JnL2RjL2VsZW1lbnRzLzEuMS8iCiAgICAgIHhtbG5zOnhtcD0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wLyI+CiAgICAgIDxkYzp0aXRsZT4KICAgICAgICA8cmRmOkFsdD4KICAgICAgICAgIDxyZGY6bGkgeG1sOmxhbmc9IngtZGVmYXVsdCI+KEJhY2tkcm9wKTwvcmRmOmxpPgogICAgICAgIDwvcmRmOkFsdD4KICAgICAgPC9kYzp0aXRsZT4KICAgICAgPGRjOmxhbmd1YWdlPgogICAgICAgIDxyZGY6QmFnPgogICAgICAgICAgPHJkZjpsaT4oZW4pPC9yZGY6bGk+CiAgICAgICAgPC9yZGY6QmFnPgogICAgICA8L2RjOmxhbmd1YWdlPgogICAgPC9yZGY6RGVzY3JpcHRpb24+CiAgICA8cmRmOkRlc2NyaXB0aW9uIHhtbG5zOnBkZnVhaWQ9Imh0dHA6Ly93d3cuYWlpbS5vcmcvcGRmdWEvbnMvaWQvIj4KICAgICAgPHBkZnVhaWQ6cGFydD4xPC9wZGZ1YWlkOnBhcnQ+CiAgICA8L3JkZjpEZXNjcmlwdGlvbj4KICA8L3JkZjpSREY+CjwveDp4bXBtZXRhPgo8P3hwYWNrZXQgZW5kPSJ3Ij8+CmVuZHN0cmVhbQplbmRvYmoKCjIgMCBvYmoKICA3MjgKZW5kb2JqCgozIDAgb2JqCiAgPDwgL051bXMgWyAwCiAgICAgICAgICAgICBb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2Zmq2dkvyCxQwwB0Sv4FjQjRIwplbmRzdHJlYW0KZW5kb2JqCgo1IDAgb2JqCiAgMjU2NwplbmRvYmoKCjYgMCBvYmoKICBbIC9JQ0NCYXNlZCA0IDAgUiBdCmVuZG9iagoKNyAwIG9iagogIDw8IC9MZW5ndGggOCAwIFIKICAgICAvUmFuZ2UgWyAwLjAwMDAwMCAxLjAwMDAwMCAwLjAwMDAwMCAxLjAwMDAwMCAwLjAwMDAwMCAxLjAwMDAwMCBdCiAgICAgL0RvbWFpbiBbIDAuMDAwMDAwIDEuMDAwMDAwIF0KICAgICAvRnVuY3Rpb25UeXBlIDQKICA+PgpzdHJlYW0KeyAgMS4wMDAwMDAgZXhjaCAxLjAwMDAwMCBleGNoIDEuMDAwMDAwIGV4Y2ggZHVwIDAuMDAwMDAwIGd0IHsgZXhjaCBwb3AgZXhjaCBwb3AgZXhjaCBwb3AgZHVwIDAuMDAwMDAwIHN1YiAwLjAwMDAwMCBtdWwgMS4wMDAwMDAgYWRkIGV4Y2ggZHVwIDAuMDAwMDAwIHN1YiAwLjAwMDAwMCBtdWwgMS4wMDAwMDAgYWRkIGV4Y2ggZHVwIDAuMDAwMDAwIHN1YiAwLjAwMDAwMCBtdWwgMS4wMDAwMDAgYWRkIGV4Y2ggfSBpZiBkdXAgMS4wMDAwMDAgZ3QgeyBleGNoIHBvcCBleGNoIHBvcCBleGNoIHBvcCAxLjAwMDAwMCBleGNoIDEuMDAwMDAwIGV4Y2ggMS4wMDAwMDAgZXhjaCB9IGlmIHBvcCB9CmVuZHN0cmVhbQplbmRvYmoKCjggMCBvYmoKICAzMzYKZW5kb2JqCgo5IDAgb2JqCiAgPDwgL0xlbmd0aCAxMCAwIFIKICAgICAvUmFuZ2UgWyAwLjAwMDAwMCAxLjAwMDAwMCBdCiAgICAgL0RvbWFpbiBbIDAuMDAwMDAwIDEuMDAwMDAwIF0KICAgICAvRnVuY3Rpb25UeXBlIDQKICA+PgpzdHJlYW0KeyAgMS4wMDAwMDAgZXhjaCBkdXAgMC4wMDAwMDAgZ3QgeyBleGNoIHBvcCBkdXAgMC4wMDAwMDAgc3ViIC0xLjAwMDAwMCBtdWwgMS4wMDAwMDAgYWRkIGV4Y2ggfSBpZiBkdXAgMS4wMDAwMDAgZ3QgeyBleGNoIHBvcCAwLjAwMDAwMCBleGNoIH0gaWYgcG9wIH0KZW5kc3RyZWFtCmVuZG9iagoKMTAgMCBvYmoKICAxNDkKZW5kb2JqCgoxMSAwIG9iagogIDw8IC9CQm94IFsgMC4wMDAwMDAgMC4wMDAwMDAgMzAuMDAwMDAwIDMwLjAwMDAwMCBdCiAgICAgL1Jlc291cmNlcyA8PCAvUGF0dGVybiA8PCAvUDEgPDwgL01hdHJpeCBbIDAuMDAwMDAwIC0yOS45OTk5OTggMjkuOTk5OTk4IDAuMDAwMDAwIC0yOS45OTk5OTggMzAuMDAwMDAwIF0KICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvU2hhZGluZyA8PCAvQ29vcmRzIFsgMC4wMDAwMDAgMC4wMDAwMDAgMS4wMDAwMDAgMC4wMDAwMDAgXQogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIC9Db2xvclNwYWNlIC9EZXZpY2VHcmF5CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgL0Z1bmN0aW9uIDkgMCBSCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgL0RvbWFpbiBbIDAuMDAwMDAwIDEuMDAwMDAwIF0KICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvU2hhZGluZ1R5cGUgMgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIC9FeHRlbmQgWyB0cnVlIHRydWUgXQogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgID4+CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgL1BhdHRlcm5UeXBlIDIKICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvVHlwZSAvUGF0dGVybgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgID4+ID4+ID4+CiAgICAgL1N1YnR5cGUgL0Zvcm0KICAgICAvTGVuZ3RoIDEyIDAgUgogICAgIC9Hcm91cCA8PCAvVHlwZSAvR3JvdXAKICAgICAgICAgICAgICAgL1MgL1RyYW5zcGFyZW5jeQogICAgICAgICAgICAgICAvQ1MgL0RldmljZUdyYXkKICAgICAgICAgICAgPj4KICAgICAvVHlwZSAvWE9iamVjdAogID4+CnN0cmVhbQovRGV2aWNlR3JheSBDUwovRGV2aWNlR3JheSBjcwoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgMC4wMDAwMDAgMC4wMDAwMDAgY20KMC4wMDAwMDAgMzAuMDAwMDAwIG0KMzAuMDAwMDAwIDMwLjAwMDAwMCBsCjMwLjAwMDAwMCAwLjAwMDAwMCBsCjAuMDAwMDAwIDAuMDAwMDAwIGwKMC4wMDAwMDAgMzAuMDAwMDAwIGwKaAovUGF0dGVybiBjcwovUDEgc2NuCmYKbgoKZW5kc3RyZWFtCmVuZG9iagoKMTIgMCBvYmoKICAyMTkKZW5kb2JqCgoxMyAwIG9iagogIDw8IC9UeXBlIC9YT2JqZWN0CiAgICAgL0xlbmd0aCAxNCAwIFIKICAgICAvR3JvdXAgPDwgL1R5cGUgL0dyb3VwCiAgICAgICAgICAgICAgIC9TIC9UcmFuc3BhcmVuY3kKICAgICAgICAgICAgICAgL0kgdHJ1ZQogICAgICAgICAgICA+PgogICAgIC9TdWJ0eXBlIC9Gb3JtCiAgICAgL1Jlc291cmNlcyA8PCAvUGF0dGVybiA8PCAvUDEgPDwgL01hdHJpeCBbIDAuMDAwMDAwIC0yOS45OTk5OTggMjkuOTk5OTk4IDAuMDAwMDAwIC0yOS45OTk5OTggMzAuMDAwMDAwIF0KICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvU2hhZGluZyA8PCAvQ29vcmRzIFsgMC4wMDAwMDAgMC4wMDAwMDAgMS4wMDAwMDAgMC4wMDAwMDAgXQogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIC9Db2xvclNwYWNlIDYgMCBSCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgL0Z1bmN0aW9uIDcgMCBSCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgL0RvbWFpbiBbIDAuMDAwMDAwIDEuMDAwMDAwIF0KICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvU2hhZGluZ1R5cGUgMgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgIC9FeHRlbmQgWyB0cnVlIHRydWUgXQogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgID4+CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgL1BhdHRlcm5UeXBlIDIKICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvVHlwZSAvUGF0dGVybgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgID4+ID4+CiAgICAgICAgICAgICAgICAgICAvRXh0R1N0YXRlIDw8IC9FMiA8PCAvU01hc2sgPDwgL1R5cGUgL01hc2sKICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvRyAxMSAwIFIKICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvUyAvTHVtaW5vc2l0eQogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgID4+CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvVHlwZSAvRXh0R1N0YXRlCiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICA+PgogICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAvRTEgPDwgL2NhIDAuMTQwMDAwID4+CiAgICAgICAgICAgICAgICAgICAgICAgICAgICAgID4+CiAgICAgICAgICAgICAgICA+PgogICAgIC9CQm94IFsgMC4wMDAwMDAgMC4wMDAwMDAgMzAuMDAwMDAwIDMwLjAwMDAwMCBdCiAgPj4Kc3RyZWFtCnEKL0UxIGdzCi9FMiBncwoxLjAwMDAwMCAwLjAwMDAwMCAtMC4wMDAwMDAgMS4wMDAwMDAgMC4wMDAwMDAgMC4wMDAwMDAgY20KL1BhdHRlcm4gY3MKL1AxIHNjbgowLjAwMDAwMCAzMC4wMDAwMDAgbQozMC4wMDAwMDAgMzAuMDAwMDAwIGwKMzAuMDAwMDAwIDAuMDAwMDAwIGwKMC4wMDAwMDAgMC4wMDAwMDAgbAowLjAwMDAwMCAzMC4wMDAwMDAgbApoCmYKbgpRCgplbmRzdHJlYW0KZW5kb2JqCgoxNCAwIG9iagogIDIwNwplbmRvYmoKCjE1IDAgb2JqCiAgPDwgL1hPYmplY3QgPDwgL1gxIDEzIDAgUiA+PgogICAgIC9FeHRHU3RhdGUgPDwgL0UyIDw8IC9jYSAxLjAwMDAwMCA+PgogICAgICAgICAgICAgICAgICAgL0UxIDw8IC9CTSAvTm9ybWFsID4+CiAgICAgICAgICAgICAgICA+PgogICAgIC9Db2xvclNwYWNlIDw8IC9DMSA2IDAgUiA+PgogID4+CmVuZG9iagoKMTYgMCBvYmoKICA8PCAvTGVuZ3RoIDE3IDAgUiA+PgpzdHJlYW0KL0MxIENTCi9DMSBjcwovQXJ0aWZhY3QgQk1DCnEKL0UxIGdzCi9FMiBncwovWDEgRG8KUQpFTUMKCmVuZHN0cmVhbQplbmRvYmoKCjE3IDAgb2JqCiAgNTcKZW5kb2JqCgoxOCAwIG9iagogIDw8IC9LaWRzIFsgMTkgMCBSIF0KICAgICAvQ291bnQgMQogICAgIC9UeXBlIC9QYWdlcwogID4+CmVuZG9iagoKMTkgMCBvYmoKICA8PCAvQW5ub3RzIFtdCiAgICAgL1BhcmVudCAxOCAwIFIKICAgICAvUmVzb3VyY2VzIDE1IDAgUgogICAgIC9NZWRpYUJveCBbIDAuMDAwMDAwIDAuMDAwMDAwIDMwLjAwMDAwMCAzMC4wMDAwMDAgXQogICAgIC9UeXBlIC9QYWdlCiAgICAgL1RhYnMgL1MKICAgICAvU3RydWN0UGFyZW50cyAwCiAgICAgL0NvbnRlbnRzIDE2IDAgUgogID4+CmVuZG9iagoKMjAgMCBvYmoKICA8PCAvUCAyMSAwIFIKICAgICAvUyAvUGFydAogICAgIC9QZyAxOSAwIFIKICAgICAvVHlwZSAvU3RydWN0RWxlbQogID4+CmVuZG9iagoKMjEgMCBvYmoKICA8PCAvSyBbIDIwIDAgUiBdCiAgICAgL1AgMjIgMCBSCiAgICAgL1MgL0RvY3VtZW50CiAgICAgL1R5cGUgL1N0cnVjdEVsZW0KICA+PgplbmRvYmoKCjIyIDAgb2JqCiAgPDwgL1BhcmVudFRyZWVOZXh0S2V5IDEKICAgICAvUGFyZW50VHJlZSAzIDAgUgogICAgIC9LIFsgMjEgMCBSIF0KICAgICAvVHlwZSAvU3RydWN0VHJlZVJvb3QKICA+PgplbmRvYmoKCjIzIDAgb2JqCiAgPDwgL01hcmtJbmZvIDw8IC9NYXJrZWQgdHJ1ZSA+PgogICAgIC9NZXRhZGF0YSAxIDAgUgogICAgIC9WaWV3ZXJQcmVmZXJlbmNlcyA8PCAvRGlzcGxheURvY1RpdGxlIHRydWUgPj4KICAgICAvSW5mbyA8PCAvUHJvZHVjZXIgKEZpZ21hKQogICAgICAgICAgICAgIC9UaXRsZSAoQmFja2Ryb3ApCiAgICAgICAgICAgPj4KICAgICAvU3RydWN0VHJlZVJvb3QgMjIgMCBSCiAgICAgL0xhbmcgKGVuKQogICAgIC9QYWdlcyAxOCAwIFIKICAgICAvVHlwZSAvQ2F0YWxvZwogID4+CmVuZG9iagoKeHJlZgowIDI0CjAwMDAwMDAwMDAgNjU1MzUgZg0KMDAwMDAwMDAxNSAwMDAwMCBuDQowMDAwMDAwODQxIDAwMDAwIG4NCjAwMDAwMDA4NjMgMDAwMDAgbg0KMDAwMDAwMDk1MSAwMDAwMCBuDQowMDAwMDAzNjM4IDAwMDAwIG4NCjAwMDAwMDM2NjEgMDAwMDAgbg0KMDAwMDAwMzY5OSAwMDAwMCBuDQowMDAwMDA0MjE5IDAwMDAwIG4NCjAwMDAwMDQyNDEgMDAwMDAgbg0KMDAwMDAwNDUzOSAwMDAwMCBuDQowMDAwMDA0NTYyIDAwMDAwIG4NCjAwMDAwMDU4MDUgMDAwMDAgbg0KMDAwMDAwNTgyOCAwMDAwMCBuDQowMDAwMDA3NDg0IDAwMDAwIG4NCjAwMDAwMDc1MDcgMDAwMDAgbg0KMDAwMDAwNzY5NSAwMDAwMCBuDQowMDAwMDA3ODEwIDAwMDAwIG4NCjAwMDAwMDc4MzIgMDAwMDAgbg0KMDAwMDAwNzkwOCAwMDAwMCBuDQowMDAwMDA4MTIxIDAwMDAwIG4NCjAwMDAwMDgyMTEgMDAwMDAgbg0KMDAwMDAwODMwOCAwMDAwMCBuDQowMDAwMDA4NDI1IDAwMDAwIG4NCnRyYWlsZXIKPDwgL0lEIFsgKDI0N1wwNzIzMikgKDI0N1wwNzIzMikgXQogICAvUm9vdCAyMyAwIFIKICAgL1NpemUgMjQKPj4Kc3RhcnR4cmVmCjg3MTUKJSVFT0Y=",
        "texture": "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Uk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAAJcEhZcwAAITgAACE4AUWWMWAAAAT1aVRYdFhNTDpjb20uYWRvYmUueG1wAAAAAAA8P3hwYWNrZXQgYmVnaW49Iu+7vyIgaWQ9Ilc1TTBNcENlaGlIenJlU3pOVGN6a2M5ZCI/PiA8eDp4bXBtZXRhIHhtbG5zOng9ImFkb2JlOm5zOm1ldGEvIiB4OnhtcHRrPSJBZG9iZSBYTVAgQ29yZSA5LjEtYzAwMSA3OS4xNDYyODk5Nzc3LCAyMDIzLzA2LzI1LTIzOjU3OjE0ICAgICAgICAiPiA8cmRmOlJERiB4bWxuczpyZGY9Imh0dHA6Ly93d3cudzMub3JnLzE5OTkvMDIvMjItcmRmLXN5bnRheC1ucyMiPiA8cmRmOkRlc2NyaXB0aW9uIHJkZjphYm91dD0iIiB4bWxuczp4bXA9Imh0dHA6Ly9ucy5hZG9iZS5jb20veGFwLzEuMC8iIHhtbG5zOmRjPSJodHRwOi8vcHVybC5vcmcvZGMvZWxlbWVudHMvMS4xLyIgeG1sbnM6cGhvdG9zaG9wPSJodHRwOi8vbnMuYWRvYmUuY29tL3Bob3Rvc2hvcC8xLjAvIiB4bWxuczp4bXBNTT0iaHR0cDovL25zLmFkb2JlLmNvbS94YXAvMS4wL21tLyIgeG1sbnM6c3RFdnQ9Imh0dHA6Ly9ucy5hZG9iZS5jb20veGFwLzEuMC9zVHlwZS9SZXNvdXJjZUV2ZW50IyIgeG1wOkNyZWF0b3JUb29sPSJBZG9iZSBQaG90b3Nob3AgMjUuMCAoTWFjaW50b3NoKSIgeG1wOkNyZWF0ZURhdGU9IjIwMjYtMDMtMTBUMTA6MTQ6NTErMDE6MDAiIHhtcDpNb2RpZnlEYXRlPSIyMDI2LTAzLTEwVDEwOjI5OjMwKzAxOjAwIiB4bXA6TWV0YWRhdGFEYXRlPSIyMDI2LTAzLTEwVDEwOjI5OjMwKzAxOjAwIiBkYzpmb3JtYXQ9ImltYWdlL3BuZyIgcGhvdG9zaG9wOkNvbG9yTW9kZT0iMyIgeG1wTU06SW5zdGFuY2VJRD0ieG1wLmlpZDo4OTQ1NWNjZS0yYmFlLTQ0NTEtYTQ4NS00ZTU5MDk2ZmVkNWIiIHhtcE1NOkRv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",
    ]
    private static var icons=[String:UIImage]()
    static func get(_ key:String)->UIImage {
        if let item=icons[key] { return item }
        let bytes = Data(base64Encoded:encoded[key]!)!
        if key == "texture" {
            let item=UIImage(data:bytes,scale:3)!
            icons[key] = item
            return item
        }
        let doc = CGPDFDocument(CGDataProvider(data:bytes as CFData)!)!
        let page = doc.page(at:1)!
        let box = page.getBoxRect(.mediaBox)
        let fmt=UIGraphicsImageRendererFormat()
        fmt.scale=4
        let image=UIGraphicsImageRenderer(size:box.size,format:fmt).image { renderer in
            let ctx=renderer.cgContext
            ctx.translateBy(x:0,y:box.height)
            ctx.scaleBy(x:1,y:-1)
            ctx.drawPDFPage(page)
        }
        icons[key]=image
        return image
    }
    static func draw(_ key:String, _ size:CGFloat, _ color:Color) -> some View {
        Image(uiImage:get(key)).renderingMode(.template).resizable().scaledToFit().frame(width:size,height:size).foregroundStyle(color)
    }
    static func square(_ key:String, _ size:CGFloat = 30, _ color:Color=Color(red:10.0/255,green:132.0/255,blue:1.0))->some View {
        ZStack {
            color
            Image(uiImage:get("gradient")).resizable().blendMode(.plusLighter)
            Image(uiImage:get("texture")).resizable().blendMode(.overlay)
            draw(key,size,.white)
        }.frame(width:size,height:size).compositingGroup()
            .clipShape(RoundedRectangle(cornerRadius:size*8/30,style:.circular))
    }
}
