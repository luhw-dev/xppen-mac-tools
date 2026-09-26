# Pen photos

The pen page of **Controle XP-Pen** draws each pen model from a photo, with its tip,
eraser and buttons clickable on top of it. The photos are XPPen's product images, so
they are not part of this repository. Without them the page still works and shows a
placeholder.

To use your own, put a square PNG with a transparent background here for each model and
run `Configurator/build.sh` again:

| File | Model |
|---|---|
| `x3-pro.png` | X3 Pro |
| `x3-slim.png` | X3 Slim |

The clickable areas are fractions of the image, measured on 1000 × 1000 photos of the
pen standing upright, tip down. If your photo frames the pen differently, adjust its
numbers in `Configurator/PenArtwork.swift`.
