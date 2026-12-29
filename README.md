# Teleprompter

Teleprompter para macOS, em Swift, sem dependências.

- Janela sempre por cima, redimensionável e arrastável pelo grabber `::::` no topo (ou pelo texto, fora da edição)
- Rolagem automática com velocidade ajustável, ou texto fixo
- Rolagem que segue a sua voz (macOS 26+)
- Tamanho da letra e opacidade do fundo e do texto ajustáveis
- Oculto em gravações de tela (opcional)
- Contagem regressiva 3, 2, 1 antes de rolar (opcional)
- Linha de leitura em destaque (opcional)
- Tempo restante na velocidade atual (opcional)
- Texto e ajustes salvos automaticamente

## Compilar e abrir

Requer macOS 13+ para usar e as Command Line Tools com o SDK do macOS 26 para compilar (`xcode-select --install`).

```sh
./build.sh
open Teleprompter.app
```

## Atalhos

Com a janela em foco e fora do modo de edição:

| Tecla | Ação |
|---|---|
| Espaço | Rolar / pausar |
| ↑ / ↓ | Mais rápido / mais devagar |
| R | Voltar ao início |
| E | Editar (Esc sai) |

### Globais

Funcionam mesmo com outro app em foco, sem exigir permissões:

| Tecla | Ação |
|---|---|
| ⌃⌥⌘P | Rolar / pausar |
| ⌃⌥⌘↑ / ⌃⌥⌘↓ | Mais rápido / mais devagar |
| ⌃⌥⌘R | Voltar ao início |

## Seguir voz

Com **Seguir voz** ligado, o texto acompanha o que você lê e espera quando você para. Ele tolera palavras trocadas, trechos pulados e improvisos. O idioma é detectado pelo roteiro.

- Requer macOS 26 e acesso ao microfone. O reconhecimento roda no próprio Mac, e o áudio não é gravado nem enviado.
- Na primeira vez em um idioma, o macOS pode precisar baixar o modelo.
- A cada `./build.sh`, o macOS pode pedir de novo a permissão do microfone, porque o app não tem assinatura de desenvolvedor. Se ele negar sem perguntar, rode `tccutil reset Microphone local.teleprompter`.

`./test.sh` testa o algoritmo que acompanha a leitura.

## Ocultar na gravação

Ligado por padrão: a janela não aparece em gravações nem em capturas de tela. Testado no macOS 26.6 com a gravação nativa. A Apple já mudou esse comportamento entre versões, então faça um teste curto com o seu gravador antes de um vídeo importante.
