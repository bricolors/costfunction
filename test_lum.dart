import 'package:image/image.dart' as img;

void main() {
  final image = img.Image(width: 10, height: 10);
  final pixel = image.getPixel(0, 0);
  
  // image 4.x의 getLuminance 반환 타입을 확인합니다.
  final lum = img.getLuminance(pixel);
  print('Luminance of black pixel: $lum');

  // 흰색 픽셀 생성 후 루미넌스 확인
  image.setPixelRgb(0, 0, 255, 255, 255);
  final whiteLum = img.getLuminance(image.getPixel(0, 0));
  print('Luminance of white pixel: $whiteLum');
}
