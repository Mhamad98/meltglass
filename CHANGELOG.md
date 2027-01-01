## 0.2.1

- No longer needs Material or Cupertino, which are leaving Flutter: everything stands on
  `widgets.dart` alone. Nothing changes for your app.
- `MeltSearch` has its own line to write in, with its own handles, lens and menu to copy
  and paste.

## 0.2.0

Seven new controls, made of the same glass. Nothing that was there has changed.

- `MeltSwitch`: the thumb pours over to the other side.
- `MeltSlider`: the thumb turns into a lens, and its value rises out of it as a drop.
- `MeltMenu` and `MeltPopover`: a panel that flows out of the button it belongs to, and
  back into it. The finger can slide from line to line.
- `MeltSearch`: a drop that stretches into a field, with a drop that splits off to
  clear it.
- `MeltToast`: messages that drip in from the edge, run past each other and can change
  what they say.
- `MeltBadge`: a count that rises out of what it sits on.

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
