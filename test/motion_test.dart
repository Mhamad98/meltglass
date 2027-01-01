import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meltglass/meltglass.dart';

void main() {
  Future<double> at(WidgetTester tester, int step) async {
    final motion = MeltMotion(vsync: tester);
    final s = motion.spring(0, const MeltSpringSpec(14, 0.5));
    motion.to(s, 1);
    await tester.pump();
    for (var t = 0; t < 240; t += step) {
      await tester.pump(Duration(milliseconds: step));
    }
    final value = s.value;
    motion.dispose();
    return value;
  }

  testWidgets('a spring moves the same at every frame rate', (tester) async {
    final slow = await at(tester, 16);
    final fast = await at(tester, 8);
    expect(slow, closeTo(fast, 1e-9));
  });

  testWidgets('the ticker stops once everything has arrived', (tester) async {
    final motion = MeltMotion(vsync: tester);
    final s = motion.spring(0, const MeltSpringSpec(20, 0.4));
    var frames = 0;
    motion.addListener(() => frames++);
    motion.to(s, 1);
    await tester.pumpAndSettle();
    expect(motion.isMoving, isFalse);
    expect(s.value, 1);
    expect(s.velocity, 0);
    final before = frames;
    await tester.pump(const Duration(seconds: 1));
    expect(frames, before);
    motion.dispose();
  });

  testWidgets('reduced motion jumps', (tester) async {
    final motion = MeltMotion(vsync: tester)..reduced = true;
    final s = motion.spring(0, const MeltSpringSpec(20));
    motion.to(s, 5);
    expect(s.value, 5);
    expect(motion.isMoving, isFalse);
    motion.kick(s, 100);
    expect(s.atRest, isTrue);
    motion.dispose();
  });

  test('materials interpolate between their ends', () {
    final a = MeltMaterial.clear();
    final b = MeltMaterial.tinted(const Color(0xFF0000FF));
    expect(MeltMaterial.lerp(a, b, 0), same(a));
    expect(MeltMaterial.lerp(a, b, 1), same(b));
    expect(MeltMaterial.lerp(a, b, 0.5).shade, closeTo((a.shade + b.shade) / 2, 1e-9));
  });
}
