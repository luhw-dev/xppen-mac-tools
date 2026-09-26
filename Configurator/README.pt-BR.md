# Controle XP-Pen

Um editor visual da configuração do ack05d: clique numa tecla no desenho do controle e
escolha o que ela faz, em vez de editar o `config.json` à mão. Uma segunda seção controla
os ajustes de cor do painel da mesa, que antes só existiam no painel do driver da XP-Pen.

[Read in English](README.md)

## O que faz

- **Teclas K1–K10, a rodinha e o clique central** — clique numa delas para editar a ação:
  um atalho de teclado (gravado ao pressioná-lo), alternar os modos da rodinha, uma tecla
  multimídia, mostrar a bateria, nada, ou um comando avançado de shell.
- **Modos da rodinha** — edite, adicione, remova e reordene. A ordem é a que a ação
  *alternar modos da rodinha* percorre.
- **Orientação** — gira só o desenho do controle (0°, 90°, 180°, 270°) para bater com a
  posição dele na sua mesa. O driver não é afetado.
- **Salvar** (⌘S) grava o arquivo. O driver confere o arquivo a cada 1,5 segundo e aplica
  a mudança sozinho; não é preciso reiniciar nada.
- **Recarregar** descarta as edições não salvas, depois de perguntar.

## Tela — os ajustes de cor do painel

A Artist Ultra 16 responde a DDC/CI (MCCS 2.2) pelo próprio cabo USB-C, então os ajustes
que viviam no painel do driver da XP-Pen continuam ao alcance sem ele.

- **Preset de cor** — o app pergunta ao painel quais presets ele tem, em vez de supor os
  padrões do MCCS. A Artist Ultra 16 responde sRGB, nativo do painel, 5000 K, 6500 K,
  7500 K, 9300 K e um Personalizado editável.
- **Brilho, contraste e os ganhos de vermelho, verde e azul** — sliders, lidos do painel
  ao abrir. Os ganhos pertencem ao preset em uso: escolha um Personalizado para guardar
  os seus.
- **Seletor de painel** — um monitor externo comum também responde a DDC, então o app
  nomeia cada painel pelo nome de produto, abre na mesa e lembra outra escolha.
- **Voltar ao estado de quando abri o app** devolve tudo aos valores lidos na abertura.

Esses valores ficam na memória do próprio painel: sobrevivem a reiniciar e acompanham a
mesa em outro computador. São independentes do perfil de cor do macOS; os dois se somam.
Trocar de preset faz o painel recarregar os ganhos guardados nele, então os sliders são
relidos em seguida.

Nada disso vai para o `config.json` — quem guarda é o painel.

## O driver — Área, Caneta, Filtros

Quem move a caneta é o OpenTabletDriver; estas três seções são a interface dele. As
edições ficam paradas até você apertar **Salvar alterações**, e então são aplicadas no
driver que está rodando e gravadas, numa transação só. O [docs/DRIVER.md](../docs/DRIVER.md)
explica como isso funciona e por que a janela do OpenTabletDriver deve ficar fechada.

- **Área** — o modo de saída, a parte da superfície da mesa que responde e para onde ela
  aponta na área de trabalho, desenhadas em escala. As áreas são informadas pelo centro,
  como o OpenTabletDriver as declara. Há atalhos para usar a mesa inteira ou uma tela
  inteira. Prender o cursor, ignorar toques fora da área e travar a proporção também ficam
  aqui.
- **Caneta** — a curva de pressão, a leitura de pressão ao vivo e o que cada parte da
  caneta faz. Risque na área de teste para ver a pressão; a leitura vem direto dos eventos
  de tablet do macOS, então não pede permissão nenhuma e funciona independente do driver.
  A curva depende do filtro em [`PressureCurve/`](../PressureCurve); a seção avisa se ele
  não estiver instalado.
- **Filtros** — os plugins instalados no OpenTabletDriver, para ligar e desligar. Os de
  calibragem vêm marcados. Instalar e remover plugin continua sendo no OpenTabletDriver.

### Modelos de caneta

O seletor no topo da seção **Caneta** é o que o menu de caneta do painel da XP-Pen era: um
conjunto nomeado de ajustes de caneta, principalmente uma curva de pressão. A mesa não
distingue uma caneta da outra — veja o
[docs/DRIVER.md](../docs/DRIVER.md#the-tablet-cannot-tell-two-pens-apart) — então você
escolhe o modelo que está na mão.

Um modelo guarda a curva, o limiar da ponta, as chaves de pressão e inclinação e os
vínculos dos botões. Não guarda área nem filtros, então trocar de caneta não mexe em
nenhum dos dois. Um vínculo que o modelo não traz fica como está.

Cada modelo pode ter uma foto da caneta, com os pontos clicáveis medidos para a X3 Pro e a
X3 Slim. As fotos são da XPPen e não estão no repositório — veja
[`assets/pens/README.md`](../assets/pens/README.md); sem elas a página mostra um aviso no lugar. O desenho
na página muda conforme o modelo selecionado, e a ponta, os botões e a borracha são
clicáveis na própria foto. Para acrescentar outra caneta, basta pôr um PNG de fundo
transparente em `assets/pens/` e medir as partes dela em `PenArtwork.catalogue`; os testes
conferem se cada ponto clicável cai mesmo em cima da caneta.

Os modelos ficam em `~/.config/xppen/pens.json`. Um botão do controle troca entre eles sem
abrir a janela — configure uma ação *Comando avançado* com:

```sh
"$HOME/Applications/Controle XP-Pen.app/Contents/MacOS/ACK05Configurator" --pen next
```

`--pen "<nome>"` escolhe um pelo nome, e `--list-pens` lista todos marcando o ativo.

### Sua calibragem fica protegida

A calibragem da caneta mora dentro de um filtro, como uma lista de pontos medidos, e nada
a regenera. Uma gravação é recusada na hora se algum filtro de calibragem sumiria, ou
voltaria com menos dados do que tinha. Desligar um é permitido; perder os pontos não.

## Sua configuração protegida

- Campos que o editor não conhece continuam no arquivo como estavam.
- Antes de cada gravação, o arquivo anterior é copiado para `~/.config/ack05d/backups/`.
- Se o `config.json` mudou fora do app desde que foi carregado, a gravação é recusada até
  você recarregar, para nunca sobrescrever edições feitas em outro lugar.

A numeração das teclas segue a disposição documentada pelo ack05d. Outras revisões de
hardware do controle podem numerar as teclas de outro jeito.

Teclas ligadas a Espaço puro acompanham a tecla física — ficam seguradas enquanto ela
estiver segurada — e assim servem para a ferramenta temporária de mover a tela em apps de
desenho como o Clip Studio Paint. Esse comportamento está no driver deste repositório, não
no ack05d original. Mostrar a bateria exige que a sobreposição opcional do driver esteja
instalada.

## Compilar

Na raiz do repositório:

```sh
sh Configurator/build.sh
```

Gera `~/Applications/Controle XP-Pen.app` para Apple Silicon.

## Testes

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/Tests.swift Configurator/Store.swift \
  Sources/ack05d/Config.swift Sources/ack05d/KeyStroke.swift -o /tmp/ack05-config-tests
/tmp/ack05-config-tests
```

Cobrem gravar e recarregar, preservar campos desconhecidos, o backup, recusar atalho
inválido, recusar sobrescrever edição externa, ligações apagadas, identidade dos modos da
rodinha ao reordenar e remover todos os modos.

A camada DDC é testada à parte, contra uma capability string capturada do painel, então
não precisa de nenhuma tela conectada:

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/DisplayTests.swift \
  Configurator/DDCProtocol.swift -o /tmp/ack05-display-tests
/tmp/ack05-display-tests
```

Cobrem a montagem das requisições e os checksums, a leitura das respostas incluindo o
código de erro do painel, o fatiamento por offset da capability string, a extração das
listas de valores aninhadas nela, e o nome dos presets para valores não documentados.


Os ajustes do driver e a curva de pressão são testados sem o OpenTabletDriver instalado:

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/OTDTests.swift \\
  Configurator/OTDDocument.swift Configurator/PressureCurve.swift -o /tmp/ack05-driver-tests
/tmp/ack05-driver-tests
```

Cobrem editar o arquivo de configuração sem mexer em chaves que o app desconhece, áreas\npor centro, configurações de filtro, o guarda da calibragem recusando uma gravação\ndestrutiva, a leitura da saída do console, e a curva de pressão batendo com os valores que\no filtro em C# imprime para os mesmos pontos.
