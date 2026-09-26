# xppen-mac-tools

Ferramentas para um setup de desenho XPPen no macOS: um driver para o controle ACK05, um
editor visual para ele, e gestos no touchscreen da Artist Ultra 16.

[Read in English](README.md)

## Crédito

**O driver é o [ack05d](https://github.com/LiveNL/ack05d), escrito por Jordi Wippert** e
publicado sob a licença MIT. Este repositório o importa como estava no commit
`8d320aba83f1` do original e constrói em cima dele. O histórico dele fica no repositório
original; o README original, com instalação, configuração e solução de problemas, está em
[README.ack05d.md](README.ack05d.md) (em inglês).

Este não é um fork no GitHub, e atualizações do ack05d são integradas à mão.

## O que tem aqui

| Parte | Pasta | |
|---|---|---|
| **ack05d** — driver do controle ACK05 | `Sources/` | O driver do Jordi Wippert, com as mudanças abaixo |
| **OpenXP-Pen** — um lugar só para configurar a mesa | [`Configurator/`](Configurator) | Teclas e rodinha do controle, área, botões e curva de pressão da caneta pelo OpenTabletDriver, os filtros dele, e a cor do painel por DDC |
| **Calibração da caneta** — filtros do OpenTabletDriver | [`Calibration/`](Calibration) | Corrige onde a caneta cai no painel e o jeito de segurá-la, medido em OpenXP-Pen › Calibração |
| **Curva de pressão** — filtro do OpenTabletDriver | [`PressureCurve/`](PressureCurve) | Remapeia a pressão da caneta por uma curva, dentro do driver, valendo em todo app |
| **Gestos XP-Pen** — gestos no touchscreen | [`TouchGestures/`](TouchGestures) | Experimental. Toques com dois e três dedos como desfazer e refazer no Clip Studio Paint |

Os dois apps têm interface em português e documentação em inglês e português.

## Mudanças no driver

- **Espaço acompanha a tecla física.** Uma tecla ligada a Espaço puro fica segurada
  enquanto a tecla estiver segurada, e assim serve para a ferramenta temporária de mover a
  tela em apps de desenho. Todos os outros atalhos continuam sendo um toque.
- **Nenhuma tecla presa.** Teclas seguradas são soltas quando a conexão cai, quando o
  Bluetooth não está pronto, ao reconectar, ao recarregar a configuração e quando o driver é
  parado.

## Instalar

O driver, na raiz do repositório — veja o [README.ack05d.md](README.ack05d.md) para
pareamento, permissões e configuração:

```sh
./install.sh
```

Os apps, compilados para Apple Silicon em `~/Applications`:

```sh
sh Configurator/build.sh
sh TouchGestures/build.sh
```

Para a caneta, quem dirige é o OpenTabletDriver e o OpenXP-Pen é a interface dele.
Rode o daemon sozinho, para nunca precisar abrir a janela do OpenTabletDriver — ela
sobrescreve as configurações ao fechar, e é assim que uma calibragem se perde:

```sh
./install-otd-daemon.sh
sh Calibration/build.sh        # os filtros de calibração
sh PressureCurve/build.sh      # opcional: o filtro da curva de pressão
```

## Testes

O segurar e soltar do driver:

```sh
swiftc -target arm64-apple-macosx13.0 Tests/HoldTests.swift Sources/ack05d/ActionRunner.swift \
  Sources/ack05d/Config.swift Sources/ack05d/KeyStroke.swift Sources/ack05d/MediaKey.swift \
  Sources/ack05d/FrameDecoder.swift -o /tmp/hold-tests
/tmp/hold-tests
```

O README de cada app lista os testes dele. O CI compila tudo e roda todos.

As [notas de protocolo](docs/PROTOCOL.md) cobrem o protocolo Bluetooth do controle;
as [notas do painel](docs/DISPLAY.md) cobrem o acesso por DDC aos ajustes de cor da tela da mesa;
as [notas do driver](docs/DRIVER.md) cobrem usar o OpenTabletDriver como driver da caneta e editá-lo com segurança.

## Licença

MIT — veja [LICENSE](LICENSE) e [NOTICE](NOTICE). O ack05d é copyright de Jordi Wippert; as
adições são copyright de luhw-dev. Sem vínculo com a XPPen nem com a Celsys.
