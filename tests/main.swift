import Foundation

let script = """
Olá pessoal, tudo bem? No vídeo de hoje eu vou mostrar como criar um aplicativo do zero, sem complicação.
Primeiro a gente precisa entender o problema que queremos resolver. Depois escolhemos as ferramentas certas e começamos a construir passo a passo.
Se você gostar do conteúdo, deixe o seu comentário aqui embaixo, porque isso ajuda muito o canal a crescer.
"""
var failures = 0
/// Simula os resultados parciais: a cada palavra chega toda a fala até ali. Devolve o maior salto.
@discardableResult
func say(_ m: inout ScriptMatcher, _ speech: String) -> Int {
    let w = ScriptMatcher.split(speech).map(\.text)
    var jump = 0
    for n in 1...w.count { let p = m.position; m.hear(Array(w[0..<n])); jump = max(jump, abs(m.position - p)) }
    return jump
}
func next(_ m: ScriptMatcher) -> String { m.finished ? "<fim>" : m.words[m.position].text }
func check(_ name: String, _ got: String, _ want: String) {
    if got == want { print("ok    \(name)") } else { failures += 1; print("FALHA \(name): próxima palavra \(got), esperada \(want)") }
}

var m = ScriptMatcher(script)
let jump = say(&m, script)
check("leitura completa", next(m), "<fim>")
check("leitura completa não dá saltos", "\(jump)", "1")
m = ScriptMatcher(script); say(&m, "ola pessoal tudo bem no video de hoje eu vou")
check("sem acento nem pontuação", next(m), "mostrar")
m = ScriptMatcher(script); say(&m, "Olá pessoal tudo bem no filme de hoje eu vou mostrar como criar um aplicativa do zero")
check("palavras erradas", next(m), "sem")
m = ScriptMatcher(script); say(&m, "Olá pessoal, tudo bem? Primeiro a gente precisa entender o problema")
check("frase pulada", next(m), "que")
m = ScriptMatcher(script); say(&m, "Olá pessoal, tudo bem?"); let before = next(m)
say(&m, "ontem choveu bastante e a minha cachorra ficou com medo do trovão")
check("improviso não move", next(m), before)
say(&m, "No vídeo de hoje eu vou"); check("retoma depois do improviso", next(m), "mostrar")
m = ScriptMatcher(script); say(&m, "Olá pessoal, tudo bem? No vídeo de hoje eu vou mostrar como. No vídeo de hoje eu vou")
check("repetição volta", next(m), "mostrar")
m = ScriptMatcher(script); m.hear(["a"]); check("palavra comum isolada não salta", next(m), "ola")
m = ScriptMatcher(script); m.seek(toCharacter: (script as NSString).range(of: "Primeiro").location)
check("seek", next(m), "primeiro")
m = ScriptMatcher(""); m.hear(["oi"]); check("roteiro vazio", next(m), "<fim>")
print(failures == 0 ? "Tudo certo" : "\(failures) falha(s)")
exit(failures == 0 ? 0 : 1)
