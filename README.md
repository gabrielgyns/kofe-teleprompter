# Teleprompter

Teleprompter simples para macOS, em um único arquivo Swift, sem dependências.

- Janela sempre por cima, redimensionável e arrastável pelo grabber `::::` no topo (ou pelo texto, fora da edição)
- Rolagem automática com velocidade ajustável, ou texto fixo
- Tamanho da letra e opacidade do fundo e do texto ajustáveis
- Texto e ajustes salvos automaticamente

## Compilar e abrir

Requer macOS 13+ e as Command Line Tools (`xcode-select --install`).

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

## Limitação conhecida

O teleprompter aparece em gravações da tela inteira. Grave só a janela do outro app ou use outro monitor.
