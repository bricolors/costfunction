import 'package:image/image.dart' as img;
import 'dart:io';

void main() {
  final image = img.Image(width: 10, height: 10);
  // test contrast 110 vs 1.1
  img.adjustColor(image, contrast: 110);
  print('test pass 110');
}
