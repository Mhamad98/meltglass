<p align="center">
  <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/meltglass.webp" alt="Drops of glass melting into each other over the word melt" width="100%">
</p>

<h1 align="center">meltglass</h1>

<p align="center">
  <b>Liquid glass for Flutter that really melts.</b><br>
  Buttons, switches, sliders, menus, toasts, text and whole pages that stretch, bend
  and snap like a liquid.
</p>

<p align="center">
  <a href="https://pub.dev/packages/meltglass"><img src="https://img.shields.io/pub/v/meltglass?color=FF3D1F&label=pub.dev" alt="pub.dev"></a>
  <a href="https://github.com/Mhamad98/meltglass/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-FF5FA2" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/dependencies-0-FFB300" alt="No dependencies">
</p>

|  |  |
| :---: | :---: |
| <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/slide.webp" alt="A slide to pay" width="400"><br>**Slide to confirm** | <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/button.webp" alt="A deploy button" width="400"><br>**Action button** |
| <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/group.webp" alt="A group of buttons" width="400"><br>**Button group** | <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/text.webp" alt="Words that melt into each other" width="400"><br>**Melting text** |
| <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/switch.webp" alt="A switch and a slider" width="400"><br>**Switch and slider** | <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/menu.webp" alt="A menu that flows out of a button" width="400"><br>**Menu and popover** |
| <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/search.webp" alt="A drop that stretches into a search field" width="400"><br>**Search** | <img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/toast.webp" alt="Messages that melt past each other" width="400"><br>**Toast** |

## Why meltglass

- **It bends what is behind it.** Real refraction, colour split at the edges and a lit
  rim, in one shader.
- **It is one liquid.** Shapes that come close pull a neck between them, run together
  and split off again.
- **It follows the finger.** The glass swells, lights up where it is touched and swings
  back when let go.
- **Nothing runs at rest.** No ticks and no repaints while nobody touches it.
- **It is for everybody.** Screen readers, keyboard, reduced motion, high contrast, and
  right-to-left with joined scripts such as Kurdish and Arabic.
- **No dependencies.** Only Flutter.

## Start

```bash
flutter pub add meltglass
```

```dart
import 'package:meltglass/meltglass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Meltglass.precache(); // Optional: glass from the first frame.
  runApp(const App());
}
```

## The controls

### MeltActionButton

One asynchronous action. Its arrow is a droplet that melts
into the body while the work runs, and splits off again when it fails.

```dart
MeltActionButton(
  label: 'Deploy',
  pendingLabel: 'Deploying',
  successLabel: 'Deployed',
  color: const Color(0xFF0A6CFF),
  onAction: () => api.deploy(),
)
```

### MeltSlideToConfirm

One deliberate action. The held thumb is a lens, the fill
trails it on a neck, and the track draws in to a ring while the work runs.

```dart
MeltSlideToConfirm(
  label: r'Slide to send $240',
  pendingLabel: 'Sending',
  successLabel: 'Sent',
  onConfirm: () => bank.send(),
)
```

### MeltButtonGroup

A few related actions, each a drop of the same glass. Touch one
and its neighbours lean in and melt into it; the finger can slide on and press another.
An item that is added splits off from its neighbour, one that is taken away is drawn
back in, and where two colours meet they run into each other.

```dart
MeltButtonGroup(
  label: 'Photo', // For screen readers.
  together: selecting, // One body instead of drops apart.
  items: [
    MeltGroupItem(
      id: 'like',
      label: liked ? 'Liked' : 'Like',
      icon: const Icon(Icons.favorite),
      showLabel: liked,
      color: liked ? const Color(0xFFE5283A) : null,
      onPressed: toggleLike,
    ),
    MeltGroupItem(id: 'save', label: 'Save', icon: const Icon(Icons.bookmark), onPressed: save),
    MeltGroupItem(id: 'share', label: 'Share', onPressed: share),
  ],
)
```

It holds up to eight items, side by side or stacked. For the keyboard it is one stop:
the arrow keys move inside it.

### MeltSwitch

On or off. The thumb pours over to the other side and gathers there. It can be tapped,
or taken along with the finger.

```dart
MeltSwitch(
  label: 'Lamp', // For screen readers.
  value: on,
  onChanged: (value) => setState(() => on = value),
)
```

### MeltSlider

A value between two others. The held thumb is a lens over the track, and the value
rises out of it as a drop.

```dart
MeltSlider(
  label: 'Light',
  value: light,
  onChanged: (value) => setState(() => light = value),
)
```

`divisions` gives it steps, `min` and `max` its ends, and `format` writes out the value.

### MeltMenu

What can be done with something. The menu flows out of its button and back into it.
The finger can slide from line to line, and a keyboard can walk through it or type the
first letters of a line.

```dart
MeltMenu(
  items: [
    MeltMenuItem(label: 'Rename', icon: const Icon(Icons.edit), onPressed: rename),
    MeltMenuItem(label: 'Share', icon: const Icon(Icons.ios_share), onPressed: share),
    MeltMenuItem(label: 'Delete', destructive: true, startsGroup: true, onPressed: delete),
  ],
  builder: (context, menu) => MeltButtonGroup(
    items: [
      MeltGroupItem(label: 'Actions', icon: const Icon(Icons.more_horiz), onPressed: menu.toggle),
    ],
  ),
)
```

With `checked` a line is a choice instead of an action.

### MeltPopover

The same glass with anything on it. A tap outside, Escape or going back closes it.

```dart
MeltPopover(
  popover: (context, popover) => const Padding(
    padding: EdgeInsets.all(20),
    child: Text('Your seats are held for ten minutes.'),
  ),
  builder: (context, popover) => TextButton(
    onPressed: popover.toggle,
    child: const Text('Seats'),
  ),
)
```

### MeltSearch

A drop that stretches into a field. Once something is written, a smaller drop splits
off to clear it. Empty and left alone, it gathers again.

```dart
MeltSearch(
  label: 'Search',
  placeholder: 'Find a song',
  onChanged: search,
)
```

### MeltToast

A short message that drips in from the edge of the screen. It needs nothing around the
app. The next one runs past it, and a flick sends it back.

```dart
final toast = MeltToast.show(context, 'Uploading', duration: null);
await upload();
toast.update('Uploaded', action: MeltToastAction('Open', open));
```

### MeltBadge

A count, or a dot, on the corner of something else. It rises out of it like a bubble,
and sinks back in at zero.

```dart
MeltBadge(
  count: unread,
  child: const Icon(Icons.mail),
)
```

### MeltText

Text that melts into the next one. What both have in common stays and
glides to its place; the rest runs together and gathers again, letter by letter.
Arabic, Kurdish and other joined scripts gather word by word, so no word is torn
apart. Every control writes its labels with it.

```dart
MeltText(paid ? 'Paid' : 'Paying', style: const TextStyle(fontSize: 20))
```

### MeltSweep

<p><img src="https://raw.githubusercontent.com/Mhamad98/meltglass/main/doc/media/sweep.webp" alt="A slide that turns the page in a wave of light" width="300"></p>

The one moment that turns a screen into another. The page leans in
towards the thumb as it is pulled, is struck when the work is done, and a wave of
light carries the next page in. The old page, and the new one behind the wave,
really bend: on iOS, Android, desktop and the web.

```dart
MaterialApp(
  builder: (context, child) => MeltStage(child: child!), // Once, around the app.
  home: const PayPage(),
)

MeltSlideToConfirm(
  label: 'Slide to pay',
  onConfirm: () => bank.pay(),
  sweep: MeltSweep(
    change: () => Navigator.of(context).pushReplacement(
      MeltSweep.route((context) => const PaidPage()),
    ),
  ),
)
```

`MeltActionButton` takes a `sweep` too. From anywhere else, such as a theme switch:

```dart
MeltStage.of(context).sweep(MeltSweep(change: toggleTheme), at: whereItWasPressed);
```

The new page takes touches at once, and a touch hurries the wave away. With reduced
motion the page simply turns.

### Touch

Touch is part of every control. The glass swells under a finger and lights up
where it is touched; it is drawn after the finger like gel, less and less the further
that goes, and swings back when let go. A tap may wander and still counts near the
glass. Inside something that scrolls, scrolling wins as usual.

### MeltSurface

The glass itself, for shapes of your own. `MeltTouch` and
`MeltTouchArea` give it the same touch:

```dart
late final _motion = MeltMotion(vsync: this); // Dispose it with the state.
late final _touch = MeltTouch(_motion);

MeltTouchArea(
  touch: _touch,
  onTap: open,
  child: MeltSurface(
    repaint: _motion,
    frame: (size) => MeltFrame(
      body: _touch.shape(Offset.zero & size),
      radius: size.height,
      press: _touch.light(size.height),
      material: MeltMaterial.clear(),
    ),
  ),
)
```

## How it draws

| Tier | Where | What it does |
| --- | --- | --- |
| `full` | Impeller | Bends, splits and lights what is behind the glass |
| `lite` | Web and Skia | The same shape, light and motion. Bends only a picture you give it as `MeltFrame.backdrop` |
| `solid` | High contrast | An opaque fill |

Nothing runs at rest: no ticks and no repaints, except a short hint on the slide
every few seconds (`hint: false` turns it off).

An app with its own theme switch should wrap its content in a `MeltTheme`, so that
the glass knows whether the page is light or dark.

## Known limits

- Inside an ancestor that paints to its own buffer, such as `Opacity` between 0
  and 1, the glass sees only that buffer.
- Platform views (maps, web views) are not part of the picture that a `MeltSweep`
  bends.
- Every separate surface reads the backdrop once. Keep many of them off one screen.

## Status

This is a young package: the API may still change before 1.0. It has been run on the
iOS simulator and on macOS, and its tests draw with Impeller. Reports from Android
devices, other desktops and browsers are very welcome in the
[issues](https://github.com/Mhamad98/meltglass/issues).

The [example](https://github.com/Mhamad98/meltglass/tree/main/example) is a whole small
app, in English and Kurdish, with a page to try every size and colour.

## Thanks

The idea of one motion per control comes from
[Liquid Glass UI](https://liquidglass.onemorethink.dev) for React by Bilal
Abdullah Gürşen (MIT). The engine, the shaders and the widgets here are written
for Flutter; the behaviour of the first two controls and a few of their spring values
started from that project. Its notice is in [LICENSE](LICENSE).

The page turn follows ideas from two more MIT projects: the lean and the strike from
[glimm](https://glimm.dev) by Noman Ijaz, and the wave with its coloured edges from
[Distortion Waves](https://libraries.dev/waves) by Jakub Antalik. Its shader and its
timeline are written anew.
