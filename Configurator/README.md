# Controle XP-Pen

A visual editor for the ack05d configuration: click a key on a drawing of the remote and
choose what it does, instead of editing `config.json` by hand.

[Leia em português](README.pt-BR.md)

The interface is in Portuguese.

## What it does

- **Keys K1–K10, the dial and its centre button** — click one to edit its action:
  a keyboard shortcut (recorded by pressing it), cycling the wheel modes, a media key,
  showing the battery, nothing, or an advanced shell command.
- **Wheel modes** — edit, add, remove and reorder them. The order is the one the
  *cycle wheel modes* action steps through.
- **Orientation** — rotates only the drawing of the remote (0°, 90°, 180°, 270°) to match
  how it sits on your desk. The driver is not affected.
- **Save** (⌘S) writes the file. The driver checks it every 1.5 seconds and applies the
  change on its own; there is nothing to restart.
- **Reload** discards unsaved edits, after asking.

## Keeping your configuration safe

- Fields the editor does not know about are left in the file as they were.
- Before every save, the previous file is copied to `~/.config/ack05d/backups/`.
- If `config.json` changed outside the app since it was loaded, saving is refused until
  you reload, so edits made elsewhere are never overwritten.

The key numbering follows the layout documented by ack05d. Other hardware revisions of
the remote may number their keys differently.

Keys bound to plain Space follow the physical key — held while it is held — so they can
drive the temporary pan tool in drawing apps such as Clip Studio Paint. That behaviour is
in the driver in this repository, not in the upstream ack05d. Showing the battery needs
the driver's optional on-screen overlay to be installed.

## Build

From the repository root:

```sh
sh Configurator/build.sh
```

This builds `~/Applications/Controle XP-Pen.app` for Apple Silicon.

## Tests

```sh
swiftc -target arm64-apple-macosx13.0 Configurator/Tests.swift Configurator/Store.swift \
  Sources/ack05d/Config.swift Sources/ack05d/KeyStroke.swift -o /tmp/ack05-config-tests
/tmp/ack05-config-tests
```

They cover saving and reloading, preserving unknown fields, the backup, refusing an
invalid shortcut, refusing to overwrite an external edit, deleted bindings, wheel mode
identity across reordering, and removing every mode.
