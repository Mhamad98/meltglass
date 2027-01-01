import 'package:flutter/material.dart';
import 'package:meltglass/meltglass.dart';

import 'app.dart';
import 'art.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Both load shaders, so that the first frame is already glass.
  await Future.wait([Meltglass.precache(), Pour.precache()]);
  runApp(const ShowcaseApp());
}
