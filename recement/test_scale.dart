import 'package:image/image.dart' as img;

void main() {
  final image = img.Image(width: 1, height: 1);
  // 중간 회색(128)으로 설정
  image.setPixelRgb(0, 0, 128, 128, 128);
  
  final adjusted = img.adjustColor(
    image,
    brightness: 10,
    exposure: 0.1,
  );
  
  final p = adjusted.getPixel(0, 0);
  print('Original: 128 -> Adjusted (Brightness 10, Exposure 0.1): R=${p.r}, G=${p.g}, B=${p.b}');
}
