import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

// MARK: - Estado (salvo automaticamente)

enum Phase: Equatable { case stopped, preparing, counting(Int), rolling }

final class Model: ObservableObject {
    private let d = UserDefaults.standard

    @Published var text: String { didSet { d.set(text, forKey: "text") } }
    @Published var speed: Double { didSet { d.set(speed, forKey: "speed") } }          // pontos por segundo
    @Published var fontSize: Double { didSet { d.set(fontSize, forKey: "fontSize") } }
    @Published var bgOpacity: Double { didSet { d.set(bgOpacity, forKey: "bgOpacity") } }
    @Published var textOpacity: Double { didSet { d.set(textOpacity, forKey: "textOpacity") } }
    @Published var countdown: Bool { didSet { d.set(countdown, forKey: "countdown") } }
    @Published var readingLine: Bool { didSet { d.set(readingLine, forKey: "readingLine") } }
    @Published var showTime: Bool { didSet { d.set(showTime, forKey: "showTime") } }
    @Published var hideFromCapture: Bool { didSet { d.set(hideFromCapture, forKey: "hideFromCapture") } }
    /// Rola acompanhando a voz em vez da velocidade fixa.
    @Published var followVoice: Bool { didSet { d.set(followVoice, forKey: "followVoice"); stop(); message = nil } }
    @Published var message: String?
    @Published private(set) var phase = Phase.stopped
    @Published var editing = false
    @Published var secondsLeft = 0
    private var countdownTimer: Timer?
    /// A leitura por voz terminou: a próxima tomada volta ao início, a menos que a pessoa role o texto.
    var readToEnd = false
    private var stopVoice: (() -> Void)?
    private(set) var matcher = ScriptMatcher("")
    private var heardTotal = 0, ignoredWords = 0
    private var rollStart = Date(), rollStartWord = 0, lastHeard = Date()

    static var voiceSupported: Bool { if #available(macOS 26, *) { return true } else { return false } }
    weak var scroller: PrompterText.Coordinator?

    init() {
        // Até a 1.3.1 o app tinha outro identificador: traz o roteiro e os ajustes de lá.
        if d.object(forKey: "text") == nil, let old = d.persistentDomain(forName: "local.teleprompter") {
            for (key, value) in old where d.object(forKey: key) == nil { d.set(value, forKey: key) }
        }
        d.register(defaults: ["text": "", "speed": 40.0, "fontSize": 34.0,
                              "bgOpacity": 0.7, "textOpacity": 1.0,
                              "countdown": true, "readingLine": true, "showTime": true, "hideFromCapture": true,
                              "followVoice": false])
        text = d.string(forKey: "text") ?? ""
        speed = d.double(forKey: "speed")
        fontSize = d.double(forKey: "fontSize")
        bgOpacity = d.double(forKey: "bgOpacity")
        textOpacity = d.double(forKey: "textOpacity")
        countdown = d.bool(forKey: "countdown")
        readingLine = d.bool(forKey: "readingLine")
        showTime = d.bool(forKey: "showTime")
        followVoice = Self.voiceSupported && d.bool(forKey: "followVoice")
        hideFromCapture = d.bool(forKey: "hideFromCapture")
        editing = text.isEmpty
    }

    /// Botão, espaço e atalho global passam por aqui. Acionar durante a contagem cancela.
    func togglePlay() {
        guard phase == .stopped else { return stop() }
        guard !text.isEmpty else { return }
        editing = false
        message = nil
        if readToEnd || scroller?.atEnd == true { scroller?.scrollToStart() }
        readToEnd = false
        if followVoice { startVoice() } else { begin() }
    }

    func stop() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        stopVoice?()
        stopVoice = nil
        if followVoice && phase == .rolling && nearEnd { readToEnd = true }
        if phase != .stopped { phase = .stopped }
    }

    private func begin() { if countdown { count(3) } else { roll() } }

    private func roll() {
        if followVoice { syncVoice() }
        phase = .rolling
    }

    private func count(_ n: Int) {
        guard n > 0 else { countdownTimer = nil; return roll() }
        phase = .counting(n)
        let t = Timer(timeInterval: 1, repeats: false) { [weak self] _ in self?.count(n - 1) }
        RunLoop.main.add(t, forMode: .common)
        countdownTimer = t
    }

    // MARK: Voz

    private func startVoice() {
        guard #available(macOS 26, *) else { return }
        phase = .preparing
        matcher = ScriptMatcher(text)
        heardTotal = 0
        let voice = VoiceListener()
        voice.onStatus = { [weak self] in self?.message = $0 }
        voice.onReady = { [weak self] in self?.message = nil; self?.begin() }
        voice.onError = { [weak self] in self?.stop(); self?.message = $0 }
        voice.onWords = { [weak self] words, total in
            guard let self else { return }
            self.heardTotal = total
            self.lastHeard = Date()
            let new = total - self.ignoredWords
            guard self.phase == .rolling, new > 0 else { return }
            self.matcher.hear(Array(words.suffix(new)))
        }
        stopVoice = { voice.stop() }
        voice.start(script: text, file: d.string(forKey: "voiceFile"))
    }

    /// Alinha a posição da leitura com o que está na tela e esquece o que foi dito antes.
    func syncVoice() {
        matcher.seek(toCharacter: scroller?.characterAtReadingLine() ?? 0)
        ignoredWords = heardTotal
        rollStart = Date()
        lastHeard = Date()
        rollStartWord = matcher.position
    }

    private var nearEnd: Bool { matcher.position > 0 && matcher.words.count - matcher.position <= 2 }

    /// Leu tudo, ou faltam até 2 palavras (talvez não reconhecidas) e a pessoa parou de falar.
    var voiceFinished: Bool { matcher.finished || (nearEnd && Date().timeIntervalSince(lastHeard) > 2.5) }

    /// Ritmo medido durante a leitura; no começo, uma estimativa.
    var voiceSecondsLeft: Double {
        let read = Double(matcher.position - rollStartWord), elapsed = Date().timeIntervalSince(rollStart)
        let pace = read >= 10 && phase == .rolling ? min(5, max(1, read / elapsed)) : 2.5
        return Double(matcher.words.count - matcher.position) / pace
    }

    func toggleEdit() { stop(); editing.toggle() }
    func changeSpeed(_ delta: Double) { speed = min(200, max(5, speed + delta)) }

    func restart() {
        if case .counting = phase { stop() }
        scroller?.scrollToStart()
        if followVoice && phase == .rolling { syncVoice() }
    }

    func pasteAll() {
        guard let s = NSPasteboard.general.string(forType: .string) else { return }
        stop()
        editing = false
        text = s
        scroller?.scrollToStart()
    }
}

// MARK: - Texto

final class PrompterTextView: NSTextView {
    // Fora do modo de edição, arrastar o texto move a janela.
    override func mouseDown(with event: NSEvent) {
        if isEditable { super.mouseDown(with: event) } else { window?.performDrag(with: event) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct PrompterText: NSViewRepresentable {
    static let inset: CGFloat = 34
    @ObservedObject var model: Model

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeNSView(context: Context) -> NSScrollView {
        let sv = NSScrollView()
        sv.drawsBackground = false
        sv.hasVerticalScroller = false
        sv.automaticallyAdjustsContentInsets = false

        let tv = PrompterTextView(frame: .zero)
        _ = tv.layoutManager // força TextKit 1: altura exata, sem estimativas em textos longos
        tv.drawsBackground = false
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isVerticallyResizable = true
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainerInset = NSSize(width: 24, height: PrompterText.inset)
        tv.insertionPointColor = .white
        tv.delegate = context.coordinator
        sv.documentView = tv

        model.scroller = context.coordinator
        context.coordinator.start(sv)
        return sv
    }

    func updateNSView(_ sv: NSScrollView, context: Context) {
        guard let tv = sv.documentView as? NSTextView else { return }
        let c = context.coordinator
        if tv.string != model.text { tv.string = model.text; c.style = nil }

        let style = [model.fontSize, model.textOpacity]
        if c.style != style {
            c.style = style
            let p = NSMutableParagraphStyle()
            p.lineSpacing = model.fontSize * 0.2
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: model.fontSize, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(model.textOpacity),
                .paragraphStyle: p,
            ]
            tv.defaultParagraphStyle = p
            tv.typingAttributes = attrs
            tv.textStorage?.setAttributes(attrs, range: NSRange(location: 0, length: tv.string.utf16.count))
        }

        if tv.isEditable != model.editing || c.first {
            c.first = false
            tv.isEditable = model.editing
            tv.isSelectable = model.editing
            let target: NSResponder? = model.editing ? tv : nil
            DispatchQueue.main.async { tv.window?.makeFirstResponder(target) }
        }
    }

    static func dismantleNSView(_ sv: NSScrollView, coordinator: Coordinator) { coordinator.timer?.invalidate() }

    final class Coordinator: NSObject, NSTextViewDelegate {
        let model: Model
        var style: [Double]?
        var first = true
        var timer: Timer?
        private var pos: CGFloat = 0
        private var last = CACurrentMediaTime()
        private weak var sv: NSScrollView?
        private let mask = CAGradientLayer()

        init(_ m: Model) { model = m }

        func textDidChange(_ n: Notification) {
            if let tv = n.object as? NSTextView { model.text = tv.string }
        }

        // MARK: Geometria

        private var lineHeight: CGFloat { model.fontSize * 1.2 }

        /// Altura da linha de leitura, a partir do topo da janela.
        private var readingY: CGFloat { max(PrompterText.inset + lineHeight / 2, (sv?.bounds.height ?? 0) * 0.32) }

        private var startY: CGFloat { -(sv?.contentInsets.top ?? 0) }

        private var endY: CGFloat {
            guard let sv, let tv = sv.documentView as? NSTextView,
                  let lm = tv.layoutManager, let tc = tv.textContainer else { return 0 }
            lm.ensureLayout(for: tc) // sem custo quando o layout já está pronto
            let height = lm.usedRect(for: tc).height + 2 * PrompterText.inset
            return max(startY, height + sv.contentInsets.bottom - sv.contentView.bounds.height)
        }

        var atEnd: Bool { (sv?.contentView.bounds.origin.y ?? 0) >= endY - 1 }

        func scrollToStart() { scroll(to: startY) }

        private func scroll(to y: CGFloat) {
            guard let sv else { return }
            pos = y
            let scale = sv.window?.backingScaleFactor ?? 2 // alinha aos pixels: texto nítido
            sv.contentView.scroll(to: NSPoint(x: 0, y: (y * scale).rounded() / scale))
            sv.reflectScrolledClipView(sv.contentView)
        }

        /// Espaço em cima e embaixo para a primeira e a última linha alcançarem a linha de leitura.
        private func updateInsets(_ sv: NSScrollView) {
            let h = sv.bounds.height
            let center = PrompterText.inset + lineHeight / 2
            let top = model.readingLine ? (readingY - center).rounded() : 0
            let bottom = max(0, (model.readingLine ? h - readingY - center : h / 2).rounded())
            guard sv.contentInsets.top != top || sv.contentInsets.bottom != bottom else { return }
            let wasAtStart = sv.contentView.bounds.origin.y <= startY + 1
            sv.contentInsets = NSEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
            if wasAtStart { scrollToStart() }
        }

        /// Escurece o que está fora da linha de leitura.
        private func updateMask(_ sv: NSScrollView) {
            guard model.readingLine, !model.editing, sv.bounds.height > 0 else {
                if sv.layer?.mask != nil { sv.layer?.mask = nil }
                return
            }
            let h = sv.bounds.height
            let half = lineHeight * 0.85, fade = lineHeight * 0.4
            let stops = [readingY - half - fade, readingY - half, readingY + half, readingY + half + fade]
                .map { NSNumber(value: Double(min(1, max(0, $0 / h)))) }
            guard mask.frame != sv.bounds || mask.locations != stops || sv.layer?.mask == nil else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let dim = CGColor(gray: 1, alpha: 0.35), full = CGColor(gray: 1, alpha: 1)
            mask.colors = [dim, full, full, dim]
            mask.locations = stops
            let flipped = sv.layer?.isGeometryFlipped ?? false
            mask.startPoint = CGPoint(x: 0, y: flipped ? 0 : 1)
            mask.endPoint = CGPoint(x: 0, y: flipped ? 1 : 0)
            mask.frame = sv.bounds
            sv.layer?.mask = mask
            CATransaction.commit()
        }

        // MARK: Voz

        /// Primeiro caractere da linha que está na linha de leitura.
        func characterAtReadingLine() -> Int {
            guard let sv, let tv = sv.documentView as? NSTextView,
                  let lm = tv.layoutManager, let tc = tv.textContainer, lm.numberOfGlyphs > 0 else { return 0 }
            let y = sv.contentView.bounds.origin.y
            if y <= startY + 1 { return 0 }
            let glyph = lm.glyphIndex(for: NSPoint(x: 0, y: y + readingY - PrompterText.inset), in: tc)
            var line = NSRange()
            lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &line)
            return lm.characterIndexForGlyph(at: line.location)
        }

        /// Rolagem que deixa a palavra atual na linha de leitura.
        private func voiceTarget(_ end: CGFloat) -> CGFloat {
            let m = model.matcher
            guard let tv = sv?.documentView as? NSTextView, let lm = tv.layoutManager, !m.words.isEmpty else { return pos }
            // Uma palavra à frente, para compensar o atraso do reconhecimento.
            let char = m.words[min(m.position + 1, m.words.count - 1)].range.location
            guard char < tv.string.utf16.count else { return pos }
            let line = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: char), effectiveRange: nil)
            return min(end, max(startY, line.minY + lineHeight / 2 + PrompterText.inset - readingY))
        }

        // MARK: Rolagem

        func start(_ sv: NSScrollView) {
            self.sv = sv
            sv.wantsLayer = true
            let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }

        private func tick() {
            let now = CACurrentMediaTime()
            let dt = min(now - last, 0.1)
            last = now
            guard let sv, sv.window != nil else { return }
            updateInsets(sv)
            updateMask(sv)

            // Respeita rolagem manual feita com o trackpad.
            let y = sv.contentView.bounds.origin.y
            let moved = abs(y - pos) > 2
            if moved { pos = y; model.readToEnd = false }
            let end = endY
            if model.phase == .rolling && model.followVoice {
                if moved { model.syncVoice() }
                let target = voiceTarget(end)
                if abs(target - pos) > 0.3 { scroll(to: pos + (target - pos) * (1 - exp(-4 * dt))) }
                if model.voiceFinished { model.stop() }
            } else if model.phase == .rolling {
                scroll(to: min(end, pos + model.speed * dt))
                if pos >= end { model.stop() }
            }
            let seconds = model.followVoice && model.phase == .rolling
                ? model.voiceSecondsLeft : max(0, end - pos) / model.speed
            let left = Int(seconds.rounded(.up))
            if left != model.secondsLeft { model.secondsLeft = left }
        }
    }
}

// MARK: - Grabber

/// Área que move a janela ao ser arrastada, inclusive no modo de edição.
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    }
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}
}

extension View {
    /// Dica ao passar o mouse. Abre em janela própria, que apareceria na gravação: some quando "Ocultar" está ligado.
    func tip(_ text: String) -> some View { modifier(Tip(text: text)) }
}

private struct Tip: ViewModifier {
    @AppStorage("hideFromCapture") private var hidden = true
    let text: String
    func body(content: Content) -> some View { content.help(hidden ? "" : text) }
}

struct Grabber: View {
    @State private var hover = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<6, id: \.self) { _ in
                VStack(spacing: 5) {
                    Circle().frame(width: 3.5, height: 3.5)
                    Circle().frame(width: 3.5, height: 3.5)
                }
            }
        }
        .foregroundStyle(.white.opacity(hover ? 1 : 0.6))
        .frame(width: 84, height: 22)
        .background(Capsule().fill(.black.opacity(hover ? 0.8 : 0.5)))
        .overlay(WindowDragArea())
        .onHover { hover = $0 }
        .tip("Arraste para mover a janela")
        .accessibilityLabel("Mover janela")
    }
}

// MARK: - Interface

struct ContentView: View {
    @ObservedObject var model: Model
    @State private var hover = false

    var body: some View {
        PrompterText(model: model)
        .overlay {
            if model.text.isEmpty {
                Text("Digite ou cole seu texto (⌘V)")
                    .font(.title2).foregroundStyle(.white.opacity(0.5))
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if case .counting(let n) = model.phase {
                Text("\(n)")
                    .font(.system(size: 110, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 170, height: 170)
                    .background(Circle().fill(.black.opacity(0.8)))
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if let message = model.message ?? (model.phase == .preparing ? "Preparando o microfone…" : nil) {
                Text(message)
                    .font(.callout.weight(.medium)).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.black.opacity(0.85)))
                    .padding(.horizontal, 24)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if hover || model.editing { controls }
        }
        .overlay(alignment: .topTrailing) {
            if model.showTime && !model.editing {
                Text(String(format: "%d:%02d", model.secondsLeft / 60, model.secondsLeft % 60))
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 9).frame(height: 22)
                    .background(Capsule().fill(.black.opacity(0.5)))
                    .padding(.top, 5).padding(.trailing, 10)
                    .allowsHitTesting(false)
                    .accessibilityLabel("Tempo restante")
            }
        }
        .overlay(alignment: .top) { Grabber().padding(.top, 5) }
        .background(Color.black.opacity(model.bgOpacity))
        .ignoresSafeArea()
        .onHover { hover = $0 }
        .animation(.easeInOut(duration: 0.2), value: hover)
        .preferredColorScheme(.dark)
    }

    var playLabel: String {
        switch model.phase {
        case .stopped: return "Rolar"
        case .preparing, .counting: return "Cancelar"
        case .rolling: return "Pausar"
        }
    }

    var controls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button { model.togglePlay() } label: {
                    Label(playLabel, systemImage: model.phase == .stopped ? "play.fill" : "pause.fill")
                }
                Button { model.restart() } label: { Label("Início", systemImage: "backward.end.fill") }
                Spacer()
                Button { model.pasteAll() } label: { Label("Colar texto", systemImage: "doc.on.clipboard") }
                    .tip("Substitui todo o texto pelo que está copiado")
                Button { model.toggleEdit() } label: {
                    Label(model.editing ? "Pronto" : "Editar", systemImage: model.editing ? "checkmark" : "pencil")
                }
            }
            HStack(spacing: 14) {
                slider("Velocidade", $model.speed, 5...200).disabled(model.followVoice)
                slider("Tamanho", $model.fontSize, 14...90)
                slider("Fundo", $model.bgOpacity, 0.05...1)
                slider("Texto", $model.textOpacity, 0.2...1)
            }
            HStack(spacing: 14) {
                Toggle("Seguir voz", isOn: $model.followVoice)
                    .disabled(!Model.voiceSupported)
                    .tip(Model.voiceSupported ? "Rola conforme você lê em voz alta. O áudio não sai do Mac"
                                               : "Requer macOS 26 ou mais recente")
                Toggle("Contagem", isOn: $model.countdown)
                    .tip("Conta 3, 2, 1 antes de rolar. Desmarcado, começa direto")
                Toggle("Linha", isOn: $model.readingLine)
                    .tip("Destaca a linha que você está lendo")
                Toggle("Tempo", isOn: $model.showTime)
                    .tip("Mostra o tempo restante na velocidade atual")
                Toggle("Ocultar na gravação", isOn: $model.hideFromCapture)
                    .tip("A janela não aparece em gravações nem em capturas de tela")
                Spacer(minLength: 0)
            }
            .toggleStyle(.checkbox)
            .lineLimit(1)
            .font(.caption)
        }
        .controlSize(.small)
        .padding(10)
        .background(Color.black.opacity(0.75))
    }

    func slider(_ name: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.caption).foregroundStyle(.white.opacity(0.8))
            Slider(value: v, in: r).accessibilityLabel(name)
        }
    }
}

// MARK: - Atalhos globais

/// Funcionam com outro app em foco e não exigem permissão de Acessibilidade.
final class GlobalHotKeys {
    private var actions: [() -> Void] = []
    private var refs: [EventHotKeyRef?] = []

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr else { return status }
            Unmanaged<GlobalHotKeys>.fromOpaque(context).takeUnretainedValue().actions[Int(id.id)]()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Registra ⌃⌥⌘ + tecla.
    func add(_ key: Int, _ action: @escaping () -> Void) {
        let id = EventHotKeyID(signature: 0x54504D54, id: UInt32(actions.count)) // "TPMT"
        actions.append(action)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey | cmdKey), id,
                                         GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("Atalho global não registrado (tecla %d, erro %d)", key, status) }
        refs.append(ref)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    var window: NSWindow!
    let hotKeys = GlobalHotKeys()
    private var captureObserver: AnyCancellable?

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 380),
                          styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "KofeTeleprompter"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        captureObserver = model.$hideFromCapture.sink { [window] in window?.sharingType = $0 ? .none : .readOnly }
        let host = NSHostingView(rootView: ContentView(model: model))
        host.sizingOptions = []
        window.contentView = host
        window.minSize = NSSize(width: 480, height: 260)
        window.center()
        window.setFrameAutosaveName("prompter")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if UserDefaults.standard.bool(forKey: "autoplay") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [model] in model.togglePlay() } }

        hotKeys.add(kVK_ANSI_P) { [model] in model.togglePlay() }
        hotKeys.add(kVK_UpArrow) { [model] in model.changeSpeed(5) }
        hotKeys.add(kVK_DownArrow) { [model] in model.changeSpeed(-5) }
        hotKeys.add(kVK_ANSI_R) { [model] in model.restart() }

        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [model] e in
            if e.modifierFlags.contains(.command) { return e }
            if e.keyCode == 53, model.editing { model.toggleEdit(); return nil } // Esc
            if model.editing { return e }
            switch e.keyCode {
            case 49: if !e.isARepeat { model.togglePlay() }  // espaço
            case 126: model.changeSpeed(5)                    // ↑
            case 125: model.changeSpeed(-5)                   // ↓
            case 15: model.restart()                          // R
            case 14: model.toggleEdit()                       // E
            default: return e
            }
            return nil
        }
    }

    func applicationWillTerminate(_ n: Notification) { model.stop() }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    func buildMenu() {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title)
            for (t, s, k) in items { menu.addItem(withTitle: t, action: s, keyEquivalent: k) }
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        add("KofeTeleprompter", [("Encerrar KofeTeleprompter", #selector(NSApplication.terminate(_:)), "q")])
        add("Editar", [("Desfazer", Selector(("undo:")), "z"), ("Refazer", Selector(("redo:")), "Z"),
                       ("Recortar", #selector(NSText.cut(_:)), "x"), ("Copiar", #selector(NSText.copy(_:)), "c"),
                       ("Colar", #selector(NSText.paste(_:)), "v"), ("Selecionar Tudo", #selector(NSText.selectAll(_:)), "a")])
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
