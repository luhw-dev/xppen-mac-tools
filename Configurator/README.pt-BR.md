# Controle XP-Pen

Um editor visual da configuração do ack05d: clique numa tecla no desenho do controle e
escolha o que ela faz, em vez de editar o `config.json` à mão.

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
