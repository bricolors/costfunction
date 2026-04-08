import 'package:image/image.dart' as img;

void main() {
  var image = img.Image(width: 10, height: 10);
  image = img.adjustColor(
    image,
    brightness: 1, // num in 4.0 is multiplier or offset? in v3 it's offset.
    gamma: 0.38,
    contrast: 1.1,
    exposure: 0.3,
  );
  print('test pass');
}
