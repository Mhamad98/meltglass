## 0.1.0

The first release.

- The glass engine: refraction on Impeller, a light fallback elsewhere, springs
  that stop completely at rest.
- `MeltFrame.backdrop`: a picture for the glass to bend where the renderer cannot read
  the screen, such as on the web.
- `MeltActionButton` and `MeltSlideToConfirm`.
- `MeltButtonGroup`: buttons that melt into each other, split off and join.
- `MeltText`: text that melts into the next one, in every script.
- `MeltDrop.tint`: drops with colours of their own, which run together where they melt.
- `MeltMaterial.mirror`: the rim reflects what lies around the glass.
- `MeltTouch` and `MeltTouchArea`: glass that swells, lights up and is drawn after the
  finger. Every control has it.
- `MeltStage` and `MeltSweep`: a page that leans in and turns behind a wave of light.
