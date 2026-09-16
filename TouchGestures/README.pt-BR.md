# Gestos XP-Pen

Toques com dois e três dedos no touchscreen da XPPen Artist Ultra 16, enviados como atalhos
de teclado para o Clip Studio Paint — por padrão desfazer (⌘Z) e refazer (⇧⌘Z).

[Read in English](README.md)

**Experimental.** Feito para uma Artist Ultra 16 com Clip Studio Paint no macOS, e usado
nela.

## Como se comporta

- Os atalhos são editáveis; o padrão é `cmd+z` para dois dedos e `shift+cmd+z` para três.
- **O envio começa desligado toda vez que o app abre.** Só dá para ligar depois que o
  touchscreen foi de fato lido e o filtro de mouse abaixo está rodando.
- O atalho só é enviado com o Clip Studio Paint em primeiro plano, e só para um gesto que
  também começou com ele em primeiro plano.
- Não inicia no login, não substitui o XTouchDriver da XPPen, não toma posse exclusiva do
  dispositivo e não mexe no OpenTabletDriver, no controle nem em calibração nenhuma.

### O que conta como toque

O gesto é reconhecido quando todos os dedos saem da tela, e só se:

- dois ou três dedos encostaram, e nunca mais de três;
- todos os dedos chegaram até 0,10 s depois do primeiro;
- o toque inteiro durou no máximo 0,35 s, com todos os dedos juntos por pelo menos 25 ms;
- nenhum dedo se moveu mais de 4 mm.

Arrastar, segurar, um dedo só ou um dedo atrasado são ignorados. Se a tela indica dedos
encostados mas nenhum dado chega por um segundo, o estado é zerado.

## O touchscreen

O controlador de toque é um dispositivo USB eGalax, `0eef:c300`, com duas interfaces: uma
padrão que manda o report `0x18` e uma do fabricante que manda o report `0x03`. Nos testes
no hardware, só a interface do fabricante produziu dados. O app escuta as duas sem
acesso exclusivo e decodifica os registros de contato de 10 bytes dos dois formatos,
inclusive atualizações e liberações de um dedo só nos pacotes do fabricante.

## O filtro de mouse

O XTouchDriver também transforma toques em eventos de mouse, o que no Clip Studio Paint
causava cliques secundários soltos e fazia o app trocar para entrada de mouse. Com o envio
ligado e o Clip Studio Paint na frente, o app descarta eventos de ponteiro cujo processo de
origem é o executável do XTouchDriver.

- Eventos da caneta, de qualquer outro processo, e de rolagem e teclado do XTouchDriver
  nunca são filtrados.
- O apertar e o soltar de um botão são sempre mantidos ou descartados juntos, mesmo se o
  foco ou o interruptor mudar entre os dois.
- A janela conta os eventos bloqueados, para dar para conferir o filtro no hardware.
- O XTouchDriver ainda consegue mover o cursor direto com `CGWarpMouseCursorPosition`; isso
  não é um evento, então não dá para filtrar.

## Permissões

- **Monitoração de Entrada**, para ler o touchscreen.
- **Acessibilidade**, para enviar atalhos e filtrar eventos de mouse.

O app só confere essas permissões; nunca pede nem altera. Conceda em Ajustes do Sistema →
Privacidade e Segurança. Depois de recompilar com assinatura ad-hoc, o macOS pode exigir
remover e adicionar o app de novo nas duas listas.

Para diagnóstico, os primeiros 500 pacotes do touchscreen depois que o app abre vão para
`~/Library/Logs/Gestos-XP-Pen-reports.log`. Só pacotes do touchscreen são gravados, nunca
teclas.

## Premissas de hardware

| Onde | Pressupõe |
|---|---|
| `App.swift` | Controlador de toque USB com vendor `0x0eef`, product `0xc300` |
| `App.swift` | Clip Studio Paint, bundle `jp.co.celsys.CLIPSTUDIOPAINT` |
| `Gesture.swift` | Coordenadas `0…16383` num painel de `345 × 194 mm` |
| `TouchMouseFilter.swift` | XTouchDriver em `/Library/Application Support/PenDriver/XTouchDriver.app` |

## Compilar

Na raiz do repositório:

```sh
sh TouchGestures/build.sh
```

Gera `~/Applications/Gestos XP-Pen.app` para Apple Silicon.

## Testes

```sh
swiftc TouchGestures/Tests.swift TouchGestures/Gesture.swift -o /tmp/touch-gesture-tests
/tmp/touch-gesture-tests

swiftc TouchGestures/MouseFilterTests.swift TouchGestures/TouchMouseFilter.swift \
  -o /tmp/mouse-filter-tests
/tmp/mouse-filter-tests
```

Cobrem os dois formatos de pacote, dedos soltos um de cada vez, dois e três dedos, dedos
saindo em momentos diferentes, movimento, toque longo, toque simples, dedo atrasado, reset,
reports malformados, e manter os pares de botão juntos no filtro de mouse.

## Remoção

Feche o app, remova-o de Monitoração de Entrada e de Acessibilidade, e mova o
`Gestos XP-Pen.app` para o Lixo.
