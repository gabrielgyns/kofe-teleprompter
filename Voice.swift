import AVFoundation
import NaturalLanguage
import Speech

struct VoiceError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Transcreve o microfone em tempo real, tudo no próprio Mac. Os callbacks chegam na main thread.
@available(macOS 26, *)
final class VoiceListener {
    var onStatus: (String) -> Void = { _ in }
    var onReady: () -> Void = {}
    /// Últimas palavras ouvidas e o total de palavras desde o início.
    var onWords: ([String], Int) -> Void = { _, _ in }
    var onError: (String) -> Void = { _ in }

    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var task: Task<Void, Never>?

    /// `file` substitui o microfone, para testes.
    func start(script: String, file: String?) {
        task = Task { [weak self] in
            do { try await self?.run(script: script, file: file) } catch {
                if !Task.isCancelled { self?.main { $0.onError(error.localizedDescription) } }
            }
        }
    }

    func stop() {
        onStatus = { _ in }; onReady = {}; onWords = { _, _ in }; onError = { _ in }
        task?.cancel()
        input?.finish()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    private func main(_ f: @escaping (VoiceListener) -> Void) {
        DispatchQueue.main.async { [weak self] in if let self { f(self) } }
    }

    private func run(script: String, file: String?) async throws {
        guard SpeechTranscriber.isAvailable else {
            throw VoiceError("O reconhecimento de voz não está disponível neste Mac. A rolagem por velocidade continua funcionando.")
        }
        if file == nil {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                throw VoiceError("Sem acesso ao microfone. Libere em Ajustes do Sistema › Privacidade e Segurança › Microfone.")
            }
        }
        let locale = try await Self.locale(for: script)
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [],
                                            reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            main { $0.onStatus("Baixando o idioma do reconhecimento de voz…") }
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw VoiceError("Reconhecimento de voz indisponível neste Mac.")
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: stream)
        try Task.checkCancellation()

        try await MainActor.run {
            try Task.checkCancellation()
            input = continuation
            if let file { try feed(file, to: format) } else { try listen(to: format) }
            onReady()
        }

        // Guarda o fim do que já é definitivo; o trecho provisório é reescrito a cada resultado.
        var finalTail: [String] = [], finalCount = 0
        do {
            for try await result in transcriber.results {
                let words = ScriptMatcher.split(String(result.text.characters)).map(\.text)
                let heard = finalTail + words, total = finalCount + words.count
                if result.isFinal { finalTail = Array(heard.suffix(12)); finalCount = total }
                main { $0.onWords(Array(heard.suffix(12)), total) }
            }
        } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
        await analyzer.cancelAndFinishNow()
    }

    /// Idioma do roteiro. Português usa sempre o modelo do Brasil; na dúvida, também.
    private static func locale(for script: String) async throws -> Locale {
        let regions = ["pt": "pt-BR", "en": "en-US", "es": "es-ES", "fr": "fr-FR", "de": "de-DE", "it": "it-IT"]
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = regions.keys.map { NLLanguage($0) }
        recognizer.processString(script)
        let guess = recognizer.languageHypotheses(withMaximum: 1).first
        let language = guess.map { $0.value >= 0.8 ? $0.key.rawValue : "pt" } ?? "pt"
        let identifier = regions[language] ?? "pt-BR"
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)) else {
            throw VoiceError("O idioma do roteiro não é suportado pelo reconhecimento de voz.")
        }
        return locale
    }

    private func listen(to format: AVAudioFormat) throws {
        let engine = AVAudioEngine()
        self.engine = engine
        try tap(engine, format)
        // Trocar de microfone (ex.: conectar um fone) para o engine: religa com o formato novo.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                                          object: engine, queue: .main) { [weak self] _ in
            guard let self, let engine = self.engine else { return }
            engine.inputNode.removeTap(onBus: 0)
            do { try self.tap(engine, format) } catch { self.onError("O microfone foi desconectado.") }
        }
    }

    private func tap(_ engine: AVAudioEngine, _ format: AVAudioFormat) throws {
        let source = engine.inputNode.outputFormat(forBus: 0)
        guard source.channelCount > 0, source.sampleRate > 0,
              let converter = AVAudioConverter(from: source, to: format) else {
            throw VoiceError("Nenhum microfone encontrado.")
        }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: source) { [input] buffer, _ in
            if let out = Self.convert(buffer, converter) { input?.yield(AnalyzerInput(buffer: out)) }
        }
        engine.prepare()
        try engine.start()
    }

    private static func convert(_ buffer: AVAudioPCMBuffer, _ converter: AVAudioConverter) -> AVAudioPCMBuffer? {
        let ratio = converter.outputFormat.sampleRate / converter.inputFormat.sampleRate
        guard let out = AVAudioPCMBuffer(pcmFormat: converter.outputFormat,
                                         frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64) else { return nil }
        var used = false
        var error: NSError?
        converter.convert(to: out, error: &error) { _, status in
            if used { status.pointee = .noDataNow; return nil }
            used = true
            status.pointee = .haveData
            return buffer
        }
        return error == nil && out.frameLength > 0 ? out : nil
    }

    /// Envia um arquivo de áudio em ritmo real, como se fosse o microfone.
    private func feed(_ path: String, to format: AVAudioFormat) throws {
        let audio = try AVAudioFile(forReading: URL(fileURLWithPath: path))
        guard let converter = AVAudioConverter(from: audio.processingFormat, to: format), let input else { return }
        let frames = AVAudioFrameCount(audio.processingFormat.sampleRate / 10)
        _ = Task.detached {
            while audio.framePosition < audio.length,
                  let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: frames) {
                try audio.read(into: buffer, frameCount: frames)
                if let out = Self.convert(buffer, converter) { input.yield(AnalyzerInput(buffer: out)) }
                try await Task.sleep(for: .milliseconds(100))
            }
            // Silêncio no fim, como um microfone que continua aberto.
            for _ in 0..<100 {
                guard let quiet = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate / 10)) else { return }
                quiet.frameLength = quiet.frameCapacity
                input.yield(AnalyzerInput(buffer: quiet))
                try await Task.sleep(for: .milliseconds(100))
            }
        }
    }
}
