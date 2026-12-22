import AVFoundation
import SwiftUI
import VideoToolbox

// A silent clip of the pet's actual rig. Decode only while the welcome page
// is on screen. Poses, the pointer and the example share one presentation time.
struct WelcomeFrame {
    let seconds:Double
    let image:CGImage?
    enum Beat {case welcome, chat, calendar, summary}
    var beat:Beat {
        switch seconds {
        case ..<2.16:return .welcome
        case ..<5.02:return .chat
        case ..<7.64:return .calendar
        default:return .summary
        }
    }
}

final class WelcomeFilm {
    private let reader:AVAssetReader
    private let output:AVAssetReaderTrackOutput
    init(still:Double?=nil) async throws {
        guard let url=Bundle.main.url(forResource:"Welcome",withExtension:"mov") else {throw CocoaError(.fileNoSuchFile)}
        let movie=AVURLAsset(url:url)
        guard let track=try await movie.loadTracks(withMediaType:.video).first else {throw CocoaError(.fileReadCorruptFile)}
        try Task.checkCancellation()
        reader=try AVAssetReader(asset:movie)
        output=AVAssetReaderTrackOutput(track:track,outputSettings:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        output.alwaysCopiesSampleData=false
        if let still {
            reader.timeRange=CMTimeRange(start:CMTime(seconds:still,preferredTimescale:3600),duration:CMTime(seconds:0.3,preferredTimescale:3600))
        }
        reader.add(output)
        guard reader.startReading() else {throw reader.error ?? CocoaError(.fileReadCorruptFile)}
    }
    func next() throws ->WelcomeFrame? {
        try autoreleasepool {
            guard let sample=output.copyNextSampleBuffer() else {
                if reader.status == .completed {return nil}
                throw reader.error ?? CocoaError(.fileReadCorruptFile)
            }
            var result:CGImage?
            guard let pixels=CMSampleBufferGetImageBuffer(sample),
                  VTCreateCGImageFromCVPixelBuffer(pixels,options:nil,imageOut:&result)==noErr,let result else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return WelcomeFrame(seconds:CMSampleBufferGetPresentationTimeStamp(sample).seconds,image:result)
        }
    }
    deinit {reader.cancelReading()}

    static func play(still:Double?,show:@MainActor (WelcomeFrame)->Void) async throws {
        let film=try await WelcomeFilm(still:still)
        let clock=ContinuousClock()
        var start:ContinuousClock.Instant?
        while !Task.isCancelled, let frame=try film.next() {
            if let still {
                await show(WelcomeFrame(seconds:still,image:frame.image))
                return
            }
            let origin=start ?? clock.now
            start=origin
            let due=origin.advanced(by:.seconds(frame.seconds))
            if clock.now>due.advanced(by:.milliseconds(60)) && frame.seconds<8.9 {continue}
            try await clock.sleep(until:due)
            await show(frame)
        }
    }
}

struct WelcomeTour:View {
    let avatar:NSImage?
    var preview:WelcomeFrame?=nil
    let reduce:Bool
    @State private var playID=0
    @State private var still:Double?
    @State private var nearHat=false
    @State private var frame=WelcomeFrame(seconds:0,image:nil)
    private var current:WelcomeFrame {preview ?? (reduce && frame.image == nil ? WelcomeFrame(seconds:still ?? 9,image:nil):frame)}
    private var time:Double {current.seconds}
    private var beat:WelcomeFrame.Beat {current.beat}
    private var interactive:Bool {still != nil || reduce || beat == .summary}
    private func seek(_ target:Double?){
        still=target
        playID+=1
    }
    private func ease(_ begin:Double,_ end:Double)->Double {
        let u=min(1,max(0,(time-begin)/(end-begin)))
        return u*u*(3-2*u)
    }
    var body:some View {
        ZStack(alignment:.topLeading) {
            backdrop
            if let image=current.image {
                Image(decorative:image,scale:2.4).resizable().frame(width:220,height:240)
            } else if let avatar {
                Image(nsImage:avatar).resizable().frame(width:220,height:385).frame(height:240,alignment:.top).clipped().accessibilityHidden(true)
            }
            ZStack(alignment:.topLeading){
                shortcut(.chat,symbol:"ellipsis.bubble",name:"对话",y:43)
                shortcut(.calendar,symbol:"calendar",name:"日历",y:92)
            }.frame(width:98,height:126).contentShape(Rectangle())
                .onHover{nearHat=$0}.offset(x:146)
            if !interactive {cursor}
            message
            if !reduce && interactive {
                Button {seek(nil)} label:{
                    Image(systemName:"arrow.counterclockwise").font(.system(size:15,weight:.semibold))
                        .foregroundColor(.moss).frame(width:32,height:32)
                        .background(Color.card.opacity(0.78),in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("重播教程").help("重播教程")
                    .position(x:494,y:29)
            }
        }
        .frame(width:526,height:240).clipped()
        .task(id:playID){
            guard preview==nil else {return}
            do {
                try await WelcomeFilm.play(still:still ?? (reduce ? 8.87:nil)){newFrame in
                    if !Task.isCancelled {frame=newFrame}
                }
            } catch {
                if !Task.isCancelled {frame=WelcomeFrame(seconds:still ?? 9,image:nil)}
            }
        }
        .onChange(of:reduce){_ in seek(nil)}
    }

    private var backdrop:some View {
        ZStack(alignment:.topLeading) {
            LinearGradient(colors:[Color(light:0xe1ebcd,dark:0x36442e),.sidebar,Color(light:0xf7f3dd,dark:0x353126)],
                           startPoint:.bottomLeading,endPoint:.topTrailing)
            Circle().fill(Color(light:0xfaf7de,dark:0x4b5433)).frame(width:208,height:208)
                .position(x:106,y:121)
            ForEach(0..<3){i in
                let k=Double(i)
                Image(systemName:"sparkle").font(.system(size:[16,10,13][i]))
                    .foregroundStyle(Color(light:0xc9963b,dark:0xffdd8a))
                    .scaleEffect(1+0.13*sin(4*time+2*k))
                    .position(x:[41,27,164][i],y:[65,86,22][i])
            }
        }.frame(width:526,height:240).accessibilityHidden(true)
    }

    // Same order, symbols and colours as the two buttons on PetSurface.
    private func shortcut(_ target:WelcomeFrame.Beat,symbol:String,name:String,y:CGFloat)->some View {
        let isChat=target == .chat
        let entry=isChat ? 1.31:1.46
        let visible=interactive || nearHat ? 1:ease(entry,entry+0.25)
        let hover=beat==target
        let hit=isChat ? 2.11:4.97
        let pulse=interactive ? 1:ease(hit,hit+0.48)
        let press=interactive ? 0:ease(hit-0.11,hit)*ease(hit+0.15,hit)
        let accent=Color(light:0xcfe6a1,dark:0xd8efae)
        return Button {seek(isChat ? 3.2:6.12)} label:{
            ZStack {
                Circle().fill(Color(red:0.23,green:0.15,blue:0.13).opacity(hover ? 0.94:0.74))
                Circle().stroke(hover ? accent:Color.white.opacity(0.74),lineWidth:hover ? 2:1)
                Image(systemName:symbol).font(.system(size:18,weight:.semibold))
                    .foregroundColor(hover ? accent:Color(light:0xfff8e3,dark:0xfff8e3))
                if !interactive {
                    Circle().stroke(Color.moss.opacity(0.65),lineWidth:1.5)
                        .scaleEffect(1+0.48*pulse).opacity((1-pulse)*ease(hit-0.01,hit+0.06))
                }
            }.frame(width:38,height:38).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel("演示"+name).help("查看"+name+"示例")
        .scaleEffect((0.74+0.26*visible)*(1-0.09*press))
        .opacity(visible).position(x:66,y:y+8*(1-visible)).allowsHitTesting(visible>0.7)
    }

    private var cursor:some View {
        let reach=ease(0.42,1.59)
        let slide=ease(4.41,4.94)
        let opacity=ease(0.30,0.55)*ease(2.77,2.42)+ease(4.18,4.39)*ease(5.61,5.25)
        let x=242-20*reach-22*sin(reach*Double.pi)+7*sin(slide*Double.pi)
        let y=199-145*reach+49*slide
        return ZStack {
            ForEach(0..<8){i in
                let angle=Double(i)*Double.pi/4
                Image(systemName:"cursorarrow").foregroundColor(.white)
                    .offset(x:1.25*cos(angle),y:1.25*sin(angle))
            }
            Image(systemName:"cursorarrow").foregroundColor(.black)
        }.font(.system(size:20,weight:.medium)).shadow(color:.black.opacity(0.16),radius:2,y:2)
            .position(x:x,y:y).opacity(opacity).allowsHitTesting(false).accessibilityHidden(true)
    }

    private var message:some View {
        let enter=beat == .chat ? 2.16 : beat == .calendar ? 5.02 : beat == .summary ? 7.64 : 0.0
        let leave=beat == .welcome ? 2.16 : beat == .chat ? 5.02 : beat == .calendar ? 7.64 : 10.0
        let appear=still != nil || reduce || beat == .welcome ? 1:ease(enter,enter+0.22)
        let fade=still != nil || reduce ? 1:ease(leave,leave-0.15)
        let example=interactive ? 1:ease(enter+0.25,enter+0.60)
        return VStack(alignment:.leading,spacing:11) {
            switch beat {
            case .welcome:
                Text("欢迎来到花店").font(.system(size:27,weight:.bold))
                Text("把鼠标移到我的右上角").font(.system(size:17,weight:.medium)).foregroundColor(.moss)
            case .chat,.calendar:
                let chat=beat == .chat
                Text(chat ? "对话":"日历").font(.system(size:26,weight:.bold))
                Text(chat ? "和我聊天、记待办、设提醒":"查看日程，也能改时间")
                    .font(.system(size:17,weight:.medium)).foregroundColor(.moss)
                Group {
                    if chat {
                        Text("明早九点提醒我取花").font(.system(size:16,weight:.medium))
                            .padding(.horizontal,15).frame(height:45)
                            .background(Color.card,in:RoundedRectangle(cornerRadius:15))
                            .overlay(alignment:.bottomLeading){
                                Path{p in
                                    p.move(to:CGPoint(x:5,y:0));p.addLine(to:CGPoint(x:-4,y:13))
                                    p.addLine(to:CGPoint(x:18,y:9));p.closeSubpath()
                                }.fill(Color.card).frame(width:18,height:14)
                            }
                    } else {
                        HStack(spacing:10){
                            Capsule().fill(Color.moss).frame(width:4,height:27)
                            Text("明天").foregroundColor(.muted)
                            Text("09:00").monospacedDigit().fontWeight(.semibold)
                            Text("取花").fontWeight(.medium)
                        }.font(.system(size:16)).padding(.horizontal,14).frame(height:48)
                            .background(Color.card,in:RoundedRectangle(cornerRadius:12))
                    }
                }.shadow(color:.black.opacity(0.06),radius:4,y:3).padding(.top,7)
                    .offset(y:9*(1-example)).opacity(example)
            case .summary:
                HStack(spacing:8){
                    Text("对话").bold()
                    Text("聊天、记待办、设提醒").foregroundColor(.moss)
                }.frame(height:38)
                HStack(spacing:8){
                    Text("日历").bold()
                    Text("查看和修改日程").foregroundColor(.moss)
                }.frame(height:38)
                Text("鼠标移到我的右上角，\n就能找到它们。")
                    .font(.system(size:19,weight:.semibold)).lineSpacing(4).padding(.top,13)
            }
        }.font(.system(size:15)).foregroundColor(.ink).fixedSize()
            .padding(.leading,beat == .summary ? 245:260)
            .padding(.top,beat == .welcome ? 84 : beat == .summary ? 24:49)
            .offset(x:9*(1-appear)-5*(1-fade)).opacity(appear*fade).allowsHitTesting(false)
    }
}
