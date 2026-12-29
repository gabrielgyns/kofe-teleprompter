import Foundation

/// Acompanha a leitura: recebe as últimas palavras ouvidas e descobre em que palavra do roteiro a pessoa está.
/// Tolera palavras erradas, trechos pulados, improvisos e repetições.
struct ScriptMatcher {
    struct Word { let text: String; let range: NSRange }

    let words: [Word]
    /// Índice da próxima palavra a ser lida.
    private(set) var position = 0

    private static let heardCount = 8, lookBehind = 25, lookAhead = 40

    init(_ script: String) { words = Self.split(script) }

    var finished: Bool { position >= words.count }

    static func split(_ s: String) -> [Word] {
        let regex = try! NSRegularExpression(pattern: "[\\p{L}\\p{M}\\p{N}]+")
        let ns = s as NSString
        return regex.matches(in: s, range: NSRange(location: 0, length: ns.length)).map {
            Word(text: ns.substring(with: $0.range)
                    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil), range: $0.range)
        }
    }

    /// Vai para a palavra que contém (ou vem depois de) um caractere do roteiro.
    mutating func seek(toCharacter index: Int) {
        position = words.firstIndex { NSMaxRange($0.range) > index } ?? words.count
    }

    mutating func hear(_ spoken: [String]) {
        let heard = Array(spoken.suffix(Self.heardCount))
        guard !heard.isEmpty, !words.isEmpty else { return }
        let lo = max(0, position - Self.lookBehind), hi = min(words.count, position + Self.lookAhead)
        guard lo < hi else { return }

        // Alinhamento local (Smith-Waterman) entre o que foi ouvido e o trecho próximo do roteiro.
        struct Cell { var score = 0.0, matches = 0 }
        var previous = [Cell](repeating: Cell(), count: hi - lo + 1)
        var best: (score: Double, end: Int)?
        for (i, h) in heard.enumerated() {
            var row = previous
            row[0] = Cell()
            for j in 1...(hi - lo) {
                let s = Self.similarity(h, words[lo + j - 1].text)
                let diagonal = Cell(score: previous[j - 1].score + (s > 0 ? 2 * s : -1),
                                    matches: previous[j - 1].matches + (s > 0 ? 1 : 0))
                let extra = Cell(score: previous[j].score - 0.8, matches: previous[j].matches)
                let skipped = Cell(score: row[j - 1].score - 0.8, matches: row[j - 1].matches)
                var cell = diagonal
                if extra.score > cell.score { cell = extra }
                if skipped.score > cell.score { cell = skipped }
                row[j] = cell.score > 0 ? cell : Cell()

                // Só vale terminar numa palavra que bateu e que acabou de ser dita.
                guard s > 0, i >= heard.count - 2, cell.score == diagonal.score else { continue }
                let end = lo + j
                let move = end - position
                // Quanto maior o salto, mais palavras seguidas precisam bater.
                let needed = move < 0 ? 4 : move <= 2 ? 1 : move <= 8 ? 2 : 4
                guard cell.matches >= needed || move == 0 else { continue }
                let score = cell.score - Double(abs(move)) * 0.05 + (i == heard.count - 1 ? 0.5 : 0)
                if best == nil || score > best!.score { best = (score, end) }
            }
            previous = row
        }
        if let best { position = best.end }
    }

    /// 1 = igual, 0,7 = parecida (erro pequeno de reconhecimento), 0 = diferente.
    static func similarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        let x = Array(a), y = Array(b)
        guard min(x.count, y.count) >= 4 else { return 0 }
        let limit = max(x.count, y.count) >= 7 ? 2 : 1
        guard abs(x.count - y.count) <= limit else { return 0 }
        var row = Array(0...y.count)
        for i in 1...x.count {
            var corner = row[0]
            row[0] = i
            for j in 1...y.count {
                let value = min(row[j] + 1, row[j - 1] + 1, corner + (x[i - 1] == y[j - 1] ? 0 : 1))
                corner = row[j]
                row[j] = value
            }
        }
        return row[y.count] <= limit ? 0.7 : 0
    }
}
