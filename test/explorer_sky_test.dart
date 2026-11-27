import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mi_estrella/star/star_fx.dart';
import 'package:mi_estrella/ui/star_explorer.dart';

/// The shader's view ray for a screen pixel (main() + orbit() in shaders/star.frag).
(double, double, double) shaderRay(StarCamera cam, Size size, Offset frag) {
  final px = 1 / min(size.width, size.height);
  final svx = (frag.dx - size.width / 2) * px, svy = -(frag.dy - size.height / 2) * px;
  final fov = 1.1 / (1 + .08 * (cam.zoom - 1));
  var x = svx * fov, y = svy * fov, z = -1.0;
  final l = sqrt(x * x + y * y + z * z);
  x /= l;
  y /= l;
  z /= l;
  final cy = cos(cam.yaw), sy = sin(cam.yaw), cp = cos(cam.pitch), sp = sin(cam.pitch);
  // v.yz = mat2(cp, sp, -sp, cp) * v.yz
  final y2 = cp * y - sp * z, z2 = sp * y + cp * z;
  // v.xz = mat2(cy, sy, -sy, cy) * v.xz
  final x3 = cy * x - sy * z2, z3 = sy * x + cy * z2;
  return (x3, y2, z3);
}

void main() {
  test('las constelaciones del explorador caen donde el shader dibuja ese punto del cielo', () {
    const size = Size(390, 844);
    for (final (yaw, pitch, zoom) in [(0.0, .18, 1.8), (1.2, -.6, 4.0), (-2.5, 1.1, 12.0), (3.0, 0.0, .9)]) {
      final cam = StarCamera()
        ..yaw = yaw
        ..pitch = pitch
        ..zoom = zoom;
      for (final frag in const [Offset(195, 422), Offset(20, 60), Offset(370, 800), Offset(300, 200)]) {
        final p = skyToScreen(cam, size, shaderRay(cam, size, frag));
        expect(p, isNotNull);
        expect((p! - frag).distance, lessThan(.01), reason: 'yaw $yaw pitch $pitch zoom $zoom at $frag');
      }
    }
  });

  test('lo que queda a tus espaldas no se dibuja', () {
    final cam = StarCamera()..pitch = .18;
    expect(skyToScreen(cam, const Size(390, 844), (0, 0, 1)), isNull);
  });
}
