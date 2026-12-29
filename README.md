<div align="center">

<img src="docs/icon.png" width="128" alt="Ícone do KofeTeleprompter">

# KofeTeleprompter

**O teleprompter para macOS que segue a sua voz e não aparece na gravação.**

Um app da [Kofe Tech](https://kofetech.com)

[![Versão](https://img.shields.io/github/v/release/gabrielgyns/kofe-teleprompter?label=vers%C3%A3o)](https://github.com/gabrielgyns/kofe-teleprompter/releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black)
![Apple Silicon e Intel](https://img.shields.io/badge/Apple%20Silicon%20%7C%20Intel-universal-blue)

### [⬇️ Baixar para Mac](https://github.com/gabrielgyns/kofe-teleprompter/releases/latest)

<img src="docs/voz.gif" width="640" alt="O texto rola acompanhando a leitura em voz alta">

</div>

## O que ele faz

- 🎙️ **Segue a sua voz:** o texto acompanha a leitura e espera quando você para
- 🫥 **Some da gravação:** você vê a janela, o vídeo não
- 📌 **Sempre por cima:** arraste pelo `::::` e redimensione como quiser
- 🎯 **Linha de leitura:** destaca a linha atual e escurece o resto
- ⏱️ **Contagem 3, 2, 1** e **tempo restante**
- 🎚️ **Do seu jeito:** velocidade, tamanho da letra e opacidade do fundo e do texto
- ⌨️ **Atalhos globais:** controle tudo com outro app em foco

| Controles | Contagem |
|---|---|
| <img src="docs/controles.png" alt="Barra de controles com velocidade, tamanho, opacidade e opções"> | <img src="docs/contagem.png" alt="Contagem regressiva antes de rolar"> |

<sub>"Ocultar na gravação" vem ligada por padrão. Nos prints ela está desmarcada, senão a janela não apareceria.</sub>

## Instalar

1. Baixe o `.dmg` da [última versão](https://github.com/gabrielgyns/kofe-teleprompter/releases/latest). O mesmo arquivo serve para Apple Silicon e Intel.
2. Abra o `.dmg` e arraste o **KofeTeleprompter** para **Applications**.
3. Abra o app. O macOS vai bloquear a primeira abertura, porque o app não é notarizado pela Apple.
4. Vá em **Ajustes do Sistema › Privacidade e Segurança**, role até o aviso sobre o KofeTeleprompter e clique em **Abrir Mesmo Assim**. Só é preciso fazer isso uma vez por versão.

Vindo da 1.3.1 ou anterior? Seu roteiro e seus ajustes são trazidos automaticamente. Depois, apague o antigo `Teleprompter.app`.

**Requisitos:** macOS 13 ou mais recente. **Seguir voz** requer macOS 26.

## Usar

1. Copie seu roteiro e clique em **Colar texto**.
2. Passe o mouse na janela para ver os controles e escolher as opções.
3. Clique em **Rolar** ou aperte ⌃⌥⌘P.

| Ação | Em qualquer app | Com a janela em foco |
|---|---|---|
| Rolar / pausar | ⌃⌥⌘P | Espaço |
| Mais rápido / mais devagar | ⌃⌥⌘↑ / ⌃⌥⌘↓ | ↑ / ↓ |
| Voltar ao início | ⌃⌥⌘R | R |
| Editar | | E (Esc sai) |

### Seguir voz

Tolera palavras trocadas, trechos pulados e improvisos, e detecta o idioma pelo roteiro. O reconhecimento roda no próprio Mac: o áudio não é gravado nem enviado. Na primeira vez, o macOS pede acesso ao microfone e pode baixar o modelo do idioma.

### Ocultar na gravação

Testado no macOS 26.6 com a gravação nativa. A Apple já mudou esse comportamento entre versões, então faça um teste curto com o seu gravador antes de um vídeo importante.

## Problemas comuns

- **O microfone é negado sem perguntar:** rode `tccutil reset Microphone com.kofetech.teleprompter` no Terminal e abra o app de novo.
- **Um atalho global não responde:** outro app pode estar usando a mesma combinação.

Achou um bug ou tem uma ideia? [Abra uma issue](https://github.com/gabrielgyns/kofe-teleprompter/issues).

## Desenvolver

Swift puro, sem dependências nem projeto do Xcode. Requer as Command Line Tools com o SDK do macOS 26 (`xcode-select --install`).

```sh
./build.sh && open KofeTeleprompter.app   # compila para o seu Mac
./test.sh                             # testa o algoritmo que segue a leitura
./release.sh                          # gera o .dmg universal em dist/
```

| Arquivo | Papel |
|---|---|
| `main.swift` | Janela, controles, rolagem e atalhos |
| `Voice.swift` | Microfone e transcrição |
| `Matcher.swift` | Descobre em que palavra do roteiro você está |

A cada compilação, o macOS pode pedir de novo o acesso ao microfone, porque o app não tem assinatura de desenvolvedor.
