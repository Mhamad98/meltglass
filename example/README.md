# meltglass showcase

The example app of `meltglass`: a hero to play with, and four scenes that use the
controls the way an app would.

```sh
flutter run
```

Where to look:

- `lib/hero.dart`: glass of your own with `MeltSurface` and `MeltMotion`.
- `lib/scenes/ticket.dart`: `MeltSlideToConfirm` with a `MeltSweep` to the next page.
- `lib/scenes/evening.dart`: a sweep from any point with `MeltStage.of(context)`.
- `lib/scenes/publish.dart`: `MeltActionButton` when the work fails.
- `lib/scenes/maker.dart`: both controls in every size and colour, with their code.
- `lib/art.dart`, `shaders/art.frag`: the glass behind it all, drawn once per page.

`flutter test --enable-impeller tool/shots_test.dart` draws every page to `build/shots`.
