import 'package:image/image.dart' as img;

void main() {
  final image = img.Image(width: 1, height: 1);
  image.setPixelRgb(0, 0, 128, 128, 128);
  
  // 아무 작업도 안 했을 때 (1.0 기준인지 확인)
  final adjDefault = img.adjustColor(
    image,
    brightness: 1.0,
    contrast: 1.0,
    gamma: 1.0,
    exposure: 0.0,
  );
  
  final p = adjDefault.getPixel(0, 0);
  print('Default Args (1.0, 1.0, 1.0, 0.0): R=${p.r}, G=${p.g}, B=${p.b}');
}
